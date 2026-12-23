import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/utils/date_utils.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../../calendar_journal/models/journal_entry.dart';
import '../../calendar_journal/providers/journal_provider.dart';
import '../../calendar_journal/services/journal_lock_service.dart';
import '../../calendar_journal/widgets/journal_editor_view.dart';
import '../../calendar_journal/widgets/journal_entry_reader_view.dart';
import '../../habit_tracker/providers/habit_provider.dart';
import '../../todo/models/task_model.dart';
import '../../todo/providers/todo_provider.dart';
import '../../zen_mode/providers/focus_history_provider.dart';
import '../services/daily_review_service.dart';

class DailyReviewDialog extends ConsumerStatefulWidget {
  const DailyReviewDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const DailyReviewDialog(),
    );
  }

  @override
  ConsumerState<DailyReviewDialog> createState() => _DailyReviewDialogState();
}

class _DailyReviewDialogState extends ConsumerState<DailyReviewDialog> {
  final _noteController = TextEditingController();
  ReviewPeriod _selectedPeriod = ReviewPeriod.yesterday;
  String? _selectedMood;
  bool _reflectionHydratedForKey = false;
  bool _savingReflection = false;
  bool _editingDirty = false;
  String? _hydratedDateKey;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _hydrateReflection(String dateKey, JournalEntry? existing) {
    if (_reflectionHydratedForKey && _hydratedDateKey == dateKey) return;
    if (_editingDirty) return;
    _hydratedDateKey = dateKey;
    _reflectionHydratedForKey = true;
    _noteController.text = existing?.content ?? '';
    _selectedMood = existing?.mood;
  }

  Future<void> _moveTaskToTomorrow(Task task) async {
    final today = startOfLocalDay(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    final updatedDue = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
      task.dueDate?.hour ?? 9,
      task.dueDate?.minute ?? 0,
    );
    await ref
        .read(taskListProvider.notifier)
        .updateTask(
          task.copyWith(
            dueDate: updatedDue,
            reminderAt: task.reminderAt != null ? updatedDue : null,
          ),
        );
    if (mounted) {
      showSuccessSnackBar(context, 'Moved “${task.title}” to tomorrow.');
    }
  }

  Future<void> _pickTaskDate(Task task) async {
    final now = DateTime.now();
    final initial = task.dueDate != null && !task.dueDate!.isBefore(now)
        ? task.dueDate!
        : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: startOfLocalDay(now),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked == null || !mounted) return;
    final updatedDue = DateTime(
      picked.year,
      picked.month,
      picked.day,
      task.dueDate?.hour ?? 9,
      task.dueDate?.minute ?? 0,
    );
    await ref
        .read(taskListProvider.notifier)
        .updateTask(
          task.copyWith(
            dueDate: updatedDue,
            reminderAt: task.reminderAt != null ? updatedDue : null,
          ),
        );
    if (mounted) {
      showSuccessSnackBar(
        context,
        'Rescheduled “${task.title}” to ${DateFormat('MMM d').format(picked)}.',
      );
    }
  }

  Future<void> _saveReflection(DailyReviewData data) async {
    final content = _noteController.text.trim();
    if (content.isEmpty && _selectedMood == null) {
      showWarningSnackBar(context, 'Add a short note or pick a mood first.');
      return;
    }
    setState(() => _savingReflection = true);
    try {
      await ref
          .read(journalProvider.notifier)
          .saveDailyReflection(
            reflectionDate: data.dateKey,
            content: content,
            mood: _selectedMood,
            reflectionSnapshot: data.toSnapshotMap(),
          );
      if (mounted) {
        setState(() {
          _editingDirty = false;
          _savingReflection = false;
        });
        showSuccessSnackBar(context, 'Saved to journal.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _savingReflection = false);
        showErrorSnackBar(context, 'Could not save reflection.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayKey = localDateKey(now);
    ref.watch(proAccessProvider);
    final isPro = ref
        .read(proAccessProvider.notifier)
        .reviewPeriodComparisonDecision()
        .allowed;
    final tasks = ref.watch(allTaskListProvider).value ?? const [];
    final habits = ref.watch(habitListProvider).value ?? const [];
    final scheduleHistory =
        ref.watch(habitScheduleHistoryProvider).value ?? const [];
    final focusSessions = ref.watch(allFocusSessionsProvider).value ?? const [];

    final settings = ref.watch(settingsProvider).value;
    final lockState = ref.watch(journalLockProvider);
    final reflectionLocked =
        (settings?.journalLockEnabled ?? false) && !lockState.isUnlocked;

    final reflectionAsync = reflectionLocked
        ? null
        : ref.watch(dailyReflectionProvider(todayKey));
    final savedReflection = reflectionAsync?.value;
    if (!reflectionLocked &&
        reflectionAsync != null &&
        reflectionAsync.hasValue) {
      _hydrateReflection(todayKey, savedReflection);
    }

    final data = DailyReviewService.build(
      now: now,
      tasks: tasks,
      habits: habits,
      scheduleHistory: scheduleHistory,
      focusSessions: focusSessions,
      period: _selectedPeriod,
      isPro: isPro,
    );

    final greeting = switch (data.timeOfDay) {
      ReviewTimeOfDay.morning => 'Morning check-in',
      ReviewTimeOfDay.afternoon => 'Afternoon pulse',
      ReviewTimeOfDay.evening => 'Evening wrap-up',
    };
    final dateStr = DateFormat('EEE, MMM d').format(now);
    final hours = data.focusMinutesToday ~/ 60;
    final mins = data.focusMinutesToday % 60;
    final focusStr = hours > 0 ? '${hours}h ${mins}m' : '${mins}m';
    final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboardBottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withAlpha(60),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          switch (data.timeOfDay) {
                            ReviewTimeOfDay.morning => Icons.wb_sunny_outlined,
                            ReviewTimeOfDay.afternoon =>
                              Icons.light_mode_outlined,
                            ReviewTimeOfDay.evening =>
                              Icons.nightlight_round_outlined,
                          },
                          color: theme.colorScheme.primary,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Daily review',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '$greeting · $dateStr',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // 1. Personalized insight (suppressed if empty/quiet day)
                    if (data.personalizedInsight != null) ...[
                      const SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        color: theme.colorScheme.primaryContainer.withAlpha(70),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.auto_awesome_outlined,
                                size: 18,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  data.personalizedInsight!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),

                    // 2. Your progress + period selector
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Your progress',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: ReviewPeriod.values.map((period) {
                        final locked =
                            period != ReviewPeriod.yesterday && !isPro;
                        return ChoiceChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(period.label),
                              if (locked) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.workspace_premium_outlined,
                                  size: 14,
                                ),
                              ],
                            ],
                          ),
                          selected: data.selectedPeriod == period,
                          onSelected: (_) {
                            if (locked) {
                              Navigator.pop(context);
                              context.push('/upgrade');
                              return;
                            }
                            setState(() => _selectedPeriod = period);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _ProgressMetricCard(
                            label: 'Tasks done',
                            value: '${data.tasksCompletedToday}',
                            delta: data.taskComparison.delta,
                            unit: '',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ProgressMetricCard(
                            label: 'Habits',
                            value:
                                '${data.habitsCompletedToday}/${data.habitsScheduledToday}',
                            delta: data.habitComparison.delta,
                            unit: '',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ProgressMetricCard(
                            label: 'Focus',
                            value: focusStr,
                            delta: data.focusComparison.delta,
                            unit: 'm',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      data.periodLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (data.comparisonNote != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          data.comparisonNote!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (data.legacyCompletedWithoutTimestampCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${data.legacyCompletedWithoutTimestampCount} older completed tasks have no recorded completion date.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),

                    // 3. Highlights (suppressed when empty)
                    if (data.highlights.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Highlights',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final highlight in data.highlights)
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          color: theme.colorScheme.surfaceContainerLow,
                          child: ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.emoji_events_outlined,
                              color: theme.colorScheme.primary,
                              size: 20,
                            ),
                            title: Text(
                              highlight.title,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(highlight.detail),
                          ),
                        ),
                    ],

                    // 4. Unfinished business (only overdue & due-today tasks)
                    if (data.overdueTasks.isNotEmpty ||
                        data.dueTodayTasks.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Unfinished business',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final task in data.overdueTasks)
                        _UnfinishedTaskTile(
                          task: task,
                          badge: 'Overdue',
                          isOverdue: true,
                          onComplete: () => ref
                              .read(taskListProvider.notifier)
                              .toggleTask(task),
                          onMoveTomorrow: () => _moveTaskToTomorrow(task),
                          onPickDate: () => _pickTaskDate(task),
                        ),
                      for (final task in data.dueTodayTasks)
                        _UnfinishedTaskTile(
                          task: task,
                          badge: 'Due today',
                          isOverdue: false,
                          onComplete: () => ref
                              .read(taskListProvider.notifier)
                              .toggleTask(task),
                          onMoveTomorrow: () => _moveTaskToTomorrow(task),
                          onPickDate: () => _pickTaskDate(task),
                        ),
                    ],

                    // 5. Quick reflection (always available, respects journal lock)
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Quick reflection',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (!reflectionLocked && savedReflection != null)
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                              JournalEntryReaderView.open(
                                context,
                                savedReflection,
                              );
                            },
                            child: const Text('Open in journal'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (reflectionLocked)
                      Card(
                        elevation: 0,
                        color: theme.colorScheme.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(Icons.lock_outline_rounded),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Reflection is hidden while your journal is locked.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => ref
                                    .read(journalLockProvider.notifier)
                                    .authenticate(
                                      reason: 'Unlock daily reflection',
                                    ),
                                child: const Text('Unlock'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ['😊', '😌', '🎯', '😴', '🙏', '🔥'].map((
                          mood,
                        ) {
                          return ChoiceChip(
                            label: Text(
                              mood,
                              style: const TextStyle(fontSize: 16),
                            ),
                            selected: _selectedMood == mood,
                            showCheckmark: false,
                            onSelected: (selected) {
                              setState(() {
                                _selectedMood = selected ? mood : null;
                                _editingDirty = true;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _noteController,
                        minLines: 2,
                        maxLines: 5,
                        onChanged: (_) => _editingDirty = true,
                        decoration: InputDecoration(
                          hintText: savedReflection == null
                              ? 'Add a quick note about today...'
                              : 'Update today’s reflection...',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              JournalEditorView.open(
                                context,
                                targetDate: now,
                                existingEntry: savedReflection,
                                reflectionDate: savedReflection == null
                                    ? todayKey
                                    : null,
                                reflectionSnapshot: data.toSnapshotMap(),
                              );
                            },
                            icon: const Icon(Icons.open_in_full, size: 16),
                            label: const Text('Full editor'),
                          ),
                          FilledButton.icon(
                            onPressed: _savingReflection
                                ? null
                                : () => _saveReflection(data),
                            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                            label: Text(
                              savedReflection == null
                                  ? 'Save to journal'
                                  : 'Update reflection',
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final int? delta;
  final String unit;

  const _ProgressMetricCard({
    required this.label,
    required this.value,
    this.delta,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String? deltaLabel;
    if (delta != null) {
      if (delta == 0) {
        deltaLabel = 'Same';
      } else {
        final sign = delta! > 0 ? '+' : '';
        deltaLabel = '$sign$delta$unit';
      }
    }
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (deltaLabel != null) ...[
              const SizedBox(height: 2),
              Text(
                deltaLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UnfinishedTaskTile extends StatelessWidget {
  final Task task;
  final String badge;
  final bool isOverdue;
  final VoidCallback onComplete;
  final VoidCallback onMoveTomorrow;
  final VoidCallback onPickDate;

  const _UnfinishedTaskTile({
    required this.task,
    required this.badge,
    required this.isOverdue,
    required this.onComplete,
    required this.onMoveTomorrow,
    required this.onPickDate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.surfaceContainerLow,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        leading: Checkbox(value: task.completed, onChanged: (_) => onComplete()),
        title: Text(
          task.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          badge,
          style: theme.textTheme.labelSmall?.copyWith(
            color: isOverdue
                ? theme.colorScheme.error
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Reschedule options',
          onSelected: (value) {
            if (value == 'tomorrow') onMoveTomorrow();
            if (value == 'date') onPickDate();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'tomorrow',
              child: Text('Move to tomorrow'),
            ),
            PopupMenuItem(
              value: 'date',
              child: Text('Choose date...'),
            ),
          ],
        ),
      ),
    );
  }
}
