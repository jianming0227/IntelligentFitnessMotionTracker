/// A daily wake-up alarm that only stops after [reps] jumping jacks.
///
/// Independent of the workout plan: stored on the device, never sent to
/// Gemini or Supabase.
class WakeAlarm {
  const WakeAlarm({
    required this.id,
    required this.hour,
    required this.minute,
    this.reps = defaultReps,
    this.enabled = true,
    this.label = 'Wake up',
  });

  static const defaultReps = 10;
  static const minReps = 5;
  static const maxReps = 50;

  /// Keeps a chosen jack count inside [minReps]..[maxReps].
  static int clampReps(int n) => n.clamp(minReps, maxReps);

  /// Id handed to the alarm plugin. Must not be 0 or -1.
  final int id;
  final int hour;
  final int minute;
  final int reps;
  final bool enabled;
  final String label;

  /// The next moment this alarm should ring: today if the time is still
  /// ahead, otherwise tomorrow.
  DateTime nextFire(DateTime now) {
    final today = DateTime(now.year, now.month, now.day, hour, minute);
    return today.isAfter(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1, hour, minute);
  }

  /// e.g. "6:30 AM".
  String get timeLabel => formatTime(hour, minute);

  static String formatTime(int hour, int minute) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$h12:$mm ${hour < 12 ? 'AM' : 'PM'}';
  }

  WakeAlarm copyWith({
    int? hour,
    int? minute,
    int? reps,
    bool? enabled,
    String? label,
  }) => WakeAlarm(
    id: id,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    reps: reps ?? this.reps,
    enabled: enabled ?? this.enabled,
    label: label ?? this.label,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'hour': hour,
    'minute': minute,
    'reps': reps,
    'enabled': enabled,
    'label': label,
  };

  factory WakeAlarm.fromJson(Map<String, dynamic> j) => WakeAlarm(
    id: j['id'] as int,
    hour: j['hour'] as int,
    minute: j['minute'] as int,
    reps: (j['reps'] as int?) ?? defaultReps,
    enabled: (j['enabled'] as bool?) ?? true,
    label: (j['label'] as String?) ?? 'Wake up',
  );
}

/// Sort order for lists: earliest time of day first.
int byTimeOfDay(WakeAlarm a, WakeAlarm b) =>
    (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute);

/// The enabled alarm that rings soonest after [now], with when it rings.
({WakeAlarm alarm, DateTime at})? nextAlarm(
  List<WakeAlarm> alarms,
  DateTime now,
) {
  ({WakeAlarm alarm, DateTime at})? best;
  for (final a in alarms.where((a) => a.enabled)) {
    final at = a.nextFire(now);
    if (best == null || at.isBefore(best.at)) best = (alarm: a, at: at);
  }
  return best;
}

/// What the ring screen needs, carried in the alarm plugin's payload so it
/// survives the app being killed and relaunched by the alarm.
class RingRequest {
  const RingRequest({
    required this.alarmId,
    required this.reps,
    this.isTest = false,
  });

  final int alarmId;
  final int reps;

  /// Test rings (the "Try it now" button) are not rescheduled.
  final bool isTest;
}
