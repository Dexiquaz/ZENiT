import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/task_model.dart';
import '../providers/todo_provider.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../../../shared/utils/time_picker_helper.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../shared/utils/ui_helpers.dart';

class TaskDetailDialog extends ConsumerStatefulWidget {
  final Task? task;
  final int? initialProjectId;

  const TaskDetailDialog({super.key, this.task, this.initialProjectId});

  @override
  ConsumerState<TaskDetailDialog> createState() => _TaskDetailDialogState();
}

class _TaskDetailDialogState extends ConsumerState<TaskDetailDialog> {
  late final TextEditingController _titleController;
  late TaskPriority _priority;
  DateTime? _dueDate;
  bool _remindAtDeadline = false;
  int? _selectedProjectId;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.task?.title);
    _priority = widget.task?.priority ?? TaskPriority.low;
    _dueDate = widget.task?.dueDate;
    _remindAtDeadline = widget.task?.reminderAt != null;
    _selectedProjectId = widget.task?.projectId ?? widget.initialProjectId;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(proAccessProvider);
    final reminderDecision = ref.read(proAccessProvider.notifier).reminderDecision();
    final canUseReminders = reminderDecision.allowed;

    final projects = ref.watch(projectListProvider);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.task == null ? 'NEW TASK' : 'EDIT TASK',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'TITLE',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                Text('CATEGORY', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                projects.when(
                  data: (projectList) {
                    return DropdownButtonFormField<int?>(
                      initialValue: _selectedProjectId,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                      hint: const Text('NO CATEGORY'),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('NO CATEGORY'),
                        ),
                        ...projectList.map(
                          (project) => DropdownMenuItem<int?>(
                            value: project.id,
                            child: Text(project.name),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _selectedProjectId = value;
                        });
                      },
                    );
                  },
                  loading: () => const ModuleInlineLoadingState(
                    label: 'Loading categories',
                  ),
                  error: (_, __) => ModuleInlineErrorState(
                    label: 'Could not load categories',
                    onRetry: () => ref.invalidate(projectListProvider),
                  ),
                ),
                const SizedBox(height: 16),
                Text('PRIORITY', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<TaskPriority>(
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      textStyle: WidgetStatePropertyAll(
                        Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      ),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: TaskPriority.low,
                        label: Text('LOW'),
                      ),
                      ButtonSegment(
                        value: TaskPriority.medium,
                        label: Text('MED'),
                      ),
                      ButtonSegment(
                        value: TaskPriority.high,
                        label: Text('HIGH'),
                      ),
                    ],
                    selected: {_priority},
                    onSelectionChanged: (v) =>
                        setState(() => _priority = v.first),
                  ),
                ),
                const SizedBox(height: 24),
                Text('DEADLINE', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: _dueDate ?? DateTime.now(),
                            firstDate: DateTime.now(),
                            lastDate: DateTime(2030),
                          );
                          if (date != null) {
                            setState(() {
                              _dueDate = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                _dueDate?.hour ?? 0,
                                _dueDate?.minute ?? 0,
                              );
                            });
                          }
                        },
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text(
                          _dueDate == null
                              ? 'SELECT DATE'
                              : '${_dueDate!.year}.${_dueDate!.month.toString().padLeft(2, '0')}.${_dueDate!.day.toString().padLeft(2, '0')}',
                          overflow: TextOverflow.visible,
                          softWrap: false,
                        ),
                      ),
                    ),
                    if (_dueDate != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final time = await showZenitTimePicker(
                              context: context,
                              initialTime: TimeOfDay.fromDateTime(
                                _dueDate ?? DateTime.now(),
                              ),
                            );
                            if (time != null) {
                              setState(() {
                                _dueDate = DateTime(
                                  _dueDate!.year,
                                  _dueDate!.month,
                                  _dueDate!.day,
                                  time.hour,
                                  time.minute,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time, size: 18),
                          label: Text(
                            '${_dueDate!.hour.toString().padLeft(2, '0')}:${_dueDate!.minute.toString().padLeft(2, '0')}',
                            overflow: TextOverflow.visible,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_dueDate != null)
                  SwitchListTile.adaptive(
                    value: _remindAtDeadline,
                    title: Row(
                      children: [
                        const Text('REMIND AT DEADLINE'),
                        if (!canUseReminders) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.workspace_premium, size: 16, color: Theme.of(context).colorScheme.primary),
                        ],
                      ],
                    ),
                    subtitle: const Text('Send a local notification on due time'),
                    contentPadding: EdgeInsets.zero,
                    onChanged: canUseReminders
                        ? (v) => setState(() => _remindAtDeadline = v)
                        : (_) {
                            showWarningSnackBar(context, reminderDecision.message ?? 'Upgrade to ZENiT Pro.');
                            context.push('/upgrade');
                          },
                  ),
                if (_dueDate != null)
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _dueDate = null;
                      _remindAtDeadline = false;
                    }),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('CLEAR DEADLINE'),
                  ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('CANCEL'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saveTask,
                        child: Text(widget.task == null ? 'CREATE' : 'SAVE'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _saveTask() {
    if (_titleController.text.isNotEmpty) {
      final result =
          widget.task?.copyWith(
            title: _titleController.text,
            priority: _priority,
            dueDate: _dueDate,
            reminderAt: _remindAtDeadline ? _dueDate : null,
            projectId: _selectedProjectId,
          ) ??
          Task(
            title: _titleController.text,
            priority: _priority,
            dueDate: _dueDate,
            reminderAt: _remindAtDeadline ? _dueDate : null,
            projectId: _selectedProjectId,
            createdAt: DateTime.now(),
          );
      Navigator.pop(context, result);
    }
  }
}
