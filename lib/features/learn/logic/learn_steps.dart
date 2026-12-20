import '../../train/models/exercise.dart';

/// What a tutorial step waits for.
enum LearnStepKind {
  /// Full body visible, held for [LearnStep.holdMs].
  getInFrame,

  /// Joint angle past [Exercise.repBottomAngleStrict], held.
  reachBottom,

  /// Joint angle past [Exercise.repTopAngleStrict], held.
  reachTop,

  /// [LearnStep.reps] reps counted by the real `RepStateMachine`.
  practiceReps,

  /// [LearnStep.check] true, held for [LearnStep.holdMs]. One phase of the
  /// exercise's 3D demo, so the lesson follows the intro step for step.
  pose,
}

/// What the camera saw in one frame, in the units the checks use.
/// * [angle]: the exercise's tracked joint angle, degrees.
/// * [wristLift]: how far the wrists are above the shoulders, in torso
///   lengths (about -1 arms hanging, 0 at shoulder height, +1 overhead).
/// * [ankleSpread]: horizontal distance between the ankles in torso lengths
///   (small feet together, large in a split stance seen side-on).
/// A null value means those landmarks were not trusted this frame.
typedef LearnFrame = ({
  bool bodyVisible,
  double? angle,
  double? wristLift,
  double? ankleSpread,
});

/// True in position, false not, null when this frame can't tell (a dropped
/// landmark must not reset a hold).
typedef LearnCheck = bool? Function(LearnFrame f);

class LearnStep {
  const LearnStep({
    required this.kind,
    required this.title,
    required this.instruction,
    this.holdMs = 0,
    this.reps = 0,
    this.check,
    this.towardBottom,
  });

  final LearnStepKind kind;
  final String title;
  final String instruction;
  final int holdMs;
  final int reps;

  /// Only for [LearnStepKind.pose].
  final LearnCheck? check;

  /// Fills the meter as the joint angle moves toward the bottom (true) or
  /// the top (false) threshold; null when the angle alone doesn't say.
  final bool? towardBottom;
}

/// Plain-language names for the two ends of the movement. The angles come
/// from the exercise itself, so only the words live here; an exercise
/// without an entry gets the generic fallback and still works.
typedef _Wording = ({
  String bottomTitle,
  String bottom,
  String topTitle,
  String top,
});

const Map<String, _Wording> _wording = {
  'squat': (
    bottomTitle: 'Sit it down',
    bottom: 'Push your hips back and sit down until your thighs are low',
    topTitle: 'Stand back up',
    top: 'Drive through your heels and stand tall',
  ),
  'bicep_curl': (
    bottomTitle: 'Straight arm',
    bottom: 'Let your arm hang fully straight',
    topTitle: 'Curl it up',
    top: 'Curl your hand up towards your shoulder, elbow still',
  ),
  'lunge': (
    bottomTitle: 'Drop the knee',
    bottom: 'Step forward and lower your back knee towards the floor',
    topTitle: 'Push back up',
    top: 'Push through your front heel back to standing',
  ),
  'shoulder_press': (
    bottomTitle: 'Rack position',
    bottom: 'Hands at shoulder height, elbows bent',
    topTitle: 'Press overhead',
    top: 'Press your arms straight up overhead',
  ),
  'lateral_raise': (
    bottomTitle: 'Arms down',
    bottom: 'Arms relaxed by your sides',
    topTitle: 'Raise to the side',
    top: 'Lift your arms out to shoulder height',
  ),
};

const _Wording _fallback = (
  bottomTitle: 'Start position',
  bottom: 'Move into the start of the movement',
  topTitle: 'Finish position',
  top: 'Now move all the way to the end of the movement',
);

/// The tutorial for [exercise], built from the rep thresholds it already
/// has: one rep in the app is "bottom, then top", so the tutorial teaches
/// exactly that order before letting the user try on their own.
List<LearnStep> defaultLearnSteps(Exercise exercise, {int practiceReps = 3}) {
  final w = _wording[exercise.id] ?? _fallback;
  return [
    const LearnStep(
      kind: LearnStepKind.getInFrame,
      title: 'Get in frame',
      instruction: 'Step back until your whole body fits on screen',
      holdMs: 1000,
    ),
    LearnStep(
      kind: LearnStepKind.reachBottom,
      title: w.bottomTitle,
      instruction: w.bottom,
      holdMs: 800,
    ),
    LearnStep(
      kind: LearnStepKind.reachTop,
      title: w.topTitle,
      instruction: w.top,
      holdMs: 500,
    ),
    LearnStep(
      kind: LearnStepKind.practiceReps,
      title: 'Your turn',
      instruction: 'Now do $practiceReps full reps on your own, nice and slow',
      reps: practiceReps,
    ),
  ];
}

// ------------------------------------------------------------------ phased
// Lessons that follow the 3D demo's phases one to one (same count, same
// order, same names as the intro page). The lesson ends on the last phase.

const _move = 500, _hold = 1000;

bool _small(Exercise e) => e.angleAtBottom == AngleAtBottom.small;
bool atBottom(Exercise e, double a) =>
    _small(e) ? a < e.repBottomAngleStrict : a > e.repBottomAngleStrict;
bool atTop(Exercise e, double a) =>
    _small(e) ? a > e.repTopAngleStrict : a < e.repTopAngleStrict;

/// Wrists clearly below the shoulders / clearly overhead, torso lengths.
const _armsDown = -0.4, _overhead = 0.5, _atShoulders = -0.25;

/// Ankle gap, torso lengths: feet together vs a lunge stride (side-on).
const _together = 0.5, _stride = 1.0;

LearnCheck _angle(bool Function(double a) ok) =>
    (f) => f.angle == null ? null : ok(f.angle!);

LearnCheck _both(LearnCheck a, LearnCheck b) => (f) {
  final x = a(f), y = b(f);
  if (x == null || y == null) return null;
  return x && y;
};

LearnCheck _wrists(bool Function(double lift) ok) =>
    (f) => f.wristLift == null ? null : ok(f.wristLift!);

LearnCheck _feet(bool Function(double spread) ok) =>
    (f) => f.ankleSpread == null ? null : ok(f.ankleSpread!);

/// Step 1 also needs the whole body in frame.
LearnCheck _inFrame(LearnCheck c) =>
    (f) => f.bodyVisible ? c(f) : false;

typedef _Phase = (String name, LearnCheck check, int holdMs, bool? toward);

List<_Phase>? _phases(Exercise e) {
  final bottom = _angle((a) => atBottom(e, a));
  final top = _angle((a) => atTop(e, a));
  switch (e.id) {
    case 'squat':
      return [
        ('Stand tall', _inFrame(top), _move, false),
        ('Sit down', bottom, _move, true),
        ('Hold low', bottom, _hold, true),
        ('Stand up', top, _move, false),
      ];
    case 'bicep_curl':
      // Straight elbows overhead would also pass "bottom": arms must hang.
      final straight = _both(bottom, _wrists((w) => w < _armsDown));
      return [
        ('Arms straight', _inFrame(straight), _move, true),
        ('Curl up', top, _move, false),
        ('Squeeze', top, _hold, false),
        ('Lower slowly', straight, _move, true),
      ];
    case 'lateral_raise':
      return [
        ('Arms down', _inFrame(bottom), _move, true),
        ('Raise sideways', top, _move, false),
        ('Hold high', top, _hold, false),
        ('Lower slowly', bottom, _move, true),
      ];
    case 'shoulder_press':
      // The elbow is straight both hanging and overhead: wrist height
      // tells them apart.
      final straight = _angle((a) => a > 150);
      final down = _both(straight, _wrists((w) => w < _armsDown));
      final rack = _both(bottom, _wrists((w) => w > _atShoulders));
      final up = _both(top, _wrists((w) => w > _overhead));
      return [
        ('Dumbbells down', _inFrame(down), _move, null),
        ('Lift to shoulders', rack, _move, true),
        ('Press up', up, _move, false),
        ('Hold top', up, _hold, false),
        ('Lower to shoulders', rack, _move, true),
        ('Arms down', down, _move, null),
      ];
    case 'lunge':
      final apart = _feet((g) => g > _stride);
      final together = _feet((g) => g < _together);
      return [
        ('Feet together', _inFrame(_both(top, together)), _move, null),
        ('Step forward', apart, _move, null),
        ('Lower knee', _both(bottom, apart), _move, true),
        ('Hold low', _both(bottom, apart), _hold, true),
        ('Push up', _both(top, apart), _move, false),
        ('Step back', _both(top, together), _move, null),
      ];
  }
  return null;
}

/// The lesson for [exercise]: its 3D demo's phases when it has a phased
/// lesson (names taken from the tutorial data when they line up, so the
/// intro list and the camera card match), otherwise [defaultLearnSteps].
List<LearnStep> learnStepsFor(Exercise exercise) {
  final phases = _phases(exercise);
  if (phases == null) return defaultLearnSteps(exercise);
  final segs = exercise.tutorial?.segments ?? const [];
  final useData = segs.length == phases.length;
  return [
    for (var i = 0; i < phases.length; i++)
      LearnStep(
        kind: LearnStepKind.pose,
        title: useData ? segs[i].name : phases[i].$1,
        instruction: '',
        holdMs: phases[i].$3,
        check: phases[i].$2,
        towardBottom: phases[i].$4,
      ),
  ];
}
