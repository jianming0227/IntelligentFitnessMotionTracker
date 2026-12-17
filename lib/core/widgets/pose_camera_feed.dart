import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../features/train/widgets/pose_painter.dart';
import '../utils/app_log.dart';

/// Front camera + ML Kit pose detection + skeleton overlay, for screens that
/// only need the landmarks (guided tutorial, wake-up alarm). The workout
/// camera (`CameraView`) keeps its own pipeline.
///
/// Same load-shedding rule as the workout camera: while one frame is being
/// detected, newer frames are dropped instead of queued, so the overlay never
/// lags behind the user.
class PoseCameraFeed extends StatefulWidget {
  const PoseCameraFeed({
    super.key,
    required this.onPose,
    this.onCameraError,
    this.overlay,
  });

  /// Called once per processed frame with the first detected pose, or null
  /// when nobody is in frame.
  final void Function(Pose? pose) onPose;

  /// Called once if the camera can't start (permission denied, no camera).
  final VoidCallback? onCameraError;

  /// Drawn on top of the preview and skeleton.
  final Widget? overlay;

  @override
  State<PoseCameraFeed> createState() => _PoseCameraFeedState();
}

class _PoseCameraFeedState extends State<PoseCameraFeed> {
  final _detector = PoseDetector(
    options: PoseDetectorOptions(mode: PoseDetectionMode.stream),
  );
  CameraController? _controller;
  CameraDescription? _camera;
  List<Pose> _poses = const [];
  bool _busy = false;
  bool _failed = false;
  int _frameErrors = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        _fail('Camera permission ${status.name}');
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _fail('No cameras found');
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _camera = camera;
      _controller = ctrl;
      await ctrl.startImageStream(_process);
      AppLog.ok('PoseFeed', 'Opened ${camera.lensDirection.name} camera');
      setState(() {});
    } catch (e, st) {
      AppLog.error('PoseFeed', 'Camera failed to start', e, st);
      _fail('Camera failed to start');
    }
  }

  void _fail(String why) {
    AppLog.warn('PoseFeed', why);
    if (!mounted) return;
    setState(() => _failed = true);
    widget.onCameraError?.call();
  }

  Future<void> _process(CameraImage image) async {
    if (_busy || !mounted) return;
    _busy = true;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final poses = await _detector.processImage(input);
      if (!mounted) return;
      widget.onPose(poses.isEmpty ? null : poses.first);
      setState(() => _poses = poses);
    } catch (e, st) {
      _frameErrors++;
      if (_frameErrors == 1) {
        AppLog.error('PoseFeed', 'Frame processing failed', e, st);
      } else if (_frameErrors % 100 == 0) {
        AppLog.warn('PoseFeed', '$_frameErrors frames failed so far');
      }
    } finally {
      _busy = false;
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final camera = _camera;
    if (camera == null) return null;
    final rotation = InputImageRotationValue.fromRawValue(
      camera.sensorOrientation,
    );
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (rotation == null || format == null || image.planes.isEmpty) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  @override
  void dispose() {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      if (ctrl.value.isStreamingImages) ctrl.stopImageStream();
      ctrl.dispose();
    }
    _detector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final Widget feed;
    if (_failed) {
      feed = const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            'Camera unavailable',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    } else if (ctrl == null || !ctrl.value.isInitialized) {
      feed = const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      final preview = ctrl.value.previewSize;
      // previewSize comes in landscape; swap for portrait.
      final imageSize = preview != null
          ? Size(preview.height, preview.width)
          : Size.zero;
      feed = Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: imageSize.width,
                  height: imageSize.height,
                  child: CameraPreview(ctrl),
                ),
              ),
            ),
          ),
          if (_poses.isNotEmpty)
            CustomPaint(
              painter: PosePainter(
                poses: _poses,
                imageSize: imageSize,
                cameraLensDirection: _camera!.lensDirection,
              ),
            ),
        ],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [feed, ?widget.overlay],
    );
  }
}
