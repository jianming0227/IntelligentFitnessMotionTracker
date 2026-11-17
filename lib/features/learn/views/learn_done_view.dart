import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../train/models/exercise.dart';
import '../models/learn_result.dart';

/// Congrats page after the guided tutorial, with a hand-drawn confetti burst.
class LearnDoneView extends StatefulWidget {
  const LearnDoneView({super.key, required this.result});

  final LearnResult result;

  @override
  State<LearnDoneView> createState() => _LearnDoneViewState();
}

class _LearnDoneViewState extends State<LearnDoneView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..forward();

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  String _mmss(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final r = widget.result;
    final ex = r.exercise;
    final best = r.bestBottomAngle;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.emoji_events_rounded,
                        size: 54,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    "You've got it!",
                    textAlign: TextAlign.center,
                    style: tt.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You learned the ${ex.name}. The tracker counted your '
                    "practice reps, so you're ready for a real set.",
                    textAlign: TextAlign.center,
                    style: tt.bodyLarge?.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.7),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      _Stat(label: 'Time', value: _mmss(r.totalTime)),
                      const SizedBox(width: 10),
                      _Stat(
                        label: ex.angleAtBottom == AngleAtBottom.small
                            ? 'Deepest'
                            : 'Fullest',
                        value: best == null ? '–' : '${best.round()}°',
                      ),
                      const SizedBox(width: 10),
                      _Stat(label: 'Near misses', value: '${r.nearMisses}'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  for (final s in r.steps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.success,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(s.step.title, style: tt.bodyLarge),
                          ),
                          Text(
                            '${(s.took.inMilliseconds / 1000).toStringAsFixed(1)} s',
                            style: tt.bodyMedium?.copyWith(
                              color: cs.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () =>
                        context.pushReplacement('/train/camera', extra: ex),
                    child: const Text('START REAL WORKOUT'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => context.pop(),
                    child: const Text('Back to exercise'),
                  ),
                ],
              ),
            ),
          ),
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _confetti,
              builder: (_, _) => CustomPaint(
                size: Size.infinite,
                painter: _ConfettiPainter(
                  t: _confetti.value,
                  colors: [
                    cs.primary,
                    AppColors.accentOrange,
                    AppColors.success,
                    AppColors.warning,
                    const Color(0xFF4F8EF7),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: tt.bodySmall?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confetti burst with simple projectile physics: each piece starts near the
/// top centre with its own velocity, falls under gravity, spins, and fades
/// out over the last fifth of the animation. Seeded, so it's the same burst
/// every time (and cheap: positions are computed from [t], nothing stored).
class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.t, required this.colors});

  final double t;
  final List<Color> colors;

  static const _count = 90;
  static const _seconds = 3.2;
  static const _gravity = 1.4; // screen heights / s²

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final rng = Random(7);
    final time = t * _seconds;
    final fade = t < 0.8 ? 1.0 : (1 - t) / 0.2;
    final paint = Paint();

    for (var i = 0; i < _count; i++) {
      final vx = (rng.nextDouble() - 0.5) * 0.9; // screen widths / s
      final vy = -(0.6 + rng.nextDouble() * 0.7); // up, screen heights / s
      final pieceSize = 6 + rng.nextDouble() * 7;
      final spin = (rng.nextDouble() - 0.5) * 14;
      final color = colors[i % colors.length];

      final x = (0.5 + vx * time) * size.width;
      final y = (0.22 + vy * time + 0.5 * _gravity * time * time) * size.height;
      if (y > size.height + 20) continue;

      paint.color = color.withValues(alpha: fade);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin * time);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: pieceSize,
          height: pieceSize * 0.55,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
