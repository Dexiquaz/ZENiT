import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../shared/utils/date_utils.dart';
import '../../habit_tracker/providers/habit_provider.dart';
import '../../todo/providers/todo_provider.dart';
import '../../zen_mode/providers/focus_stats_provider.dart';

class DailyReviewDialog extends ConsumerWidget {
  const DailyReviewDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SingleChildScrollView(child: DailyReviewDialog()),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final focusStats = ref.watch(todayTotalFocusStatsProvider);
    final taskState = ref.watch(allTaskListProvider);
    final habitState = ref.watch(habitListProvider);

    final today = DateTime.now();
    final dateStr = DateFormat('EEE, MMM d').format(today);

    final tasks = taskState.value ?? [];
    final completedTasks = tasks.where((t) => t.completed).length;
    final totalTasks = tasks.length;

    final habits = habitState.value ?? [];
    final completedHabits = habits.where((h) {
      return h.completionDates.any((d) => isSameDay(d, today));
    }).length;
    final totalHabits = habits.length;

    final todayFocusMinutes = focusStats.value?.todayMinutes ?? 0;
    final hours = todayFocusMinutes ~/ 60;
    final mins = todayFocusMinutes % 60;
    final focusTimeStr = hours > 0 ? '${hours}h ${mins}m' : '${mins}m';

    // Contextual Win
    String winText = 'Focus time today: $focusTimeStr';
    if (todayFocusMinutes >= 60) {
      winText = 'You logged $focusTimeStr of focus today.';
    } else if (totalTasks > 0 && completedTasks == totalTasks) {
      winText = 'Every task on your list is complete';
    } else if (totalHabits > 0 && completedHabits == totalHabits) {
      winText = 'You completed all of your habits today.';
    } else if (completedTasks >= 3) {
      winText = 'Completed tasks: $completedTasks';
    }

    final pendingTasks = tasks.where((t) => !t.completed).length;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 24,
        left: 24,
        right: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withAlpha(60),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Header
          Row(
            children: [
              Icon(
                Icons.nightlight_round_outlined,
                color: theme.colorScheme.primary,
                size: 26,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daily review',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    dateStr,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 3 Metric Cards Row
          Row(
            children: [
              Expanded(
                child: _MetricCard(value: focusTimeStr, label: 'Focus time'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '$completedTasks / $totalTasks',
                  label: 'Tasks done',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '$completedHabits / $totalHabits',
                  label: 'Habits kept',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Today's Win Card
          Card(
            color: theme.colorScheme.primaryContainer.withAlpha(80),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.colorScheme.primary.withAlpha(50)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Today’s win',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    winText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.4,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tomorrow's Outlook
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.wb_sunny_outlined,
                    size: 20,
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tomorrow',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pendingTasks > 0
                              ? 'You have $pendingTasks tasks left to plan for tomorrow.'
                              : 'Nothing is left on your task list for tomorrow.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Close button
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Done for today'),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String value;
  final String label;

  const _MetricCard({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }
}
