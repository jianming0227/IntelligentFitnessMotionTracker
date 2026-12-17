import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  late int _reps = WakeAlarm.clampReps(widget.initialReps);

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
                style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 20),
            Text('Jumping jacks to switch it off', style: tt.titleMedium),
            const SizedBox(height: 8),
            _RepCounter(
              value: _reps,
              onChanged: (n) => setState(() => _reps = n),
            ),
            const SizedBox(height: 4),
            Text(
              '${WakeAlarm.minReps} to ${WakeAlarm.maxReps}',
              textAlign: TextAlign.center,
              style: tt.bodySmall,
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

/// `[ - ]  10  [ + ]` stepper for the jack count. Hold a button to step
/// quickly; tap the number to type one. Always stays inside
/// [WakeAlarm.minReps]..[WakeAlarm.maxReps].
class _RepCounter extends StatelessWidget {
  const _RepCounter({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  void _set(int n) {
    final clamped = WakeAlarm.clampReps(n);
    if (clamped != value) onChanged(clamped);
  }

  Future<void> _typeNumber(BuildContext context) async {
    final controller = TextEditingController(text: '$value');
    final typed = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        void submit() =>
            dialogContext.pop(int.tryParse(controller.text.trim()));
        return AlertDialog(
          title: const Text('Jumping jacks'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            decoration: InputDecoration(
              helperText: '${WakeAlarm.minReps} to ${WakeAlarm.maxReps}',
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => dialogContext.pop(),
              child: const Text('Cancel'),
            ),
            TextButton(onPressed: submit, child: const Text('OK')),
          ],
        );
      },
    );
    controller.dispose();
    if (typed != null) _set(typed);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _HoldRepeatButton(
          icon: Icons.remove_rounded,
          enabled: value > WakeAlarm.minReps,
          onStep: () => _set(value - 1),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _typeNumber(context),
          child: SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: tt.displaySmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        _HoldRepeatButton(
          icon: Icons.add_rounded,
          enabled: value < WakeAlarm.maxReps,
          onStep: () => _set(value + 1),
        ),
      ],
    );
  }
}

/// Round icon button that fires [onStep] once on tap and keeps firing
/// while held down.
class _HoldRepeatButton extends StatefulWidget {
  const _HoldRepeatButton({
    required this.icon,
    required this.enabled,
    required this.onStep,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onStep;

  @override
  State<_HoldRepeatButton> createState() => _HoldRepeatButtonState();
}

class _HoldRepeatButtonState extends State<_HoldRepeatButton> {
  Timer? _repeat;

  void _start() {
    if (!widget.enabled) return;
    widget.onStep();
    _repeat?.cancel();
    _repeat = Timer(const Duration(milliseconds: 400), () {
      _repeat = Timer.periodic(
        const Duration(milliseconds: 80),
        (_) => widget.onStep(),
      );
    });
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void didUpdateWidget(_HoldRepeatButton old) {
    super.didUpdateWidget(old);
    if (!widget.enabled) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Raw pointer events, not GestureDetector: the IconButton would win the
    // tap arena and swallow a quick tap.
    return Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: IconButton.filledTonal(
        iconSize: 28,
        onPressed: widget.enabled ? () {} : null,
        icon: Icon(widget.icon),
      ),
    );
  }
}
