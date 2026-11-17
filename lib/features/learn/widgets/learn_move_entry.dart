import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../train/models/exercise.dart';
import '../data/learned_store.dart';

/// "Learn this move" button for the exercise detail page. Until the user
/// has finished the tutorial once, a small hint suggests it; it is never
/// required before a workout.
class LearnMoveEntry extends ConsumerWidget {
  const LearnMoveEntry({super.key, required this.exercise});

  final Exercise exercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final learned =
        ref.watch(learnedExercisesProvider).value?.contains(exercise.id) ??
        false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!learned) ...[
          Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'New to the ${exercise.name}? Try the 1-minute guided '
                  'tutorial first.',
                  style: tt.bodyMedium?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: () => context.push('/train/learn', extra: exercise),
          icon: Icon(
            learned ? Icons.check_circle_rounded : Icons.school_rounded,
            color: learned ? AppColors.success : cs.primary,
          ),
          label: Text(learned ? 'Learned · practise again' : 'Learn this move'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ],
    );
  }
}
