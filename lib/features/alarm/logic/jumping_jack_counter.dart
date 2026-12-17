/// Wake-up alarm: counts jumping jacks from pose landmarks.
///
/// Pure Dart (no ML Kit types) so it is unit-tested like [RepStateMachine].
/// Deliberately lenient: the goal is "you got up and moved", not perfect form.
/// A rep is one full cycle of arms DOWN → arms UP → arms DOWN.
///
/// How a frame is classified (image coordinates, y grows downward):
///   * torso = vertical distance between the shoulder line and the hip line.
///     Everything is measured relative to it, so the counter works at any
///     distance from the phone.
///   * OPEN   — both wrists are above the shoulder line by [marginRatio] × torso.
///   * CLOSED — both wrists are below the shoulder line by [marginRatio] × torso.
///   * Anything in between is UNKNOWN and keeps the current phase, which is a
///     dead band (hysteresis) so an arm hovering at shoulder height can't flicker.
///
/// A phase only commits once it has held for [minPhaseMs], which kills
/// single-frame landmark jitter.
library;

/// A 2D landmark position.
typedef Pt = ({double x, double y});

/// The six landmarks the counter needs. The camera screen only builds this
/// when every point passed the confidence check.
class JackLandmarks {
  const JackLandmarks({
    required this.leftShoulder,
    required this.rightShoulder,
    required this.leftHip,
    required this.rightHip,
    required this.leftWrist,
    required this.rightWrist,
  });

  final Pt leftShoulder;
  final Pt rightShoulder;
  final Pt leftHip;
  final Pt rightHip;
  final Pt leftWrist;
  final Pt rightWrist;
}

enum JackPhase { closed, open, unknown }

class JumpingJackCounter {
  JumpingJackCounter({this.marginRatio = 0.15, this.minPhaseMs = 120});

  /// Dead band around the shoulder line, as a fraction of torso length.
  final double marginRatio;

  /// How long a new phase must hold before it counts.
  final int minPhaseMs;

  int reps = 0;

  JackPhase _phase = JackPhase.unknown;
  JackPhase? _candidate;
  DateTime? _candidateSince;
  bool _wentUp = false;

  /// The committed phase (what the UI shows).
  JackPhase get phase => _phase;

  /// Classifies one frame. Static so it can be tested on its own.
  static JackPhase classify(JackLandmarks l, {double marginRatio = 0.15}) {
    final shoulderY = (l.leftShoulder.y + l.rightShoulder.y) / 2;
    final hipY = (l.leftHip.y + l.rightHip.y) / 2;
    final torso = hipY - shoulderY;
    // Hips must sit below shoulders by a sensible amount, otherwise the
    // person is lying down or the landmarks are garbage.
    if (torso < 10) return JackPhase.unknown;

    final margin = torso * marginRatio;
    final upLine = shoulderY - margin;
    final downLine = shoulderY + margin;

    final bothUp = l.leftWrist.y < upLine && l.rightWrist.y < upLine;
    final bothDown = l.leftWrist.y > downLine && l.rightWrist.y > downLine;
    if (bothUp) return JackPhase.open;
    if (bothDown) return JackPhase.closed;
    return JackPhase.unknown;
  }

  /// Feeds one frame. Returns true exactly when a rep completes.
  bool feed(JackLandmarks l, DateTime now) =>
      feedPhase(classify(l, marginRatio: marginRatio), now);

  /// Feeds an already classified frame (used by [feed] and by tests).
  bool feedPhase(JackPhase raw, DateTime now) {
    if (raw == JackPhase.unknown || raw == _phase) {
      // Dead band or no change: drop any half-formed transition.
      if (raw == _phase) _candidate = null;
      return false;
    }

    if (_candidate != raw) {
      _candidate = raw;
      _candidateSince = now;
      return false;
    }
    if (now.difference(_candidateSince!).inMilliseconds < minPhaseMs) {
      return false;
    }

    // Commit the new phase.
    final previous = _phase;
    _phase = raw;
    _candidate = null;

    if (raw == JackPhase.open) {
      _wentUp = true;
      return false;
    }
    // raw == closed: a rep is DOWN → UP → DOWN. The very first CLOSED after
    // start has no UP before it and doesn't count.
    if (previous == JackPhase.open && _wentUp) {
      _wentUp = false;
      reps++;
      return true;
    }
    return false;
  }

  void reset() {
    reps = 0;
    _phase = JackPhase.unknown;
    _candidate = null;
    _candidateSince = null;
    _wentUp = false;
  }
}
