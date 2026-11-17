import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/app_log.dart';
import '../../../core/widgets/pose_camera_feed.dart';
import '../data/wake_alarm_store.dart';
import '../logic/jumping_jack_counter.dart';
import '../models/wake_alarm.dart';

/// Full-screen ring screen. The alarm keeps ringing until the camera has
/// counted the required jumping jacks; back is disabled.
///
/// Escape hatch: if the camera can't start, or no rep at all has been
/// counted after [_escapeAfter], a "hold to stop" button appears so a broken
/// camera can never leave the alarm ringing forever.
class AlarmRingView extends StatefulWidget {
  const AlarmRingView({super.key, required this.request});

  final RingRequest request;

  @override
  State<AlarmRingView> createState() => _AlarmRingViewState();
}

class _AlarmRingViewState extends State<AlarmRingView> {
  static const _minConfidence = 0.5;
  static const _escapeAfter = Duration(seconds: 90);
  static const _holdToStop = Duration(seconds: 3);

  final _counter = JumpingJackCounter();
  bool _bodyOk = false;
  bool _done = false;
  bool _cameraFailed = false;
  bool _showEscape = false;
  Timer? _escapeTimer;
  Timer? _holdTimer;

  int get _target => widget.request.reps;

  @override
  void initState() {
    super.initState();
    _escapeTimer = Timer(_escapeAfter, () {
      if (mounted && !_done && _counter.reps == 0) {
        setState(() => _showEscape = true);
      }
    });
  }

  @override
  void dispose() {
    _escapeTimer?.cancel();
    _holdTimer?.cancel();
    super.dispose();
  }

  void _onPose(Pose? pose) {
    if (_done) return;
    final lm = pose == null ? null : _landmarks(pose);
    final bodyOk = lm != null;
    if (lm != null && _counter.feed(lm, DateTime.now())) {
      HapticFeedback.mediumImpact();
      if (_counter.reps >= _target) {
        _complete(viaCamera: true);
        return;
      }
    }
    setState(() => _bodyOk = bodyOk);
  }

  /// The six landmarks the counter needs, or null if any is not confident.
  JackLandmarks? _landmarks(Pose pose) {
    Pt? p(PoseLandmarkType t) {
      final l = pose.landmarks[t];
      if (l == null || l.likelihood < _minConfidence) return null;
      return (x: l.x, y: l.y);
    }

    final ls = p(PoseLandmarkType.leftShoulder);
    final rs = p(PoseLandmarkType.rightShoulder);
    final lh = p(PoseLandmarkType.leftHip);
    final rh = p(PoseLandmarkType.rightHip);
    final lw = p(PoseLandmarkType.leftWrist);
    final rw = p(PoseLandmarkType.rightWrist);
    if (ls == null ||
        rs == null ||
        lh == null ||
        rh == null ||
        lw == null ||
        rw == null) {
      return null;
    }
    return JackLandmarks(
      leftShoulder: ls,
      rightShoulder: rs,
      leftHip: lh,
      rightHip: rh,
      leftWrist: lw,
      rightWrist: rw,
    );
  }

  Future<void> _complete({required bool viaCamera}) async {
    if (_done) return;
    setState(() => _done = true);
    HapticFeedback.heavyImpact();
    AppLog.ok(
      'Alarm',
      '#${widget.request.alarmId} dismissed '
          '${viaCamera ? 'after ${_counter.reps} jumping jacks' : 'by hold-to-stop'}',
    );
    await WakeAlarmStore.dismiss(widget.request);
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: PoseCameraFeed(
          onPose: _onPose,
          onCameraError: () {
            setState(() => _cameraFailed = true);
            // No camera, no way to count: offer the escape sooner.
            _escapeTimer?.cancel();
            _escapeTimer = Timer(const Duration(seconds: 20), () {
              if (mounted && !_done) setState(() => _showEscape = true);
            });
          },
          overlay: SafeArea(child: _done ? _doneOverlay() : _ringOverlay()),
        ),
      ),
    );
  }

  Widget _ringOverlay() {
    final tt = Theme.of(context).textTheme;
    final now = TimeOfDay.now();
    final progress = _target == 0 ? 1.0 : _counter.reps / _target;
    final armsUp = _counter.phase == JackPhase.open;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          Text(
            WakeAlarm.formatTime(now.hour, now.minute),
            style: tt.displaySmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            widget.request.isTest ? 'Test alarm' : 'Rise and shine',
            style: tt.titleMedium?.copyWith(color: Colors.white70),
          ),
          const Spacer(),
          Text(
            '${_counter.reps}',
            style: tt.displayLarge?.copyWith(
              color: Colors.white,
              fontSize: 120,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          Text(
            'of $_target jumping jacks',
            style: tt.titleLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 16),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: (armsUp ? AppColors.success : Colors.white).withValues(
                alpha: 0.18,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _bodyOk
                  ? (armsUp ? 'Arms UP · now bring them down' : 'Arms DOWN · now up!')
                  : 'Step back: shoulders, hips and hands in view',
              style: tt.titleSmall?.copyWith(color: Colors.white),
            ),
          ),
          const Spacer(),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 12,
              color: AppColors.success,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
            ),
          ),
          if (_showEscape) ...[
            const SizedBox(height: 16),
            _HoldToStopButton(
              hold: _holdToStop,
              label: _cameraFailed
                  ? 'Camera unavailable · hold to stop'
                  : 'Camera not counting? Hold to stop',
              onDone: () => _complete(viaCamera: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _doneOverlay() {
    final tt = Theme.of(context).textTheme;
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.75),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wb_sunny_rounded,
              size: 96,
              color: AppColors.warning,
            ),
            const SizedBox(height: 16),
            Text(
              "You're awake!",
              style: tt.headlineMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.request.isTest
                  ? 'Test finished.'
                  : 'Alarm off. Same time tomorrow.',
              style: tt.bodyLarge?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

/// Button that must be held down for [hold] before it fires.
class _HoldToStopButton extends StatefulWidget {
  const _HoldToStopButton({
    required this.hold,
    required this.label,
    required this.onDone,
  });

  final Duration hold;
  final String label;
  final VoidCallback onDone;

  @override
  State<_HoldToStopButton> createState() => _HoldToStopButtonState();
}

class _HoldToStopButtonState extends State<_HoldToStopButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.hold,
  )..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Raw pointer events: a tap recogniser would give up on a long press.
    return Listener(
      onPointerDown: (_) => _c.forward(from: 0),
      onPointerUp: (_) => _c.reverse(),
      onPointerCancel: (_) => _c.reverse(),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white38),
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.35),
                Colors.white.withValues(alpha: 0.05),
              ],
              stops: [_c.value, _c.value],
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
