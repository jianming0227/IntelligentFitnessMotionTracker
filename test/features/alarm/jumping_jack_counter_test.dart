import 'package:fitnessapp/features/alarm/logic/jumping_jack_counter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Body facing the camera: shoulders at y=200, hips at y=400 (torso 200 px,
/// so the dead band is ±30 px around the shoulder line).
JackLandmarks pose({required double leftWristY, required double rightWristY}) =>
    JackLandmarks(
      leftShoulder: (x: 150, y: 200),
      rightShoulder: (x: 250, y: 200),
      leftHip: (x: 160, y: 400),
      rightHip: (x: 240, y: 400),
      leftWrist: (x: 100, y: leftWristY),
      rightWrist: (x: 300, y: rightWristY),
    );

final armsUp = pose(leftWristY: 100, rightWristY: 110);
final armsDown = pose(leftWristY: 390, rightWristY: 380);
final shoulderHeight = pose(leftWristY: 205, rightWristY: 195);

void main() {
  group('JumpingJackCounter.classify', () {
    test('both wrists well above the shoulders is OPEN', () {
      expect(JumpingJackCounter.classify(armsUp), JackPhase.open);
    });

    test('both wrists below the shoulders is CLOSED', () {
      expect(JumpingJackCounter.classify(armsDown), JackPhase.closed);
    });

    test('wrists at shoulder height sit in the dead band', () {
      expect(JumpingJackCounter.classify(shoulderHeight), JackPhase.unknown);
    });

    test('only one arm up is not OPEN', () {
      expect(
        JumpingJackCounter.classify(pose(leftWristY: 100, rightWristY: 390)),
        JackPhase.unknown,
      );
    });

    test('lying down (no torso height) is unknown', () {
      const flat = JackLandmarks(
        leftShoulder: (x: 100, y: 300),
        rightShoulder: (x: 100, y: 320),
        leftHip: (x: 300, y: 302),
        rightHip: (x: 300, y: 318),
        leftWrist: (x: 50, y: 100),
        rightWrist: (x: 50, y: 120),
      );
      expect(JumpingJackCounter.classify(flat), JackPhase.unknown);
    });

    test('scale invariant: same pose twice as far away still classifies', () {
      const small = JackLandmarks(
        leftShoulder: (x: 75, y: 100),
        rightShoulder: (x: 125, y: 100),
        leftHip: (x: 80, y: 200),
        rightHip: (x: 120, y: 200),
        leftWrist: (x: 50, y: 50),
        rightWrist: (x: 150, y: 55),
      );
      expect(JumpingJackCounter.classify(small), JackPhase.open);
    });
  });

  group('JumpingJackCounter.feed', () {
    /// Feeds [lm] every 40 ms (25 fps) for [ms] ms; returns reps counted.
    (int, DateTime) hold(
      JumpingJackCounter c,
      JackLandmarks lm,
      DateTime from,
      int ms,
    ) {
      var counted = 0;
      var t = from;
      for (var i = 0; i <= ms; i += 40) {
        t = from.add(Duration(milliseconds: i));
        if (c.feed(lm, t)) counted++;
      }
      return (counted, t.add(const Duration(milliseconds: 40)));
    }

    test('down → up → down counts one rep', () {
      final c = JumpingJackCounter();
      var t = DateTime(2026, 1, 1, 6, 30);
      int n;
      (n, t) = hold(c, armsDown, t, 300);
      expect(n, 0);
      (n, t) = hold(c, armsUp, t, 300);
      expect(n, 0);
      (n, t) = hold(c, armsDown, t, 300);
      expect(n, 1);
      expect(c.reps, 1);
    });

    test('ten jacks count ten', () {
      final c = JumpingJackCounter();
      var t = DateTime(2026, 1, 1, 6, 30);
      (_, t) = hold(c, armsDown, t, 300);
      for (var i = 0; i < 10; i++) {
        (_, t) = hold(c, armsUp, t, 250);
        (_, t) = hold(c, armsDown, t, 250);
      }
      expect(c.reps, 10);
    });

    test('starting with arms up: the first full DOWN completes the rep', () {
      final c = JumpingJackCounter();
      var t = DateTime(2026, 1, 1, 6, 30);
      (_, t) = hold(c, armsUp, t, 300);
      (_, t) = hold(c, armsDown, t, 300);
      // The first DOWN after an initial UP completes that half rep.
      expect(c.reps, 1);
      (_, t) = hold(c, armsDown, t, 300);
      expect(c.reps, 1);
    });

    test('a single-frame flicker does not count', () {
      final c = JumpingJackCounter(minPhaseMs: 120);
      var t = DateTime(2026, 1, 1, 6, 30);
      (_, t) = hold(c, armsDown, t, 300);
      // One 40 ms frame of "arms up" (jitter), then back down.
      c.feed(armsUp, t);
      t = t.add(const Duration(milliseconds: 40));
      (_, t) = hold(c, armsDown, t, 300);
      expect(c.reps, 0);
      expect(c.phase, JackPhase.closed);
    });

    test('hovering at shoulder height never counts', () {
      final c = JumpingJackCounter();
      var t = DateTime(2026, 1, 1, 6, 30);
      (_, t) = hold(c, armsDown, t, 300);
      for (var i = 0; i < 5; i++) {
        (_, t) = hold(c, shoulderHeight, t, 300);
        (_, t) = hold(c, armsDown, t, 300);
      }
      expect(c.reps, 0);
    });

    test('reset clears the count', () {
      final c = JumpingJackCounter();
      var t = DateTime(2026, 1, 1, 6, 30);
      (_, t) = hold(c, armsDown, t, 300);
      (_, t) = hold(c, armsUp, t, 300);
      (_, t) = hold(c, armsDown, t, 300);
      c.reset();
      expect(c.reps, 0);
      expect(c.phase, JackPhase.unknown);
    });
  });
}
