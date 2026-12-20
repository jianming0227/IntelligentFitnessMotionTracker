import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_log.dart';
import '../../../core/widgets/pose_camera_feed.dart';
import '../../train/data/pose_math.dart';
import '../../train/models/exercise.dart';
import '../../train/models/side_selector.dart';
import '../data/learned_store.dart';
import '../logic/learn_engine.dart';
import '../logic/learn_steps.dart';
import '../models/learn_result.dart';

/// "Learn the move": a guided, camera-checked tutorial. Each step only
/// completes when the user actually reaches and holds the target posture;
/// the last step is a few reps counted by the workout's own rep counter.
/// Optional — the workout never requires it.
class LearnView extends ConsumerStatefulWidget {
  const LearnView({super.key, required this.exercise});

  final Exercise exercise;

  @override
  ConsumerState<LearnView> createState() => _LearnViewState();
}

class _LearnViewState extends ConsumerState<LearnView> {
  late final LearnEngine _engine = LearnEngine(exercise: widget.exercise);
  final SideSelector _side = SideSelector();
  final FlutterTts _tts = FlutterTts();

  bool _flash = false;
  bool _leaving = false;
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  Future<void> _initTts() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final step = _engine.current;
    if (mounted && step != null) _speak(_say(step));
  }

  /// Spoken step: number and title first, the voice is the main cue when
  /// standing back from the phone.
  String _say(LearnStep step) => [
    'Step ${_engine.stepIndex + 1}. ${step.title}.',
    if (step.instruction.isNotEmpty) step.instruction,
  ].join(' ');

  void _speak(String text) {
    _tts.stop();
    _tts.speak(text);
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _tts.stop();
    super.dispose();
  }

  void _onPose(Pose? pose) {
    if (_leaving) return;
    final ex = widget.exercise;
    final visible =
        pose != null && fullBodyVisible(pose, ex.minLandmarkConfidence);

    double? angle;
    if (pose != null) {
      final (left, right) = sideAngles(
        pose,
        ex.joints,
        ex.minLandmarkConfidence,
      );
      final side = _side.feed(left, right);
      final picked = side == BodySide.left ? left : right;
      // Same rule as the workout camera: once locked, stay on that side;
      // before that, fall back to the other side on a dropped frame.
      angle = _side.isLocked
          ? picked
          : (picked ?? (side == BodySide.left ? right : left));
    }

    final conf = ex.minLandmarkConfidence;
    final event = _engine.feed(
      bodyVisible: visible,
      angle: angle,
      wristLift: pose == null ? null : wristLift(pose, conf),
      ankleSpread: pose == null ? null : ankleSpread(pose, conf),
      now: DateTime.now(),
    );
    setState(() {}); // meter and hold progress live on the engine

    switch (event) {
      case LearnEvent.stepComplete:
        _onStepComplete();
      case LearnEvent.rep:
        HapticFeedback.selectionClick();
        _speak('${_engine.practiceRepsDone}');
      case LearnEvent.finished:
        _finish();
      case null:
        break;
    }
  }

  void _onStepComplete() {
    HapticFeedback.mediumImpact();
    final done = _engine.results.last;
    AppLog.ok(
      'Learn',
      '${widget.exercise.id}: "${done.step.title}" in '
          '${done.took.inMilliseconds} ms, ${done.nearMisses} near misses',
    );
    _flashTimer?.cancel();
    setState(() => _flash = true);
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = false);
    });
    final next = _engine.current;
    if (next != null) _speak('Nice. ${_say(next)}');
  }

  Future<void> _finish() async {
    _leaving = true;
    HapticFeedback.heavyImpact();
    _speak("Great job, you've got it!");
    AppLog.ok(
      'Learn',
      '${widget.exercise.id} learned in ${_engine.totalTime.inSeconds}s',
    );
    await LearnedStore.markLearned(widget.exercise.id);
    ref.invalidate(learnedExercisesProvider);
    if (!mounted) return;
    context.pushReplacement(
      '/train/learn/done',
      extra: LearnResult(
        exercise: widget.exercise,
        totalTime: _engine.totalTime,
        steps: List.of(_engine.results),
        bestBottomAngle: _engine.bestBottomAngle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PoseCameraFeed(
        onPose: _onPose,
        overlay: SafeArea(child: _overlay(context)),
      ),
    );
  }

  Widget _overlay(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final poster = widget.exercise.tutorial?.poster;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
              Expanded(
                child: Text(
                  'Learn · ${widget.exercise.name}',
                  style: tt.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _StepDots(count: _engine.steps.length, index: _engine.stepIndex),
            ],
          ),
        ),
        if (poster != null)
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 16, 0),
              child: _TargetThumb(
                poster: poster,
                onTap: () =>
                    context.push('/train/tutorial', extra: widget.exercise),
              ),
            ),
          ),
        Expanded(
          child: Center(
            child: AnimatedOpacity(
              opacity: _flash ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: const Icon(
                Icons.check_circle_rounded,
                size: 110,
                color: AppColors.success,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _StepCard(engine: _engine),
        ),
      ],
    );
  }
}

/// The current step, sized to be read from 2-3 m away with the whole body
/// in frame: big step number and title, one short instruction line, a thick
/// hold meter, and the whole card turns green while you are in position.
/// The current step, readable from 2-3 m away with the whole body in frame:
/// the step number, the step name on one line (shrinks to fit, never wraps
/// or overflows) and a thick hold meter. The card turns green while you are
/// in position. Instructions are spoken, not printed.
class _StepCard extends StatelessWidget {
  const _StepCard({required this.engine});

  final LearnEngine engine;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final step = engine.current;
    if (step == null) return const SizedBox.shrink();

    final isPractice = step.kind == LearnStepKind.practiceReps;
    final inPosition = engine.inTarget && !isPractice;
    final meterValue = engine.inTarget ? engine.holdProgress : engine.approach;
    final ink = inPosition ? Colors.black : Colors.white;
    final meterColor = inPosition
        ? Colors.black
        : isPractice
        ? AppColors.success
        : cs.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: inPosition
            ? AppColors.success.withValues(alpha: 0.92)
            : Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: inPosition ? Colors.black : cs.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${engine.stepIndex + 1}/${engine.steps.length}',
                  style: tt.headlineMedium?.copyWith(
                    color: inPosition ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isPractice
                        ? '${engine.practiceRepsDone} / ${step.reps} reps'
                        : step.title,
                    maxLines: 1,
                    style: tt.displaySmall?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: meterValue),
              duration: const Duration(milliseconds: 120),
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 18,
                color: meterColor,
                backgroundColor: ink.withValues(alpha: 0.15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.only(left: 6),
            width: i == index ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i < index
                  ? AppColors.success
                  : i == index
                  ? cs.primary
                  : Colors.white.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

/// Small still of the target posture from the exercise's 3D tutorial.
/// Stays a picture so the camera + ML Kit keep the phone to themselves;
/// tapping opens the fullscreen 3D tutorial, and back returns here with the
/// lesson where it was.
class _TargetThumb extends StatelessWidget {
  const _TargetThumb({required this.poster, required this.onTap});

  final String poster;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget fallback(_, _, _) => const SizedBox.shrink();
    final image = poster.startsWith('http')
        ? Image.network(poster, fit: BoxFit.cover, errorBuilder: fallback)
        : Image.asset(poster, fit: BoxFit.cover, errorBuilder: fallback);
    return Semantics(
      button: true,
      label: 'Watch the 3D demo',
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 84,
            height: 112,
            color: Colors.black.withValues(alpha: 0.4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                image,
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    color: Colors.black.withValues(alpha: 0.55),
                    child: const Text(
                      '3D',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
