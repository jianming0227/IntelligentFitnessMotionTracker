import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/friendly_error.dart';
import '../data/wake_alarm_store.dart';
import '../models/wake_alarm.dart';
import '../providers/wake_alarm_providers.dart';

/// List of wake-up alarms. Each one only switches off after the user does
/// its jumping jacks in front of the camera. Independent of the plan.
class AlarmsView extends ConsumerWidget {
  const AlarmsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final alarmsAsync = ref.watch(wakeAlarmsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Wake-up alarms'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, ref, null),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Add alarm'),
      ),
      body: alarmsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (alarms) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(Icons.directions_run_rounded, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No snooze. The alarm only stops after your jumping '
                      'jacks, counted by the camera.',
                      style: tt.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (alarms.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  'No alarms yet.\nTap "Add alarm" to set one.',
                  textAlign: TextAlign.center,
                  style: tt.bodyLarge?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
            for (final a in alarms)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AlarmCard(
                  alarm: a,
                  onTap: () => _openEditor(context, ref, a),
                  onToggle: (v) =>
                      ref.read(wakeAlarmsProvider.notifier).setEnabled(a, v),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await WakeAlarmStore.ensurePermissions();
                await WakeAlarmStore.ringTest();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Test alarm rings in 10 seconds: 10 jumping jacks '
                        'to stop it.',
                      ),
                    ),
                  );
              },
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('Try it now (rings in 10 s)'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    WakeAlarm? existing,
  ) async {
    final now = TimeOfDay.now();
    final initial = existing == null
        ? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0)
        : TimeOfDay(hour: existing.hour, minute: existing.minute);
    final result = await showModalBottomSheet<_EditorResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AlarmEditorSheet(
        initialTime: initial,
        initialReps: existing?.reps ?? WakeAlarm.defaultReps,
        canDelete: existing != null,
      ),
    );
    if (result == null) return;
    final notifier = ref.read(wakeAlarmsProvider.notifier);
    if (result.delete && existing != null) {
      await notifier.remove(existing);
    } else if (existing == null) {
      await notifier.add(
        hour: result.time.hour,
        minute: result.time.minute,
        reps: result.reps,
      );
    } else {
      await notifier.save(
        existing.copyWith(
          hour: result.time.hour,
          minute: result.time.minute,
          reps: result.reps,
          enabled: true,
        ),
      );
    }
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({
    required this.alarm,
    required this.onTap,
    required this.onToggle,
  });

  final WakeAlarm alarm;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final dim = alarm.enabled ? 1.0 : 0.45;
    return Material(
      color: cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
          child: Row(
            children: [
              Expanded(
                child: Opacity(
                  opacity: dim,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alarm.timeLabel,
                        style: tt.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Every day · ${alarm.reps} jumping jacks',
                        style: tt.bodyMedium?.copyWith(
                          color: cs.onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Switch(value: alarm.enabled, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorResult {
  const _EditorResult(this.time, this.reps, {this.delete = false});

  final TimeOfDay time;
  final int reps;
  final bool delete;
}

class _AlarmEditorSheet extends StatefulWidget {
  const _AlarmEditorSheet({
    required this.initialTime,
    required this.initialReps,
    required this.canDelete,
  });

  final TimeOfDay initialTime;
  final int initialReps;
  final bool canDelete;

  @override
  State<_AlarmEditorSheet> createState() => _AlarmEditorSheetState();
}

class _AlarmEditorSheetState extends State<_AlarmEditorSheet> {
  late TimeOfDay _time = widget.initialTime;
  late int _reps = widget.initialReps;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Alarm time', style: tt.titleMedium),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _time,
                );
                if (picked != null) setState(() => _time = picked);
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
              ),
              child: Text(
                WakeAlarm.formatTime(_time.hour, _time.minute),
                style: tt.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('Jumping jacks to switch it off', style: tt.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final n in WakeAlarm.repChoices)
                  ChoiceChip(
                    label: Text('$n'),
                    selected: _reps == n,
                    onSelected: (_) => setState(() => _reps = n),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.pop(_EditorResult(_time, _reps)),
              child: const Text('SAVE'),
            ),
            if (widget.canDelete) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () =>
                    context.pop(_EditorResult(_time, _reps, delete: true)),
                child: const Text('Delete alarm'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
