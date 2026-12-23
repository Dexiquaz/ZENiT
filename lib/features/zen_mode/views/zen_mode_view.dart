import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/pro_access_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/utils/haptics_helper.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../../todo/models/task_model.dart';
import '../../todo/providers/todo_provider.dart';
import '../models/focus_session.dart';
import '../providers/focus_stats_provider.dart';
import '../providers/zen_mode_provider.dart';
import '../widgets/focus_settings_sheet.dart';
import 'focus_history_view.dart';
import 'zen_ambient_view.dart';

class ZenModeView extends ConsumerWidget {
  const ZenModeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(zenTimerProvider);
    final notifier = ref.read(zenTimerProvider.notifier);
    final tasks = ref.watch(allTaskListProvider).value ?? const <Task>[];
    final pendingTasks = tasks.where((t) => !t.completed).toList();
    final todayStats = ref.watch(todayTotalFocusStatsProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final canUseAmbientView = ref
        .read(proAccessProvider.notifier)
        .ambientViewDecision()
        .allowed;
    ref.watch(proAccessProvider);

    final focusMinutes = state.focusDuration.inMinutes.clamp(1, 60);
    final breakMinutes = state.breakDuration.inMinutes.clamp(1, 30);
    final silentFocus = settings?.silentFocusNotifications ?? true;
    final isBreak = state.phase == FocusSessionPhase.breakTime;
    final ringColor = isBreak
        ? theme.colorScheme.secondary
        : theme.colorScheme.primary;
    final statusLabel = state.isRunning
        ? (isBreak ? 'Break active' : 'Focus active')
        : (state.isIdle ? 'Ready' : '${state.phaseLabel} paused');

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final ringSize = math.min(
            236.0,
            math.max(176.0, constraints.maxWidth - 104),
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 40),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top bar: History & shared Focus settings
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          state.isIdle ? 'Focus timer' : statusLabel,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Focus history',
                        icon: const Icon(Icons.history_outlined),
                        onPressed: () => FocusHistoryView.open(context),
                      ),
                      IconButton(
                        tooltip: 'Focus settings',
                        icon: const Icon(Icons.tune_outlined),
                        onPressed: () => showFocusSettingsSheet(context),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Thin circular progress ring + stable-width timer digits
                  Center(
                    child: Semantics(
                      label: '${state.phaseLabel} timer ${state.timeLabel}',
                      child: SizedBox(
                        width: ringSize,
                        height: ringSize,
                        child: CustomPaint(
                          painter: _ProgressRingPainter(
                            progress: state.progress,
                            trackColor: theme.colorScheme.onSurface.withValues(
                              alpha: 0.08,
                            ),
                            progressColor: ringColor,
                            strokeWidth: 6,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  state.phaseLabel,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: ringColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  state.timeLabel,
                                  style: theme.textTheme.displayMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (!state.isIdle) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '${state.completedFocusSessions} ${state.completedFocusSessions == 1 ? 'cycle' : 'cycles'}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Linked task selector (compact) or active linked task chip
                  _TaskSelectorCard(
                    state: state,
                    pendingTasks: pendingTasks,
                    onPickTask: () => _showTaskPicker(
                      context,
                      ref,
                      pendingTasks,
                      state.linkedTaskId,
                      notifier,
                    ),
                    onClearTask: () => notifier.clearLinkedTask(),
                    onCompleteTask: () =>
                        _completeLinkedTask(context, ref, state, notifier),
                  ),

                  const SizedBox(height: 14),

                  // Idle state controls vs active state controls
                  if (state.isIdle) ...[
                    Row(
                      children: [
                        Expanded(
                          child: ActionChip(
                            avatar: const Icon(Icons.schedule_outlined, size: 18),
                            label: Text(
                              '$focusMinutes min / $breakMinutes min',
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => showFocusSettingsSheet(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilterChip(
                          avatar: Icon(
                            silentFocus
                                ? Icons.notifications_off_outlined
                                : Icons.notifications_outlined,
                            size: 16,
                          ),
                          label: const Text('Silent Focus'),
                          selected: silentFocus,
                          showCheckmark: false,
                          onSelected: (value) async {
                            ZenitHaptics.selection(ref);
                            await ref
                                .read(settingsProvider.notifier)
                                .setSilentFocusNotifications(value);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () =>
                            _startFocus(context, ref, state, notifier),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Start focus'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _DailyFocusSummary(
                      todayMinutes: todayStats?.todayMinutes ?? 0,
                      weekCycles: todayStats?.weekCycles ?? 0,
                      canUseAmbientView: canUseAmbientView,
                      onAmbientTap: () => _openAmbientOrUpgrade(
                        context,
                        canUseAmbientView,
                      ),
                    ),
                  ] else ...[
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (state.isRunning)
                          FilledButton.icon(
                            onPressed: () async {
                              ZenitHaptics.lightImpact(ref);
                              await notifier.pause();
                            },
                            icon: const Icon(Icons.pause_rounded),
                            label: const Text('Pause'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: () async {
                              ZenitHaptics.lightImpact(ref);
                              await notifier.resume();
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Resume'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            ZenitHaptics.selection(ref);
                            await notifier.skipPhase();
                          },
                          icon: const Icon(Icons.skip_next_rounded),
                          label: Text(isBreak ? 'Skip break' : 'Skip'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _confirmEndSession(context, ref, notifier),
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Text('End'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _openAmbientOrUpgrade(
                          context,
                          canUseAmbientView,
                        ),
                        icon: Icon(
                          canUseAmbientView
                              ? Icons.fullscreen_rounded
                              : Icons.workspace_premium_outlined,
                          size: 18,
                        ),
                        label: Text(
                          canUseAmbientView
                              ? 'Ambient View'
                              : 'Ambient View · Pro',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _startFocus(
    BuildContext context,
    WidgetRef ref,
    ZenTimerState state,
    ZenTimerNotifier notifier,
  ) async {
    ZenitHaptics.lightImpact(ref);
    final result = state.linkedTaskId != null
        ? await notifier.startLinkedFocus()
        : await notifier.startQuickFocus();
    if (!context.mounted) return;
    switch (result) {
      case FocusStartResult.started:
        return;
      case FocusStartResult.missingLinkedTask:
        showWarningSnackBar(context, 'Select a task to link, or start again.');
      case FocusStartResult.linkedTaskUnavailable:
        showWarningSnackBar(
          context,
          'Linked task is no longer available. Starting without a task.',
        );
    }
  }

  Future<void> _confirmEndSession(
    BuildContext context,
    WidgetRef ref,
    ZenTimerNotifier notifier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('End focus session?'),
        content: const Text(
          'Your completed cycles stay in history. The current unfinished cycle will stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('End session'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ZenitHaptics.lightImpact(ref);
      await notifier.reset();
    }
  }

  Future<void> _completeLinkedTask(
    BuildContext context,
    WidgetRef ref,
    ZenTimerState state,
    ZenTimerNotifier notifier,
  ) async {
    final tasks = ref.read(allTaskListProvider).value ?? const <Task>[];
    final linkedTask = tasks
        .where((t) => t.id == state.linkedTaskId)
        .firstOrNull;
    if (linkedTask != null) {
      await ref.read(taskListProvider.notifier).toggleTask(linkedTask);
      await notifier.clearLinkedTask();
      if (context.mounted) {
        showSuccessSnackBar(context, 'Completed “${linkedTask.title}”.');
      }
    } else if (state.linkedTaskId != null) {
      await notifier.clearLinkedTask();
    }
  }

  void _openAmbientOrUpgrade(BuildContext context, bool canUseAmbientView) {
    if (canUseAmbientView) {
      openZenAmbientView(context);
    } else {
      context.push('/upgrade');
    }
  }

  Future<void> _showTaskPicker(
    BuildContext context,
    WidgetRef ref,
    List<Task> tasks,
    int? selectedTaskId,
    ZenTimerNotifier notifier,
  ) async {
    final selected = await showModalBottomSheet<Task>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: tasks.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No pending tasks available right now.'),
              )
            : ListView.separated(
                shrinkWrap: true,
                itemCount: tasks.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, index) {
                  final task = tasks[index];
                  return ListTile(
                    leading: Icon(
                      task.id == selectedTaskId
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                    ),
                    title: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(sheet, task),
                  );
                },
              ),
      ),
    );
    if (selected != null) {
      ZenitHaptics.selection(ref);
      await notifier.setLinkedTask(
        taskId: selected.id,
        taskTitle: selected.title,
      );
    }
  }
}

class _ProgressRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  const _ProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class _TaskSelectorCard extends StatelessWidget {
  final ZenTimerState state;
  final List<Task> pendingTasks;
  final VoidCallback onPickTask;
  final VoidCallback onClearTask;
  final VoidCallback onCompleteTask;

  const _TaskSelectorCard({
    required this.state,
    required this.pendingTasks,
    required this.onPickTask,
    required this.onClearTask,
    required this.onCompleteTask,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        leading: Icon(
          state.hasLinkedTask ? Icons.task_alt_outlined : Icons.add_task,
          color: theme.colorScheme.primary,
        ),
        title: Text(
          state.hasLinkedTask
              ? (state.linkedTaskTitle ?? 'Linked task')
              : 'Link a task (optional)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        subtitle: state.hasLinkedTask
            ? (state.isRunning
                  ? const Text('Tap check to finish task')
                  : const Text('Tap to switch task'))
            : Text(
                pendingTasks.isEmpty
                    ? 'Start a quick focus session anytime'
                    : 'Track focus minutes against a task',
              ),
        onTap: state.isRunning ? null : onPickTask,
        trailing: state.hasLinkedTask
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!state.isIdle)
                    IconButton(
                      tooltip: 'Complete task',
                      icon: const Icon(Icons.check_circle_outline),
                      onPressed: onCompleteTask,
                    ),
                  if (!state.isRunning)
                    IconButton(
                      tooltip: 'Clear linked task',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: onClearTask,
                    ),
                ],
              )
            : const Icon(Icons.chevron_right, size: 20),
      ),
    );
  }
}

class _DailyFocusSummary extends StatelessWidget {
  final int todayMinutes;
  final int weekCycles;
  final bool canUseAmbientView;
  final VoidCallback onAmbientTap;

  const _DailyFocusSummary({
    required this.todayMinutes,
    required this.weekCycles,
    required this.canUseAmbientView,
    required this.onAmbientTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = todayMinutes ~/ 60;
    final m = todayMinutes % 60;
    final todayLabel = h > 0 ? '${h}h ${m}m' : '${m}m';
    return Row(
      children: [
        Expanded(
          child: Text(
            'Today: $todayLabel · $weekCycles ${weekCycles == 1 ? 'cycle' : 'cycles'} this week',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onAmbientTap,
          icon: Icon(
            canUseAmbientView
                ? Icons.fullscreen_rounded
                : Icons.workspace_premium_outlined,
            size: 16,
          ),
          label: Text(canUseAmbientView ? 'Ambient' : 'Ambient · Pro'),
        ),
      ],
    );
  }
}
