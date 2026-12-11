import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../shared/utils/date_utils.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../../habit_tracker/models/habit.dart';
import '../../habit_tracker/providers/habit_provider.dart';
import '../../todo/models/task_model.dart';
import '../../todo/providers/todo_provider.dart';
import '../../zen_mode/providers/focus_stats_provider.dart';
import '../../zen_mode/providers/zen_mode_provider.dart';
import '../widgets/daily_review_dialog.dart';

class DashboardView extends ConsumerWidget {
  const DashboardView({super.key});

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) {
      return 'Good morning.';
    } else if (hour >= 12 && hour < 17) {
      return 'Good afternoon.';
    } else if (hour >= 17 && hour < 21) {
      return 'Good evening.';
    } else {
      return 'Time to wind down.';
    }
  }

  int _getWeekCompletions(Habit habit, DateTime now) {
    final startOfWeek = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final endOfWeek = startOfWeek.add(const Duration(days: 7));
    return habit.completionDates
        .where((d) => !d.isBefore(startOfWeek) && d.isBefore(endOfWeek))
        .length;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final dateFormatted = DateFormat('EEE • MMM d').format(now).toUpperCase();

    final habitState = ref.watch(habitListProvider);
    final taskState = ref.watch(allTaskListProvider);
    final zenState = ref.watch(zenTimerProvider);
    final todayFocusStats = ref.watch(todayTotalFocusStatsProvider);

    final habits = habitState.value ?? [];
    final tasks = taskState.value ?? [];
    final pendingTasks = tasks.where((t) => !t.completed).toList();

    int priorityScore(TaskPriority p) => switch (p) {
      TaskPriority.high => 3,
      TaskPriority.medium => 2,
      TaskPriority.low => 1,
    };

    pendingTasks.sort((a, b) {
      // 1. Pinned tasks first
      if (a.pinned && !b.pinned) return -1;
      if (!a.pinned && b.pinned) return 1;

      // 2. Tasks with due dates first
      if (a.dueDate != null && b.dueDate == null) return -1;
      if (a.dueDate == null && b.dueDate != null) return 1;
      if (a.dueDate != null && b.dueDate != null) {
        final comp = a.dueDate!.compareTo(b.dueDate!);
        if (comp != 0) return comp;
      }

      // 3. Higher priority score first
      final pA = priorityScore(a.priority);
      final pB = priorityScore(b.priority);
      if (pA != pB) return pB.compareTo(pA);

      // 4. Newest first
      return b.createdAt.compareTo(a.createdAt);
    });

    final pinnedTasks = pendingTasks.where((t) => t.pinned).toList();

    // Determine primary top task for NEXT FOCUS
    final Task? nextTask = pinnedTasks.isNotEmpty
        ? pinnedTasks.first
        : (pendingTasks.isNotEmpty ? pendingTasks.first : null);

    final completedHabitsCount = habits.where((h) {
      return h.completionDates.any((d) => isSameDay(d, now));
    }).length;

    final focusMinutes = todayFocusMinutes(todayFocusStats, zenState);
    final hours = focusMinutes ~/ 60;
    final mins = focusMinutes % 60;
    final focusLabel = hours > 0 ? '${hours}h ${mins}m' : '${mins}m';

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(taskListProvider);
          ref.invalidate(habitListProvider);
          ref.invalidate(todayTotalFocusStatsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          children: [
            // 1. Contextual Header
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateFormatted,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _getGreeting(),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 2. Daily Summary Strip
            InkWell(
              onTap: () => DailyReviewDialog.show(context),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withAlpha(40),
                    width: 0.8,
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceAround,
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    _MetricPill(
                      icon: Icons.checklist_rtl_outlined,
                      value: '${pendingTasks.length}',
                      label: 'TASKS',
                    ),
                    _MetricPill(
                      icon: Icons.track_changes_outlined,
                      value: '$completedHabitsCount/${habits.length}',
                      label: 'HABITS',
                    ),
                    _MetricPill(
                      icon: Icons.timer_outlined,
                      value: focusLabel,
                      label: 'FOCUS',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 3. Primary Next Action: NEXT FOCUS Card
            _buildNextFocusCard(context, ref, zenState, nextTask),
            const SizedBox(height: 24),

            // 4. YOUR PRIORITIES (Today's Tasks)
            _buildPrioritiesSection(context, ref, taskState, pendingTasks),
            const SizedBox(height: 24),

            // 5. TODAY'S HABITS
            _buildHabitsSection(context, ref, habitState, habits, now),
            const SizedBox(height: 24),

            // 6. Evening Review Banner
            _buildReviewBanner(context),
          ],
        ),
      ),
    );
  }

  int todayFocusMinutes(
    AsyncValue<TaskFocusStats> todayFocusStats,
    ZenTimerState zenState,
  ) {
    return todayFocusStats.value?.todayMinutes ?? 0;
  }

  Widget _buildNextFocusCard(
    BuildContext context,
    WidgetRef ref,
    ZenTimerState zenState,
    Task? nextTask,
  ) {
    final theme = Theme.of(context);
    final isRunning = zenState.isRunning;
    final isPaused = !zenState.isIdle && !isRunning;

    return Card(
      elevation: 0,
      color: theme.colorScheme.primaryContainer.withAlpha(90),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.primary.withAlpha(80),
          width: 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isRunning ? Icons.timelapse : Icons.bolt,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isRunning
                        ? 'FOCUS SESSION ACTIVE'
                        : isPaused
                        ? 'FOCUS SESSION PAUSED'
                        : 'NEXT FOCUS SPRINT',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
                if (isRunning || isPaused)
                  Text(
                    zenState.timeLabel,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.primary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              isRunning || isPaused
                  ? (zenState.hasLinkedTask
                        ? (zenState.linkedTaskTitle ?? 'Focus sprint')
                        : 'Freeform Focus sprint')
                  : (nextTask != null
                        ? nextTask.title
                        : 'Ready for a 25-minute deep focus sprint.'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              isRunning
                  ? 'Focus engine is running. Tap to open timer controls.'
                  : isPaused
                  ? 'Paused. Ready to resume when you are.'
                  : nextTask != null
                  ? 'Your highest priority task today.'
                  : 'Start without a linked task or choose one below.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  if (isRunning || isPaused) {
                    context.go('/focus');
                  } else {
                    final notifier = ref.read(zenTimerProvider.notifier);
                    if (nextTask != null) {
                      await notifier.setLinkedTask(
                        taskId: nextTask.id,
                        taskTitle: nextTask.title,
                      );
                    }
                    await notifier.startQuickFocus();
                    if (context.mounted) {
                      context.go('/focus');
                    }
                  }
                },
                icon: Icon(
                  isRunning || isPaused
                      ? Icons.arrow_forward_rounded
                      : Icons.play_arrow_rounded,
                ),
                label: Text(
                  isRunning
                      ? 'CONTINUE FOCUS'
                      : isPaused
                      ? 'RESUME FOCUS'
                      : (nextTask != null
                            ? 'START FOCUS ON THIS TASK'
                            : 'START 25-MIN FOCUS'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrioritiesSection(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Task>> taskState,
    List<Task> pendingTasks,
  ) {
    final theme = Theme.of(context);
    final topTasks = pendingTasks.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              'YOUR PRIORITIES',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                letterSpacing: 2.0,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/tasks'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                'SEE ALL (${pendingTasks.length}) →',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (taskState.isLoading && !taskState.hasValue)
          const ModuleCardListSkeleton(
            itemCount: 3,
            shrinkWrap: true,
            horizontalPadding: 0,
            topPadding: 0,
            bottomPadding: 0,
          )
        else if (taskState.hasError && !taskState.hasValue)
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    color: theme.colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Failed to load priorities',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(taskListProvider),
                    child: const Text('RETRY'),
                  ),
                ],
              ),
            ),
          )
        else if (topTasks.isEmpty)
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: theme.colorScheme.outline,
                    size: 24,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'All caught up! No pending priorities for today.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => context.go('/tasks'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('ADD TASK'),
                  ),
                ],
              ),
            ),
          )
        else
          ...topTasks.map((task) => _PriorityTaskTile(task: task)),
      ],
    );
  }

  Widget _buildHabitsSection(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Habit>> habitState,
    List<Habit> habits,
    DateTime now,
  ) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              'TODAY\'S HABITS',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                letterSpacing: 2.0,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/habits'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                'MANAGE →',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (habitState.isLoading && !habitState.hasValue)
          const ModuleCardListSkeleton(
            itemCount: 3,
            shrinkWrap: true,
            horizontalPadding: 0,
            topPadding: 0,
            bottomPadding: 0,
          )
        else if (habitState.hasError && !habitState.hasValue)
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    color: theme.colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Failed to load habits',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(habitListProvider),
                    child: const Text('RETRY'),
                  ),
                ],
              ),
            ),
          )
        else if (habits.isEmpty)
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(
                    Icons.track_changes_outlined,
                    color: theme.colorScheme.outline,
                    size: 24,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'No daily habits created yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => context.go('/habits'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('ADD HABIT'),
                  ),
                ],
              ),
            ),
          )
        else
          ...habits.map((habit) {
            final isDoneToday = habit.completionDates.any(
              (d) => isSameDay(d, now),
            );
            final weekDone = _getWeekCompletions(habit, now);
            return _HabitInlineTile(
              habit: habit,
              isDoneToday: isDoneToday,
              weekDoneCount: weekDone,
              currentWeekday: now.weekday,
            );
          }),
      ],
    );
  }

  Widget _buildReviewBanner(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withAlpha(40),
          width: 0.8,
        ),
      ),
      child: InkWell(
        onTap: () => DailyReviewDialog.show(context),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondary.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.nightlight_round_outlined,
                  size: 22,
                  color: theme.colorScheme.secondary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EVENING REVIEW',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.secondary,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Reflect on your focus, habits, and glance at tomorrow.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _MetricPill({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PriorityTaskTile extends ConsumerWidget {
  final Task task;

  const _PriorityTaskTile({required this.task});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withAlpha(30),
          width: 0.8,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Checkbox(
          value: task.completed,
          onChanged: (_) {
            ref.read(taskListProvider.notifier).toggleTask(task);
          },
        ),
        title: Text(
          task.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            decoration: task.completed ? TextDecoration.lineThrough : null,
            color: task.completed
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (task.pinned)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.push_pin,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
              ),
            IconButton(
              tooltip: 'Start Focus on this task',
              icon: Icon(
                Icons.play_circle_outline,
                size: 22,
                color: theme.colorScheme.primary,
              ),
              onPressed: () async {
                final zenNotifier = ref.read(zenTimerProvider.notifier);
                await zenNotifier.setLinkedTask(
                  taskId: task.id,
                  taskTitle: task.title,
                );
                await zenNotifier.startQuickFocus();
                if (context.mounted) {
                  context.go('/focus');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitInlineTile extends ConsumerWidget {
  final Habit habit;
  final bool isDoneToday;
  final int weekDoneCount;
  final int currentWeekday;

  const _HabitInlineTile({
    required this.habit,
    required this.isDoneToday,
    required this.weekDoneCount,
    required this.currentWeekday,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: isDoneToday
          ? theme.colorScheme.surfaceContainerHighest.withAlpha(50)
          : theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withAlpha(30),
          width: 0.8,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        onTap: () {
          ref
              .read(habitListProvider.notifier)
              .toggleHabitCompletion(habit, DateTime.now());
        },
        leading: IconButton(
          icon: Icon(
            isDoneToday ? Icons.check_circle : Icons.radio_button_unchecked,
            color: isDoneToday
                ? theme.colorScheme.primary
                : theme.colorScheme.outline,
            size: 22,
          ),
          onPressed: () {
            ref
                .read(habitListProvider.notifier)
                .toggleHabitCompletion(habit, DateTime.now());
          },
        ),
        title: Text(
          habit.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            decoration: isDoneToday ? TextDecoration.lineThrough : null,
            color: isDoneToday
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$weekDoneCount of $currentWeekday days this week',
          style: theme.textTheme.labelSmall?.copyWith(
            color: isDoneToday
                ? theme.colorScheme.primary.withAlpha(200)
                : theme.colorScheme.outline,
            fontWeight: FontWeight.w600,
            fontSize: 10,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right,
          size: 16,
          color: theme.colorScheme.outline.withAlpha(120),
        ),
      ),
    );
  }
}
