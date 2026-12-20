import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/app_colors.dart';
import '../../train/data/exercise_images.dart';
import '../../train/data/exercise_tutorials.dart';

/// Lets the Learn intro page drive a [TutorialStepPlayer]: play one phase
/// of the clip, then hold its end pose.
class TutorialStepPlayerController {
  _TutorialStepPlayerState? _state;

  /// Plays [segment] from its start and pauses on its last frame.
  /// With [animate] false (system "remove animations") it jumps straight
  /// to the end pose instead.
  void play(TutorialSegment segment, {bool animate = true}) =>
      _state?._play(segment, animate);
}

/// In-page JS: `ffSegment(start, end, animate)` seeks, plays and pauses on
/// the end of the phase, then posts `MvSeg`. A newer call cancels an older
/// one. `MvLoad` fires once the model is ready (also when it loaded before
/// this script ran). The clip loops in `<model-viewer>`, so running past the
/// end shows up as a jump back below `start`: treat that as finished too.
const String _stepPlayerJs = '''
(function () {
  var mv = document.querySelector('model-viewer');
  if (!mv) return;
  function send(ch, msg) {
    try { if (window[ch]) window[ch].postMessage(msg); } catch (e) {}
  }
  var token = 0, told = false;
  function ready() {
    if (told) return; told = true;
    mv.pause(); mv.currentTime = 0; send('MvLoad', 'load');
  }
  mv.addEventListener('load', ready);
  var poll = setInterval(function () {
    if (mv.loaded) { clearInterval(poll); ready(); }
  }, 200);
  window.ffSegment = function (start, end, animate) {
    var my = ++token;
    var stopAt = Math.max(start, end - 0.02);
    mv.pause();
    if (!animate) { mv.currentTime = stopAt; send('MvSeg', 'done'); return; }
    mv.currentTime = start;
    mv.play();
    function tick() {
      if (my !== token) return;
      var t = mv.currentTime;
      if (t >= stopAt || t < start - 0.05) {
        mv.pause(); mv.currentTime = stopAt; send('MvSeg', 'done'); return;
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  };
})();
''';

/// The exercise's 3D clip, paused, played one phase at a time by a
/// [TutorialStepPlayerController]. The poster covers it until the model has
/// loaded. Drag to rotate.
class TutorialStepPlayer extends StatefulWidget {
  const TutorialStepPlayer({
    super.key,
    required this.tutorial,
    required this.controller,
    required this.onReady,
    required this.onSegmentDone,
  });

  final ExerciseTutorial tutorial;
  final TutorialStepPlayerController controller;
  final VoidCallback onReady;
  final VoidCallback onSegmentDone;

  @override
  State<TutorialStepPlayer> createState() => _TutorialStepPlayerState();
}

class _TutorialStepPlayerState extends State<TutorialStepPlayer> {
  WebViewController? _web;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    super.dispose();
  }

  void _play(TutorialSegment s, bool animate) {
    _web?.runJavaScript(
      'window.ffSegment && ffSegment(${s.start}, ${s.end}, $animate)',
    );
  }

  void _onLoaded() {
    if (!mounted || _loaded) return;
    setState(() => _loaded = true);
    widget.onReady();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tutorial;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.backgroundTop, AppColors.backgroundBottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ModelViewer(
            src: t.model,
            alt: 'Step-by-step 3D exercise demonstration',
            autoPlay: false,
            animationName: t.animation,
            cameraControls: true,
            disableZoom: true,
            disablePan: true,
            interactionPrompt: InteractionPrompt.none,
            cameraOrbit: t.heroOrbit,
            cameraTarget: t.heroTarget,
            fieldOfView: t.heroFieldOfView,
            exposure: 1.1,
            shadowIntensity: 1,
            environmentImage: 'neutral',
            backgroundColor: Colors.transparent,
            loading: Loading.eager,
            debugLogging: false,
            relatedJs: _stepPlayerJs,
            javascriptChannels: {
              JavascriptChannel(
                'MvLoad',
                onMessageReceived: (_) => _onLoaded(),
              ),
              JavascriptChannel(
                'MvSeg',
                onMessageReceived: (_) {
                  if (mounted) widget.onSegmentDone();
                },
              ),
            },
            onWebViewCreated: (c) => _web = c,
          ),
          // Poster on top until the model reports it is ready.
          if (!_loaded)
            IgnorePointer(
              child: exerciseImage(
                t.poster,
                alignment: const Alignment(0, -0.3),
                fallback: (_) => const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
