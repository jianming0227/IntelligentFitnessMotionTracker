import 'package:fitnessapp/features/alarm/models/wake_alarm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WakeAlarm.nextFire', () {
    const alarm = WakeAlarm(id: 1001, hour: 6, minute: 30);

    test('later today when the time is still ahead', () {
      expect(
        alarm.nextFire(DateTime(2026, 11, 18, 5, 0)),
        DateTime(2026, 11, 18, 6, 30),
      );
    });

    test('tomorrow when the time has passed', () {
      expect(
        alarm.nextFire(DateTime(2026, 11, 18, 7, 0)),
        DateTime(2026, 11, 19, 6, 30),
      );
    });

    test('exactly now counts as passed (no instant re-ring)', () {
      expect(
        alarm.nextFire(DateTime(2026, 11, 18, 6, 30)),
        DateTime(2026, 11, 19, 6, 30),
      );
    });

    test('rolls over the end of the month', () {
      expect(
        alarm.nextFire(DateTime(2026, 11, 30, 23, 0)),
        DateTime(2026, 12, 1, 6, 30),
      );
    });
  });

  test('formatTime uses a 12-hour clock', () {
    expect(WakeAlarm.formatTime(0, 5), '12:05 AM');
    expect(WakeAlarm.formatTime(6, 30), '6:30 AM');
    expect(WakeAlarm.formatTime(12, 0), '12:00 PM');
    expect(WakeAlarm.formatTime(23, 59), '11:59 PM');
  });

  test('JSON round trip keeps every field', () {
    const a = WakeAlarm(
      id: 1002,
      hour: 7,
      minute: 15,
      reps: 30,
      enabled: false,
      label: 'Gym day',
    );
    final b = WakeAlarm.fromJson(a.toJson());
    expect(b.toJson(), a.toJson());
  });

  test('nextAlarm picks the soonest enabled alarm', () {
    final now = DateTime(2026, 11, 18, 7, 0);
    final alarms = [
      const WakeAlarm(id: 1, hour: 6, minute: 0), // tomorrow 6:00
      const WakeAlarm(id: 2, hour: 8, minute: 0), // today 8:00
      const WakeAlarm(id: 3, hour: 7, minute: 30, enabled: false),
    ];
    final next = nextAlarm(alarms, now)!;
    expect(next.alarm.id, 2);
    expect(next.at, DateTime(2026, 11, 18, 8, 0));
    expect(nextAlarm([alarms[2]], now), isNull);
  });
}
