import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../train/data/exercise_tutorials.dart';
import '../../train/models/exercise.dart';
import '../widgets/tutorial_step_player.dart';

/// Watch first, then try: the exercise's 3D clip cut into numbered phases.
/// Each tap on the main button plays the next phase and pauses on its end
/// pose; any step can be tapped to replay it. After the last step, "I'm
/// ready" opens the camera lesson. Only reached when the exercise has
/// segments (see `LearnMoveEntry`).
class LearnIntroView extends StatefulWidget {
  const LearnIntroView({super.key, required this.exercise});

  final Exercise exercise;

  @override
  State<LearnIntroView> createState() => _LearnIntroViewState();
}

class _LearnIntroViewState extends State<LearnIntroView> {
  final _player = TutorialStepPlayerController();
  final _seen = <int>{};
  bool _ready = false;
  bool _playing = false;

  /// The step shown as current: the one playing, or the last one played.
  int? _current;

  ExerciseTutorial get _tutorial => widget.exercise.tutorial!;
  List<TutorialSegment> get _steps => _tutorial.segments;

  int get _next {
    for (var i = 0; i < _steps.length; i++) {
      if (!_seen.contains(i)) return i;
    }
    return _steps.length;
  }

  bool get _allSeen => _next >= _steps.length;

  void _playStep(int i) {
    if (!_ready) return;
    setState(() {
      _current = i;
      _playing = true;
    });
    _player.play(_steps[i], animate: !MediaQuery.of(context).disableAnimations);
  }

  void _onSegmentDone() {
    setState(() {
      _playing = false;
      if (_current != null) _seen.add(_current!);
    });
  }

  void _startPractice() =>
      context.pushReplacement('/train/learn', extra: widget.exercise);

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  Expanded(
                    child: Text(
                      'How to do a ${widget.exercise.name}',
                      style: tt.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: TutorialStepPlayer(
                    tutorial: _tutorial,
                    controller: _player,
                    onReady: () => setState(() => _ready = true),
                    onSegmentDone: _onSegmentDone,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              flex: 4,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _steps.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _StepTile(
                  number: i + 1,
                  name: _steps[i].name,
                  current: _current == i,
                  seen: _seen.contains(i),
                  playing: _playing && _current == i,
                  onTap: _ready && !_playing ? () => _playStep(i) : null,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: ElevatedButton(
                onPressed: !_ready || _playing
                    ? null
                    : _allSeen
                    ? _startPractice
                    : () => _playStep(_next),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: Text(_buttonLabel),
              ),
            ),
            if (!_allSeen)
              TextButton(
                onPressed: _startPractice,
                child: const Text('Skip to practice'),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  String get _buttonLabel {
    if (!_ready) return 'Loading the 3D demo…';
    if (_playing) return 'Watch step ${_current! + 1}…';
    if (_allSeen) return "I'M READY, START PRACTICE";
    if (_seen.isEmpty) return 'PLAY STEP 1';
    return 'NEXT: STEP ${_next + 1} OF ${_steps.length}';
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.name,
    required this.current,
    required this.seen,
    required this.playing,
    required this.onTap,
  });

  final int number;
  final String name;
  final bool current;
  final bool seen;
  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final badgeColor = current
        ? AppColors.primary
        : seen
        ? AppColors.success
        : AppColors.surface;
    return Semantics(
      button: onTap != null,
      label: 'Step $number: $name${seen ? ', watched' : ''}. Tap to play.',
      excludeSemantics: true,
      child: Material(
        color: current
            ? AppColors.primary.withValues(alpha: 0.12)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: seen && !current
                      ? const Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: Colors.black,
                        )
                      : Text(
                          '$number',
                          style: tt.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: current
                                ? Colors.black
                                : AppColors.textPrimary,
                          ),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    name,
                    style: tt.titleMedium?.copyWith(
                      fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  playing ? Icons.graphic_eq_rounded : Icons.replay_rounded,
                  color: current ? AppColors.primary : AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
