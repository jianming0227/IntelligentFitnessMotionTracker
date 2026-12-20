import 'package:fitnessapp/features/learn/logic/learn_engine.dart';
import 'package:fitnessapp/features/learn/logic/learn_steps.dart';
import 'package:fitnessapp/features/train/models/exercise.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final squat = Exercise.all.firstWhere((e) => e.id == 'squat');
  final curl = Exercise.all.firstWhere((e) => e.id == 'bicep_curl');

  /// Feeds [angle] every 50 ms for [ms] milliseconds starting at [from];
  /// returns the events and the time after the last frame.
  (List<LearnEvent>, DateTime) run(
    LearnEngine e,
    DateTime from,
    int ms, {
    double? angle,
    bool body = true,
  }) {
    final events = <LearnEvent>[];
    var t = from;
    for (var i = 0; i <= ms; i += 50) {
      t = from.add(Duration(milliseconds: i));
      final ev = e.feed(bodyVisible: body, angle: angle, now: t);
      if (ev != null) events.add(ev);
    }
    return (events, t.add(const Duration(milliseconds: 50)));
  }

  group('defaultLearnSteps', () {
    test('frame → bottom → top → practice, for every catalog exercise', () {
      for (final ex in Exercise.all) {
        final kinds = defaultLearnSteps(ex).map((s) => s.kind).toList();
        expect(kinds, [
          LearnStepKind.getInFrame,
          LearnStepKind.reachBottom,
          LearnStepKind.reachTop,
          LearnStepKind.practiceReps,
        ], reason: ex.id);
      }
    });

    test('an exercise without wording falls back to generic steps', () {
      final custom = Exercise(
        id: 'not_in_the_wording_table',
        name: 'Custom',
        category: squat.category,
        description: '',
        joints: squat.joints,
        angleAtBottom: squat.angleAtBottom,
        targetAngleMin: squat.targetAngleMin,
        targetAngleMax: squat.targetAngleMax,
        repBottomAngleStrict: squat.repBottomAngleStrict,
        repTopAngleStrict: squat.repTopAngleStrict,
        romFullSpanDeg: squat.romFullSpanDeg,
        met: squat.met,
        primaryMuscles: squat.primaryMuscles,
      );
      final steps = defaultLearnSteps(custom);
      expect(steps[1].title, 'Start position');
      expect(steps[2].title, 'Finish position');
      expect(steps.last.reps, 3);
    });
  });

  group(
    'LearnEngine — generic lesson, squat (angle gets small at the bottom)',
    () {
      test('needs the full body visible for the hold before moving on', () {
        final e = LearnEngine(exercise: squat, steps: defaultLearnSteps(squat));
        final t0 = DateTime(2026, 1, 1);
        var (ev, t) = run(e, t0, 600, body: true);
        expect(ev, isEmpty);
        (ev, t) = run(e, t, 400, body: false); // stepped out: hold resets
        expect(e.stepIndex, 0);
        (ev, t) = run(e, t, 1000, body: true);
        expect(ev, [LearnEvent.stepComplete]);
        expect(e.current!.kind, LearnStepKind.reachBottom);
      });

      test('bottom only counts below the strict threshold, held', () {
        final e = LearnEngine(exercise: squat, steps: defaultLearnSteps(squat));
        final (_, t) = run(e, DateTime(2026, 1, 1), 1000);
        // Half squat (120°) never passes the 95° bottom threshold.
        var (ev, t2) = run(e, t, 2000, angle: 120);
        expect(ev, isEmpty);
        expect(e.approach, greaterThan(0.5));
        expect(e.inTarget, isFalse);
        // Deep enough and held 0.8 s → done.
        (ev, t2) = run(e, t2, 800, angle: 88);
        expect(ev, [LearnEvent.stepComplete]);
        expect(e.current!.kind, LearnStepKind.reachTop);
        expect(e.bestBottomAngle, 88);
      });

      test('leaving the target early is a near miss and resets the hold', () {
        final e = LearnEngine(exercise: squat, steps: defaultLearnSteps(squat));
        var (_, t) = run(e, DateTime(2026, 1, 1), 1000);
        (_, t) = run(e, t, 300, angle: 90); // in target, not long enough
        (_, t) = run(e, t, 200, angle: 130); // popped up
        expect(e.holdProgress, 0);
        final (ev, _) = run(e, t, 800, angle: 90);
        expect(ev, [LearnEvent.stepComplete]);
        expect(e.results.last.nearMisses, 1);
      });

      test('a missing frame does not reset the hold', () {
        final e = LearnEngine(exercise: squat, steps: defaultLearnSteps(squat));
        var (_, t) = run(e, DateTime(2026, 1, 1), 1000);
        (_, t) = run(e, t, 500, angle: 90);
        e.feed(bodyVisible: true, angle: null, now: t); // dropped frame
        final (ev, _) = run(e, t, 300, angle: 90);
        expect(ev, [LearnEvent.stepComplete]);
        expect(e.results.last.nearMisses, 0);
      });

      test('full tutorial ends after 3 practice reps', () {
        final e = LearnEngine(exercise: squat, steps: defaultLearnSteps(squat));
        var (_, t) = run(e, DateTime(2026, 1, 1), 1000);
        (_, t) = run(e, t, 800, angle: 88); // bottom
        (_, t) = run(e, t, 500, angle: 172); // top
        expect(e.current!.kind, LearnStepKind.practiceReps);

        final events = <LearnEvent>[];
        for (var rep = 0; rep < 3; rep++) {
          var (ev, t2) = run(e, t, 900, angle: 172);
          events.addAll(ev);
          (ev, t2) = run(e, t2, 900, angle: 85);
          events.addAll(ev);
          (ev, t2) = run(e, t2, 900, angle: 172);
          events.addAll(ev);
          t = t2;
        }
        expect(events, [LearnEvent.rep, LearnEvent.rep, LearnEvent.finished]);
        expect(e.isFinished, isTrue);
        expect(e.results, hasLength(4));
        expect(e.totalTime, greaterThan(Duration.zero));
      });
    },
  );

  group('LearnEngine — bicep curl (angle is large at the bottom)', () {
    test('bottom = straight arm, top = curled', () {
      final e = LearnEngine(exercise: curl);
      expect(e.isAtBottom(170), isTrue);
      expect(e.isAtBottom(120), isFalse);
      expect(e.isAtTop(35), isTrue);
      expect(e.isAtTop(60), isFalse);
    });

    test('approach rises as the arm curls towards the top', () {
      final e = LearnEngine(exercise: curl);
      final low = e.approachTo(150, bottom: false);
      final high = e.approachTo(60, bottom: false);
      expect(high, greaterThan(low));
      expect(e.approachTo(30, bottom: false), 1);
    });

    test('best bottom angle tracks the fullest extension', () {
      final e = LearnEngine(exercise: curl);
      final t0 = DateTime(2026, 1, 1);
      e.feed(bodyVisible: true, angle: 150, now: t0);
      e.feed(bodyVisible: true, angle: 171, now: t0);
      e.feed(bodyVisible: true, angle: 160, now: t0);
      expect(e.bestBottomAngle, 171);
    });
  });

  group('phased lessons (same steps as the 3D intro)', () {
    final press = Exercise.all.firstWhere((e) => e.id == 'shoulder_press');
    final lunge = Exercise.all.firstWhere((e) => e.id == 'lunge');

    /// Feeds one pose every 50 ms for [ms]; returns events and next time.
    (List<LearnEvent>, DateTime) hold(
      LearnEngine e,
      DateTime from,
      int ms, {
      double? angle,
      double? wrist,
      double? feet,
      bool body = true,
    }) {
      final events = <LearnEvent>[];
      var t = from;
      for (var i = 0; i <= ms; i += 50) {
        t = from.add(Duration(milliseconds: i));
        final ev = e.feed(
          bodyVisible: body,
          angle: angle,
          wristLift: wrist,
          ankleSpread: feet,
          now: t,
        );
        if (ev != null) events.add(ev);
      }
      return (events, t.add(const Duration(milliseconds: 50)));
    }

    test('every 3D exercise: steps match the intro names, 3 words max', () {
      for (final ex in Exercise.all.where((e) => e.tutorial != null)) {
        final steps = learnStepsFor(ex);
        expect(
          steps.map((s) => s.title),
          ex.tutorial!.segments.map((s) => s.name),
          reason: ex.id,
        );
        for (final s in steps) {
          expect(s.kind, LearnStepKind.pose, reason: ex.id);
          expect(
            s.title.split(' ').length,
            lessThanOrEqualTo(3),
            reason: s.title,
          );
        }
      }
    });

    test('press: straight arms overhead do not pass "Dumbbells down"', () {
      final e = LearnEngine(exercise: press);
      final (ev, _) = hold(e, DateTime(2026), 2000, angle: 170, wrist: 0.9);
      expect(ev, isEmpty);
      expect(e.stepIndex, 0);
    });

    test('press: hands still down never skips ahead', () {
      final e = LearnEngine(exercise: press);
      var (ev, t) = hold(e, DateTime(2026), 800, angle: 170, wrist: -0.9);
      expect(ev, [LearnEvent.stepComplete]); // 1 Dumbbells down
      (ev, t) = hold(e, t, 5000, angle: 170, wrist: -0.9);
      expect(ev, isEmpty);
      expect(e.current!.title, 'Lift to shoulders');
    });

    test('press: all six steps in order, finished only after "Arms down"', () {
      final e = LearnEngine(exercise: press);
      final poses = [
        (170.0, -0.9, 600), // dumbbells down
        (90.0, 0.0, 600), // rack
        (165.0, 0.9, 600), // press up
        (165.0, 0.9, 1100), // hold top
        (90.0, 0.0, 600), // lower to shoulders
        (170.0, -0.9, 600), // arms down
      ];
      var t = DateTime(2026);
      final all = <LearnEvent>[];
      for (final (angle, wrist, ms) in poses) {
        final (ev, next) = hold(e, t, ms, angle: angle, wrist: wrist);
        all.addAll(ev);
        t = next;
      }
      expect(all.where((x) => x == LearnEvent.stepComplete).length, 5);
      expect(all.last, LearnEvent.finished);
      expect(e.isFinished, isTrue);
    });

    test('lunge: feet together vs stepped forward uses the ankle gap', () {
      final e = LearnEngine(exercise: lunge);
      var (ev, t) = hold(e, DateTime(2026), 800, angle: 170, feet: 1.6);
      expect(ev, isEmpty, reason: 'feet apart is not "Feet together"');
      (ev, t) = hold(e, t, 800, angle: 170, feet: 0.2);
      expect(ev, [LearnEvent.stepComplete]);
      (ev, t) = hold(e, t, 800, angle: 170, feet: 1.6);
      expect(ev, [LearnEvent.stepComplete]);
      expect(e.current!.title, 'Lower knee');
    });

    test('a frame without the needed landmarks does not reset a hold', () {
      final e = LearnEngine(exercise: press);
      var (ev, t) = hold(e, DateTime(2026), 300, angle: 170, wrist: -0.9);
      (ev, t) = hold(e, t, 200, angle: 170); // wrists lost
      (ev, t) = hold(e, t, 250, angle: 170, wrist: -0.9);
      expect(ev, [LearnEvent.stepComplete]);
    });
  });
}
