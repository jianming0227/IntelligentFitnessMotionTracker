import 'dart:math';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../models/side_selector.dart';
import 'pose_joints.dart';

// Landmark helpers for screens outside the workout camera (which keeps its
// own private copies). Same rules: a landmark below the confidence threshold
// counts as missing, so a low-confidence frame never produces an angle.

/// Angle at [b] in degrees, between b→a and b→c (dot product + arccos).
double angleAt(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final bax = a.x - b.x, bay = a.y - b.y;
  final bcx = c.x - b.x, bcy = c.y - b.y;
  final lenA = sqrt(bax * bax + bay * bay);
  final lenC = sqrt(bcx * bcx + bcy * bcy);
  if (lenA == 0 || lenC == 0) return 0;
  final cosA = (bax * bcx + bay * bcy) / (lenA * lenC);
  return acos(cosA.clamp(-1.0, 1.0)) * 180 / pi;
}

/// Joint angle of the left and right side for an exercise's `joints`
/// (e.g. hip → knee → ankle). Null where that side isn't confident.
(double?, double?) sideAngles(
  Pose pose,
  List<String> joints,
  double minConfidence,
) {
  double? angleOf(BodySide side) {
    final lms = [
      for (final t in landmarksFor(joints, side)) pose.landmarks[t],
    ];
    for (final l in lms) {
      if (l == null || l.likelihood < minConfidence) return null;
    }
    return angleAt(lms[0]!, lms[1]!, lms[2]!);
  }

  return (angleOf(BodySide.left), angleOf(BodySide.right));
}

/// Nose to ankles confident: the user is genuinely in frame. ML Kit always
/// returns all 33 landmarks (guessing off-screen ones), so checking only the
/// exercise joints would pass on a half-visible body.
bool fullBodyVisible(Pose pose, double minConfidence) {
  const needed = [
    PoseLandmarkType.nose,
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftHip,
    PoseLandmarkType.rightHip,
    PoseLandmarkType.leftKnee,
    PoseLandmarkType.rightKnee,
    PoseLandmarkType.leftAnkle,
    PoseLandmarkType.rightAnkle,
  ];
  for (final t in needed) {
    final l = pose.landmarks[t];
    if (l == null || l.likelihood < minConfidence) return false;
  }
  return true;
}
