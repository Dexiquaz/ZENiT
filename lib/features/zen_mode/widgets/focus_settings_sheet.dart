import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/utils/haptics_helper.dart';
import '../providers/zen_mode_provider.dart';

const focusTimerPresets = <(int focus, int rest, String label)>[
  (15, 3, '15 / 3'),
  (25, 5, '25 / 5'),
  (45, 10, '45 / 10'),
  (50, 10, '50 / 10'),
];

Future<void> showFocusSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const FocusSettingsSheet(),
  );
}

class FocusSettingsSheet extends ConsumerWidget {
  const FocusSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final timerState = ref.watch(zenTimerProvider);
    final notifier = ref.read(zenTimerProvider.notifier);
    final settingsAsync = ref.watch(settingsProvider);

    final focusMinutes = timerState.focusDuration.inMinutes.clamp(1, 60);
    final breakMinutes = timerState.breakDuration.inMinutes.clamp(1, 30);
    final isLocked = timerState.isRunning;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Focus settings', style: theme.textTheme.titleLarge),
            ),
            if (isLocked) ...[
              const SizedBox(height: 6),
              Text(
                'Pause or end the active session to adjust durations.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Presets (focus / break minutes)',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: focusTimerPresets.map((preset) {
                final selected =
                    focusMinutes == preset.$1 && breakMinutes == preset.$2;
                return ChoiceChip(
                  label: Text(preset.$3),
                  selected: selected,
                  onSelected: isLocked
                      ? null
                      : (_) async {
                          ZenitHaptics.selection(ref);
                          await notifier.updateFocusDuration(preset.$1);
                          await notifier.updateBreakDuration(preset.$2);
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Focus duration',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  '$focusMinutes min',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Slider(
              value: focusMinutes.toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              label: '$focusMinutes min',
              onChanged: isLocked
                  ? null
                  : (value) => notifier.updateFocusDuration(value.round()),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Break duration',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  '$breakMinutes min',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Slider(
              value: breakMinutes.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              label: '$breakMinutes min',
              onChanged: isLocked
                  ? null
                  : (value) => notifier.updateBreakDuration(value.round()),
            ),
            const Divider(height: 24),
            settingsAsync.when(
              data: (settings) => SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Silent Focus'),
                subtitle: const Text(
                  'Suppress ZENiT reminders while a focus session is active',
                ),
                value: settings.silentFocusNotifications,
                onChanged: (value) async {
                  ZenitHaptics.selection(ref);
                  await ref
                      .read(settingsProvider.notifier)
                      .setSilentFocusNotifications(value);
                },
              ),
              loading: () => const ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Silent Focus'),
                subtitle: Text('Loading preference...'),
              ),
              error: (_, __) => const ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Silent Focus'),
                subtitle: Text('Preference unavailable right now.'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
