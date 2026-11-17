import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Exercises the user has finished the guided tutorial for. Only used to
/// show "Learned" and to stop showing the "new to this?" hint; the tutorial
/// is never required.
class LearnedStore {
  LearnedStore._();

  static const prefsKey = 'learned_exercises';

  static Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(prefsKey) ?? const []).toSet();
  }

  static Future<void> markLearned(String exerciseId) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(prefsKey) ?? const []).toSet()
      ..add(exerciseId);
    await prefs.setStringList(prefsKey, ids.toList()..sort());
  }
}

/// Ids of learned exercises. Invalidate after [LearnedStore.markLearned].
final learnedExercisesProvider = FutureProvider<Set<String>>(
  (_) => LearnedStore.load(),
);
