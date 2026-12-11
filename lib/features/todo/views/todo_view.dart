import 'package:flutter/material.dart';
import '../../../shared/widgets/module_bottom_action.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../../zen_mode/providers/focus_stats_provider.dart';
import '../../zen_mode/providers/zen_mode_provider.dart';
import '../models/task_model.dart';
import '../providers/todo_provider.dart';
import '../widgets/task_detail_dialog.dart';

class TodoView extends ConsumerWidget {
  const TodoView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectListProvider);
    final tasksData = ref.watch(allTaskListProvider);
    final selectedProject = ref.watch(selectedProjectProvider);
    final proNotifier = ref.read(proAccessProvider.notifier);
    final taskList = tasksData.hasValue ? tasksData.value! : <Task>[];
    final activeTaskCount = taskList.where((task) => !task.completed).length;
    final taskGateDecision = proNotifier.taskCreationDecision(activeTaskCount);
    final canCreateTask = taskGateDecision.allowed;

    return Scaffold(
      bottomNavigationBar: ModuleBottomAction(
        onPressed: canCreateTask
            ? () => _showTaskEditor(context, ref)
            : () => context.push('/upgrade'),
        icon: canCreateTask ? Icons.add : Icons.workspace_premium_outlined,
        label: 'ADD TASK',
      ),
      body: Column(
        children: [
          // Project chips
          SizedBox(
            height: 56,
            child: projects.when(
              data: (list) {
                if (selectedProject != null &&
                    !list.any((project) => project.id == selectedProject)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    ref.read(selectedProjectProvider.notifier).select(null);
                  });
                }

                return ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  children: [
                    FilterChip(
                      label: const Text('ALL'),
                      selected: selectedProject == null,
                      onSelected: (selected) => ref
                          .read(selectedProjectProvider.notifier)
                          .select(null),
                    ),
                    const SizedBox(width: 8),
                    ...list.map(
                      (p) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _ProjectChip(
                          project: p,
                          isSelected: selectedProject == p.id,
                          onSelected: (selected) => ref
                              .read(selectedProjectProvider.notifier)
                              .select(selected ? p.id : null),
                          onDeleted: () =>
                              _showDeleteProjectConfirm(context, ref, p),
                        ),
                      ),
                    ),
                    ActionChip(
                      label: const Text('+ CATEGORY'),
                      onPressed: () => _showAddProjectDialog(context, ref),
                    ),
                  ],
                );
              },
              loading: () => const ModuleChipRowSkeleton(chipCount: 5),
              error: (_, __) => Center(
                child: TextButton.icon(
                  onPressed: () => ref.invalidate(projectListProvider),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry categories'),
                ),
              ),
            ),
          ),
          // Task list
          Expanded(
            child: tasksData.when(
              data: (allTasks) {
                final list = selectedProject == null
                    ? allTasks
                    : allTasks
                          .where((task) => task.projectId == selectedProject)
                          .toList();

                if (list.isEmpty) {
                  return ModuleEmptyState(
                    icon: Icons.task_alt_outlined,
                    title: selectedProject == null
                        ? 'No tasks yet'
                        : 'No tasks in this category',
                    subtitle: selectedProject == null
                        ? 'Use ADD TASK below to create your first task.'
                        : 'Use ADD TASK below or switch back to ALL.',
                  );
                }

                int priorityScore(TaskPriority p) => switch (p) {
                  TaskPriority.high => 3,
                  TaskPriority.medium => 2,
                  TaskPriority.low => 1,
                };

                int compareTasks(Task a, Task b) {
                  // Keep pinned tasks at the top of the pending stack.
                  if (a.pinned && !b.pinned) return -1;
                  if (!a.pinned && b.pinned) return 1;

                  // 1. Put tasks with deadlines first
                  if (a.dueDate != null && b.dueDate == null) return -1;
                  if (a.dueDate == null && b.dueDate != null) return 1;

                  if (a.dueDate != null && b.dueDate != null) {
                    // 2. Compare only the Date (Y-M-D)
                    final dateA = DateTime(
                      a.dueDate!.year,
                      a.dueDate!.month,
                      a.dueDate!.day,
                    );
                    final dateB = DateTime(
                      b.dueDate!.year,
                      b.dueDate!.month,
                      b.dueDate!.day,
                    );
                    final dateComp = dateA.compareTo(dateB);
                    if (dateComp != 0) return dateComp;

                    // 3. Same day? Compare Priority (High > Med > Low)
                    final prioComp = priorityScore(
                      b.priority,
                    ).compareTo(priorityScore(a.priority));
                    if (prioComp != 0) return prioComp;

                    // 4. Same priority? Compare specific Time
                    return a.dueDate!.compareTo(b.dueDate!);
                  }

                  // No dates? Just compare priority
                  return priorityScore(
                    b.priority,
                  ).compareTo(priorityScore(a.priority));
                }

                final pending = list.where((t) => !t.completed).toList()
                  ..sort(compareTasks);
                final pinned = pending.where((t) => t.pinned).take(3).toList();

                final completed = list.where((t) => t.completed).toList()
                  ..sort(compareTasks);

                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    if (pending.isNotEmpty) ...[
                      Card(
                        elevation: 0,
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TOP 3 TODAY',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(letterSpacing: 1.2),
                              ),
                              const SizedBox(height: 10),
                              if (pinned.isEmpty)
                                Text(
                                  'Pin up to 3 tasks to stay focused on what matters most.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                )
                              else
                                ...pinned.map(
                                  (task) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.push_pin, size: 14),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            task.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodyMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    ...pending.map(
                      (t) => _TaskTile(
                        task: t,
                        onEdit: (task) => _showTaskEditor(context, ref, task),
                      ),
                    ),
                    if (completed.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.only(top: 24, bottom: 8, left: 8),
                        child: Text('COMPLETED'),
                      ),
                      ...completed.map(
                        (t) => _TaskTile(
                          task: t,
                          onEdit: (task) => _showTaskEditor(context, ref, task),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                );
              },
              loading: () => const ModuleCardListSkeleton(
                itemCount: 6,
                horizontalPadding: 16,
                topPadding: 8,
                bottomPadding: 24,
              ),
              error: (_, __) => ModuleErrorState(
                title: 'Could not load tasks',
                subtitle: 'Please try refreshing the task list.',
                onRetry: () {
                  ref.invalidate(taskListProvider);
                  ref.invalidate(allTaskListProvider);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showTaskEditor(
    BuildContext context,
    WidgetRef ref, [
    Task? task,
  ]) async {
    final selectedProject = ref.read(selectedProjectProvider);
    final result = await showModalBottomSheet<Task>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) =>
          TaskDetailDialog(task: task, initialProjectId: selectedProject),
    );

    if (result != null) {
      if (task == null) {
        try {
          await ref.read(taskListProvider.notifier).addTask(result);
        } on ProFeatureLimitException catch (error) {
          if (!context.mounted) return;
          showWarningSnackBar(context, error.message);
          context.push('/upgrade');
        }
      } else {
        await ref.read(taskListProvider.notifier).updateTask(result);
      }
    }
  }

  void _showAddProjectDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('NEW PROJECT'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'PROJECT NAME'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                ref
                    .read(projectListProvider.notifier)
                    .addProject(controller.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('CREATE'),
          ),
        ],
      ),
    );
  }

  void _showDeleteProjectConfirm(
    BuildContext context,
    WidgetRef ref,
    Project project,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('DELETE PROJECT?'),
        content: Text(
          'ARE YOU SURE YOU WANT TO DELETE "${project.name}"? THIS WILL ALSO DELETE ALL TASKS WITHIN IT.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () {
              ref.read(projectListProvider.notifier).deleteProject(project.id!);
              Navigator.pop(ctx);
            },
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  final Task task;
  final void Function(Task) onEdit;
  const _TaskTile({required this.task, required this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focusStats = task.id == null
        ? null
        : ref.watch(taskFocusStatsProvider(task.id!));
    final hasDueDate = task.dueDate != null;
    final isDueDateOverdue =
        hasDueDate && task.dueDate!.isBefore(DateTime.now()) && !task.completed;
    final dueDateColor = isDueDateOverdue
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.tertiary;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: task.completed
          ? Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
          : Theme.of(context).colorScheme.surfaceContainerLow,
      child: InkWell(
        onTap: () => onEdit(task),
        child: Padding(
          padding: const EdgeInsets.only(
            left: 12,
            right: 12,
            top: 12,
            bottom: 12,
          ),
          child: Row(
            children: [
              // Checkbox - centered
              Center(
                child: Checkbox(
                  value: task.completed,
                  onChanged: (v) =>
                      ref.read(taskListProvider.notifier).toggleTask(task),
                ),
              ),
              const SizedBox(width: 8),
              // Title and subtitle - expanded
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      task.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                        color: task.completed
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    if (focusStats != null) ...[
                      const SizedBox(height: 4),
                      focusStats.when(
                        data: (stats) => Text(
                          'Today: ${stats.todayMinutes} min • This week: ${stats.weekCycles} cycles',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        loading: () => const ModuleInlineLoadingState(
                          label: 'Loading focus stats',
                        ),
                        error: (_, __) => const ModuleInlineErrorState(
                          label: 'Focus stats unavailable',
                        ),
                      ),
                    ],
                    if (task.dueDate != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 13,
                            color: dueDateColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${task.dueDate!.year}.${task.dueDate!.month.toString().padLeft(2, '0')}.${task.dueDate!.day.toString().padLeft(2, '0')} @ ${task.dueDate!.hour.toString().padLeft(2, '0')}:${task.dueDate!.minute.toString().padLeft(2, '0')}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: dueDateColor,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                          ),
                        ],
                      ),
                      if (task.reminderAt != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.notifications_active_outlined,
                              size: 13,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Reminder enabled',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Priority chip and icons - centered
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _PriorityChip(priority: task.priority),
                  const SizedBox(width: 4),
                  if (!task.completed)
                    SizedBox.square(
                      dimension: 40,
                      child: IconButton(
                        tooltip: 'START FOCUS',
                        icon: Icon(
                          Icons.play_circle_outline,
                          size: 22,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        onPressed: () async {
                          final zenNotifier =
                              ref.read(zenTimerProvider.notifier);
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
                    ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 40,
                        child: IconButton(
                          tooltip: task.pinned ? 'UNPIN' : 'PIN TO TOP 3',
                          icon: Icon(
                            task.pinned
                                ? Icons.push_pin
                                : Icons.push_pin_outlined,
                            size: 18,
                            color: task.pinned
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                          ),
                          onPressed: task.completed
                              ? null
                              : () async {
                                  final ok = await ref
                                      .read(taskListProvider.notifier)
                                      .setTaskPinned(task, !task.pinned);
                                  if (!ok && context.mounted) {
                                    showSnackBar(
                                      context,
                                      'You can pin up to 3 active tasks only.',
                                    );
                                  }
                                },
                        ),
                      ),
                      SizedBox.square(
                        dimension: 40,
                        child: IconButton(
                          tooltip: 'DELETE TASK',
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () => ref
                              .read(taskListProvider.notifier)
                              .deleteTask(task.id!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  final TaskPriority priority;
  const _PriorityChip({required this.priority});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (label, color, textColor) = switch (priority) {
      TaskPriority.low => (
        'LOW',
        colorScheme.secondaryContainer,
        colorScheme.onSecondaryContainer,
      ),
      TaskPriority.medium => (
        'MED',
        colorScheme.tertiaryContainer,
        colorScheme.onTertiaryContainer,
      ),
      TaskPriority.high => (
        'HIGH',
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: color,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: textColor,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _ProjectChip extends StatefulWidget {
  final Project project;
  final bool isSelected;
  final ValueChanged<bool> onSelected;
  final VoidCallback onDeleted;

  const _ProjectChip({
    required this.project,
    required this.isSelected,
    required this.onSelected,
    required this.onDeleted,
  });

  @override
  State<_ProjectChip> createState() => _ProjectChipState();
}

class _ProjectChipState extends State<_ProjectChip> {
  bool _isHovered = false;
  bool _isLongPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onLongPress: () {
          setState(() => _isLongPressed = true);
          // Haptic feedback is usually expected with long press
          Feedback.forLongPress(context);
        },
        child: FilterChip(
          label: Text('${widget.project.name} (${widget.project.taskCount})'),
          selected: widget.isSelected,
          onSelected: (selected) {
            if (_isLongPressed) {
              setState(() => _isLongPressed = false);
            }
            widget.onSelected(selected);
          },
          onDeleted: (_isHovered || _isLongPressed)
              ? () {
                  setState(() => _isLongPressed = false);
                  widget.onDeleted();
                }
              : null,
          deleteIconColor: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}
