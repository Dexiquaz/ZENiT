import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../models/task_model.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/database_helper.dart';

final selectedProjectProvider = NotifierProvider<SelectedProjectNotifier, int?>(
  SelectedProjectNotifier.new,
);

class SelectedProjectNotifier extends Notifier<int?> {
  @override
  int? build() => null;
  void select(int? id) => state = id;
}

final projectListProvider =
    AsyncNotifierProvider<ProjectNotifier, List<Project>>(ProjectNotifier.new);

class ProjectNotifier extends AsyncNotifier<List<Project>> {
  final _db = DatabaseHelper();
  final _notifications = NotificationService.instance;
  @override
  Future<List<Project>> build() async => _db.getProjects();

  Future<void> addProject(String name) async {
    await _db.insertProject(name);
    ref.invalidateSelf();
    await future;
  }

  Future<void> deleteProject(int id) async {
    final taskIds = await _db.getTaskIdsForProject(id);
    for (final taskId in taskIds) {
      await _notifications.cancelTaskReminder(taskId);
    }

    await _db.unlinkFocusSessionsForTasks(taskIds);

    await _db.deleteProject(id);
    // If the deleted project was selected, reset selection to null (All)
    if (ref.read(selectedProjectProvider) == id) {
      ref.read(selectedProjectProvider.notifier).select(null);
    }
    ref.invalidateSelf();
    ref.read(taskListProvider.notifier).build(); // Refresh tasks
    await future;
  }
}

final taskListProvider = AsyncNotifierProvider<TaskNotifier, List<Task>>(
  TaskNotifier.new,
);

final allTaskListProvider = Provider<AsyncValue<List<Task>>>(
  (ref) => ref.watch(taskListProvider),
);

class TaskNotifier extends AsyncNotifier<List<Task>> {
  final _db = DatabaseHelper();
  final _notifications = NotificationService.instance;

  @override
  Future<List<Task>> build() async => _db.getTasks();

  Future<void> resyncTaskReminders() async {
    final tasks = await _db.getTasks();
    for (final task in tasks) {
      await _syncTaskReminder(task);
    }
  }

  Future<void> addTask(Task task) async {
    final existingTasks = await future;
    final activeTaskCount = existingTasks
        .where((item) => !item.completed)
        .length;
    await ref
        .read(proAccessProvider.notifier)
        .enforceTaskCreationLimit(activeTaskCount);

    final id = await _db.insertTask(task);
    await _syncTaskReminder(task.copyWith(id: id));
    ref.invalidateSelf();
    ref.invalidate(projectListProvider);
    await future;
  }

  Future<void> toggleTask(Task task) async {
    final nextCompleted = !task.completed;
    final updated = task.copyWith(
      completed: nextCompleted,
      pinned: nextCompleted ? false : task.pinned,
      completedAt: nextCompleted ? DateTime.now() : null,
    );
    await _db.updateTask(updated);
    if (nextCompleted) {
      if (task.id != null) {
        await _notifications.cancelTaskReminder(task.id!);
      }
    } else {
      await _syncTaskReminder(updated);
    }
    ref.invalidateSelf();
    await future;
  }

  Future<bool> setTaskPinned(Task task, bool pinned) async {
    if (pinned && !task.completed) {
      final tasks = await future;
      final pinnedCount = tasks
          .where((t) => t.pinned && !t.completed && t.id != task.id)
          .length;
      if (pinnedCount >= 3) {
        return false;
      }
    }

    await _db.updateTask(task.copyWith(pinned: pinned));
    ref.invalidateSelf();
    await future;
    return true;
  }

  Future<void> updateTask(Task task) async {
    var normalized = task;
    if (!task.completed && task.completedAt != null) {
      normalized = task.copyWith(completedAt: null);
    } else if (task.completed && task.completedAt == null && task.id != null) {
      // Only stamp completedAt on an active -> completed transition so legacy
      // completed tasks retain unknown (null) completion timestamps.
      final previous = await _db.getTaskById(task.id!);
      if (previous != null && !previous.completed) {
        normalized = task.copyWith(completedAt: DateTime.now());
      }
    }
    await _db.updateTask(normalized);
    await _syncTaskReminder(normalized);
    ref.invalidateSelf();
    await future;
  }

  Future<void> deleteTask(int id) async {
    await _notifications.cancelTaskReminder(id);
    await _db.unlinkFocusSessionsForTask(id);
    await _db.deleteTask(id);
    ref.invalidateSelf();
    ref.invalidate(projectListProvider);
    await future;
  }

  Future<void> _syncTaskReminder(Task task) async {
    if (task.id == null) return;

    await _notifications.cancelTaskReminder(task.id!);

    if (task.completed || task.reminderAt == null) {
      return;
    }

    await _notifications.scheduleTaskReminder(
      taskId: task.id!,
      taskTitle: task.title,
      reminderAt: task.reminderAt!,
    );
  }
}
