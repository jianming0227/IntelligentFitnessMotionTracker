import '../../train/models/exercise.dart';
import '../../train/models/rep_state_machine.dart';
import 'learn_steps.dart';

/// What happened on a frame, if anything.
enum LearnEvent { stepComplete, rep, finished }

/// How one step went, for the congrats page.
class LearnStepResult {
  const LearnStepResult({
    required this.step,
    required this.took,
    required this.nearMisses,
  });

  final LearnStep step;
  final Duration took;

  /// Times the user reached the target but left it before the hold finished.
  final int nearMisses;
}

/// Guided "Learn the move" tutorial, as a pure-Dart state machine (unit
/// tested, no camera needed). The screen feeds it one frame at a time:
/// whether the full body is visible and the joint angle (null when the
/// joints aren't confident).
///
/// A target step only completes once the angle has stayed past the
/// exercise's own rep threshold for the step's hold time. Leaving the target
/// early resets the hold and counts a near miss. A missing frame (angle null)
/// neither advances nor resets the hold, so one dropped frame can't undo a
/// good hold. The last step hands over to the same [RepStateMachine] the
/// workout uses, so passing the tutorial means the real counter accepts the
/// user's reps.
class LearnEngine {
  LearnEngine({required this.exercise, List<LearnStep>? steps})
    : steps = steps ?? learnStepsFor(exercise),
      _reps = RepStateMachine(exercise: exercise);

  final Exercise exercise;
  final List<LearnStep> steps;

  RepStateMachine _reps;
  int _index = 0;
  DateTime? _stepStartedAt;
  DateTime? _holdSince;
  int _nearMisses = 0;

  /// 0..1: how far the current angle has travelled towards the step target.
  double approach = 0;

  /// 0..1: how much of the hold is done (only while [inTarget]).
  double holdProgress = 0;
  bool inTarget = false;

  /// Deepest point reached on the bottom side of the movement, in degrees.
  double? bestBottomAngle;

  DateTime? startedAt;
  DateTime? finishedAt;
  final List<LearnStepResult> results = [];

  int get stepIndex => _index;
  bool get isFinished => _index >= steps.length;
  LearnStep? get current => isFinished ? null : steps[_index];
  int get practiceRepsDone =>
      current?.kind == LearnStepKind.practiceReps ? _reps.repCount : 0;

  int get totalNearMisses =>
      results.fold(0, (sum, r) => sum + r.nearMisses);

  Duration get totalTime => (startedAt == null || finishedAt == null)
      ? Duration.zero
      : finishedAt!.difference(startedAt!);

  bool _smallAtBottom() => exercise.angleAtBottom == AngleAtBottom.small;

  bool isAtBottom(double a) => _smallAtBottom()
      ? a < exercise.repBottomAngleStrict
      : a > exercise.repBottomAngleStrict;

  bool isAtTop(double a) => _smallAtBottom()
      ? a > exercise.repTopAngleStrict
      : a < exercise.repTopAngleStrict;

  /// Fraction of the way from the opposite threshold to the target one.
  /// Works for both directions because it divides by a signed span.
  double approachTo(double a, {required bool bottom}) {
    final from = bottom
        ? exercise.repTopAngleStrict
        : exercise.repBottomAngleStrict;
    final to = bottom
        ? exercise.repBottomAngleStrict
        : exercise.repTopAngleStrict;
    if (from == to) return 0;
    return ((a - from) / (to - from)).clamp(0.0, 1.0);
  }

  LearnEvent? feed({
    required bool bodyVisible,
    double? angle,
    double? wristLift,
    double? ankleSpread,
    required DateTime now,
  }) {
    if (isFinished) return null;
    startedAt ??= now;
    _stepStartedAt ??= now;
    if (angle != null) _trackBottom(angle);

    final step = steps[_index];
    switch (step.kind) {
      case LearnStepKind.getInFrame:
        approach = bodyVisible ? 1 : 0;
        return _hold(bodyVisible, step, now);
      case LearnStepKind.reachBottom:
        if (angle == null) return null;
        approach = approachTo(angle, bottom: true);
        return _hold(isAtBottom(angle), step, now);
      case LearnStepKind.reachTop:
        if (angle == null) return null;
        approach = approachTo(angle, bottom: false);
        return _hold(isAtTop(angle), step, now);
      case LearnStepKind.pose:
        final ok = step.check!((
          bodyVisible: bodyVisible,
          angle: angle,
          wristLift: wristLift,
          ankleSpread: ankleSpread,
        ));
        if (ok == null) return null;
        final toward = step.towardBottom;
        approach = ok
            ? 1
            : (toward == null || angle == null)
            ? 0
            : approachTo(angle, bottom: toward);
        return _hold(ok, step, now);
      case LearnStepKind.practiceReps:
        if (angle == null) return null;
        final counted = _reps.feed(angle, now);
        approach = step.reps == 0 ? 1 : _reps.repCount / step.reps;
        if (!counted) return null;
        if (_reps.repCount >= step.reps) return _complete(now);
        return LearnEvent.rep;
    }
  }

  LearnEvent? _hold(bool inT, LearnStep step, DateTime now) {
    if (!inT) {
      if (_holdSince != null) _nearMisses++;
      _holdSince = null;
      inTarget = false;
      holdProgress = 0;
      return null;
    }
    _holdSince ??= now;
    inTarget = true;
    final held = now.difference(_holdSince!).inMilliseconds;
    holdProgress = step.holdMs <= 0
        ? 1
        : (held / step.holdMs).clamp(0.0, 1.0);
    return held >= step.holdMs ? _complete(now) : null;
  }

  LearnEvent _complete(DateTime now) {
    results.add(
      LearnStepResult(
        step: steps[_index],
        took: now.difference(_stepStartedAt ?? now),
        nearMisses: _nearMisses,
      ),
    );
    _index++;
    _stepStartedAt = now;
    _holdSince = null;
    _nearMisses = 0;
    inTarget = false;
    holdProgress = 0;
    approach = 0;
    if (current?.kind == LearnStepKind.practiceReps) {
      // Fresh counter: the tutorial's own holds must not count as reps.
      _reps = RepStateMachine(exercise: exercise);
    }
    if (isFinished) {
      finishedAt = now;
      return LearnEvent.finished;
    }
    return LearnEvent.stepComplete;
  }

  void _trackBottom(double a) {
    final b = bestBottomAngle;
    if (b == null) {
      bestBottomAngle = a;
    } else {
      bestBottomAngle = _smallAtBottom() ? (a < b ? a : b) : (a > b ? a : b);
    }
  }
}
