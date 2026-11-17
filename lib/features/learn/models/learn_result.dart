import '../../train/models/exercise.dart';
import '../logic/learn_engine.dart';

/// Everything the congrats page shows, passed as the route's `extra`.
class LearnResult {
  const LearnResult({
    required this.exercise,
    required this.totalTime,
    required this.steps,
    this.bestBottomAngle,
  });

  final Exercise exercise;
  final Duration totalTime;
  final List<LearnStepResult> steps;
  final double? bestBottomAngle;

  int get nearMisses => steps.fold(0, (sum, s) => sum + s.nearMisses);
}
