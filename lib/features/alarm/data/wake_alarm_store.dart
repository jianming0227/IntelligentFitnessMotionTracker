import 'dart:convert';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/app_log.dart';
import '../models/wake_alarm.dart';

/// Stores wake alarms on the device and keeps the native alarm plugin in step.
///
/// The `alarm` plugin only knows one-off alarms. "Daily" is ours: every time
/// an alarm is dismissed (or the app starts) the next occurrence is scheduled.
class WakeAlarmStore {
  WakeAlarmStore._();

  /// Not keyed by user id: an alarm belongs to the phone, not the account.
  static const prefsKey = 'wake_alarms';

  /// Reserved id for the "Try it now" ring.
  static const testAlarmId = 999;

  static Future<List<WakeAlarm>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null) return [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          WakeAlarm.fromJson(j as Map<String, dynamic>),
      ]..sort(byTimeOfDay);
    } catch (e, st) {
      AppLog.error('Alarm', 'Stored alarms unreadable, starting empty', e, st);
      return [];
    }
  }

  static Future<void> save(List<WakeAlarm> alarms) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefsKey,
      jsonEncode([for (final a in alarms) a.toJson()]),
    );
  }

  /// Next free id. Starts at 1001 so it never collides with [testAlarmId].
  static int nextId(List<WakeAlarm> alarms) => alarms.isEmpty
      ? 1001
      : alarms.map((a) => a.id).reduce((a, b) => a > b ? a : b) + 1;

  /// Schedules [a] at its next occurrence, or cancels it when disabled.
  static Future<void> sync(WakeAlarm a) async {
    if (!a.enabled) {
      await Alarm.stop(a.id);
      return;
    }
    final at = a.nextFire(DateTime.now());
    final ok = await Alarm.set(
      alarmSettings: _settings(
        id: a.id,
        at: at,
        reps: a.reps,
        title: a.label,
      ),
    );
    if (ok) {
      AppLog.ok('Alarm', '#${a.id} set for $at (${a.reps} jacks)');
    } else {
      AppLog.warn('Alarm', '#${a.id} could not be scheduled');
    }
  }

  /// On app start: make sure every enabled alarm has a future ring queued.
  /// Covers alarms that already rang, were ignored, or were wiped by sign-out.
  static Future<void> resyncAll() async {
    try {
      final alarms = await load();
      final scheduled = {for (final s in await Alarm.getAlarms()) s.id: s};
      final now = DateTime.now();
      for (final a in alarms) {
        final s = scheduled[a.id];
        final upToDate = a.enabled && s != null && s.dateTime.isAfter(now);
        // A ringing alarm must not be rescheduled under the user's feet.
        if (upToDate || await Alarm.isRinging(a.id)) continue;
        await sync(a);
      }
    } catch (e, st) {
      AppLog.error('Alarm', 'Resync failed', e, st);
    }
  }

  /// Called once the jumping jacks are done.
  static Future<void> dismiss(RingRequest r) async {
    await Alarm.stop(r.alarmId);
    if (r.isTest) return;
    final alarms = await load();
    for (final a in alarms) {
      if (a.id == r.alarmId) await sync(a); // queues tomorrow
    }
  }

  /// "Try it now": rings in [delay] so the whole flow can be demoed.
  static Future<void> ringTest({
    int reps = 10,
    Duration delay = const Duration(seconds: 10),
  }) async {
    await Alarm.set(
      alarmSettings: _settings(
        id: testAlarmId,
        at: DateTime.now().add(delay),
        reps: reps,
        title: 'Test alarm',
        isTest: true,
      ),
    );
  }

  /// Notification (Android 13+) and exact-alarm (Android 12+) permissions.
  /// Without them the alarm may be silent or late.
  static Future<void> ensurePermissions() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
    if (await Permission.scheduleExactAlarm.isDenied) {
      await Permission.scheduleExactAlarm.request();
    }
  }

  /// Reads the ring screen's arguments back from the plugin payload.
  static RingRequest requestFor(AlarmSettings s) {
    var reps = WakeAlarm.defaultReps;
    var isTest = s.id == testAlarmId;
    final payload = s.payload;
    if (payload != null) {
      try {
        final j = jsonDecode(payload) as Map<String, dynamic>;
        reps = (j['reps'] as int?) ?? reps;
        isTest = (j['test'] as bool?) ?? isTest;
      } catch (_) {
        // Old or foreign payload: fall back to defaults.
      }
    }
    return RingRequest(alarmId: s.id, reps: reps, isTest: isTest);
  }

  static AlarmSettings _settings({
    required int id,
    required DateTime at,
    required int reps,
    required String title,
    bool isTest = false,
  }) => AlarmSettings(
    id: id,
    dateTime: at,
    assetAudioPath: null, // device default alarm sound
    loopAudio: true,
    vibrate: true,
    androidFullScreenIntent: true,
    // Needs an extra manifest service; not worth it for this feature.
    warningNotificationOnKill: false,
    volumeSettings: const VolumeSettings.fixed(
      volume: 0.8,
      volumeEnforced: true,
    ),
    // No stop button on purpose: the only way out is the ring screen.
    notificationSettings: NotificationSettings(
      title: title,
      body: 'Do $reps jumping jacks to switch it off',
    ),
    payload: jsonEncode({'reps': reps, 'test': isTest}),
  );
}
