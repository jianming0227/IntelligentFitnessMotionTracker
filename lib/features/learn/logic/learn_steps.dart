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
}

class LearnStep {
  const LearnStep({
    required this.kind,
    required this.title,
    required this.instruction,
    this.holdMs = 0,
    this.reps = 0,
  });

  final LearnStepKind kind;
  final String title;
  final String instruction;
  final int holdMs;
  final int reps;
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
