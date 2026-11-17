import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/wake_alarm_store.dart';
import '../models/wake_alarm.dart';

/// The user's wake-up alarms. Every change is saved and synced with the
/// native alarm before the state updates.
final wakeAlarmsProvider =
    AsyncNotifierProvider<WakeAlarmsNotifier, List<WakeAlarm>>(
      WakeAlarmsNotifier.new,
    );

class WakeAlarmsNotifier extends AsyncNotifier<List<WakeAlarm>> {
  @override
  Future<List<WakeAlarm>> build() => WakeAlarmStore.load();

  Future<List<WakeAlarm>> _current() async => state.value ?? await future;

  Future<void> add({
    required int hour,
    required int minute,
    required int reps,
  }) async {
    await WakeAlarmStore.ensurePermissions();
    final list = await _current();
    final alarm = WakeAlarm(
      id: WakeAlarmStore.nextId(list),
      hour: hour,
      minute: minute,
      reps: reps,
    );
    await _commit([...list, alarm]);
    await WakeAlarmStore.sync(alarm);
  }

  Future<void> save(WakeAlarm alarm) async {
    final list = await _current();
    await _commit([
      for (final a in list) a.id == alarm.id ? alarm : a,
    ]);
    await WakeAlarmStore.sync(alarm);
  }

  Future<void> setEnabled(WakeAlarm alarm, bool enabled) =>
      save(alarm.copyWith(enabled: enabled));

  Future<void> remove(WakeAlarm alarm) async {
    final list = await _current();
    await _commit([
      for (final a in list)
        if (a.id != alarm.id) a,
    ]);
    await WakeAlarmStore.sync(alarm.copyWith(enabled: false)); // cancels it
  }

  Future<void> _commit(List<WakeAlarm> list) async {
    final sorted = [...list]..sort(byTimeOfDay);
    await WakeAlarmStore.save(sorted);
    state = AsyncData(sorted);
  }
}
