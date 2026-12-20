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
    final lms = [for (final t in landmarksFor(joints, side)) pose.landmarks[t]];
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

/// Shoulder-line to hip-line distance in pixels, or null when those four
/// landmarks aren't confident. The unit for [wristLift] and [ankleSpread],
/// so they read the same near or far from the camera.
double? torsoLength(Pose pose, double minConfidence) {
  PoseLandmark? get(PoseLandmarkType t) {
    final l = pose.landmarks[t];
    return (l == null || l.likelihood < minConfidence) ? null : l;
  }

  final ls = get(PoseLandmarkType.leftShoulder);
  final rs = get(PoseLandmarkType.rightShoulder);
  final lh = get(PoseLandmarkType.leftHip);
  final rh = get(PoseLandmarkType.rightHip);
  if (ls == null || rs == null || lh == null || rh == null) return null;
  final sx = (ls.x + rs.x) / 2, sy = (ls.y + rs.y) / 2;
  final hx = (lh.x + rh.x) / 2, hy = (lh.y + rh.y) / 2;
  final d = sqrt((sx - hx) * (sx - hx) + (sy - hy) * (sy - hy));
  return d < 10 ? null : d;
}

/// How far the wrists sit above their shoulders, in torso lengths, averaged
/// over the confident sides: about -1 arms hanging, 0 at shoulder height,
/// +1 straight overhead. Null when no side is confident.
double? wristLift(Pose pose, double minConfidence) {
  final torso = torsoLength(pose, minConfidence);
  if (torso == null) return null;
  final lifts = <double>[];
  for (final (s, w) in const [
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftWrist),
    (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightWrist),
  ]) {
    final sl = pose.landmarks[s], wl = pose.landmarks[w];
    if (sl == null || wl == null) continue;
    if (sl.likelihood < minConfidence || wl.likelihood < minConfidence) {
      continue;
    }
    lifts.add((sl.y - wl.y) / torso); // image y grows downwards
  }
  if (lifts.isEmpty) return null;
  return lifts.reduce((a, b) => a + b) / lifts.length;
}

/// Horizontal gap between the ankles in torso lengths: small with the feet
/// together, large in a lunge stride seen side-on.
double? ankleSpread(Pose pose, double minConfidence) {
  final torso = torsoLength(pose, minConfidence);
  final la = pose.landmarks[PoseLandmarkType.leftAnkle];
  final ra = pose.landmarks[PoseLandmarkType.rightAnkle];
  if (torso == null || la == null || ra == null) return null;
  if (la.likelihood < minConfidence || ra.likelihood < minConfidence) {
    return null;
  }
  return (la.x - ra.x).abs() / torso;
}
