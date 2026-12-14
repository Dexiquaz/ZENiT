import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../utils/database_helper.dart';
import '../../features/habit_tracker/models/habit.dart';
import '../../features/todo/models/task_model.dart';
import '../../features/calendar_journal/models/journal_entry.dart';
import '../../features/zen_mode/models/focus_session.dart';

class DataImportResult {
  final bool success;
  final String message;
  final Map<String, dynamic>? settings;

  const DataImportResult({
    required this.success,
    required this.message,
    this.settings,
  });
}

/// Service for exporting and importing all user data.
class DataExportService {
  static final DataExportService _instance = DataExportService._internal();
  factory DataExportService() => _instance;
  DataExportService._internal() : _restoreDatabase = _openDatabase;

  @visibleForTesting
  DataExportService.forRestoreTest(this._restoreDatabase);

  static Future<Database> _openDatabase() => DatabaseHelper().database;
  final Future<Database> Function() _restoreDatabase;

  final _db = DatabaseHelper();

  /// Serializes user data and settings as a UTF-8 JSON backup.
  Future<Uint8List> createJsonBackup({Map<String, dynamic>? settings}) async {
    // Gather all data
    final habits = await _db.getHabits();
    final tasks = await _db.getTasks();
    final projects = await _db.getProjects();
    final journalEntries = await _db.getAllJournalEntries();
    final focusSessions = await _db.getFocusSessions();

    // Create export object
    final exportData = {
      'version': '1.2',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings ?? <String, dynamic>{},
      'data': {
        'habits': habits.map((h) => h.toMap()).toList(),
        'tasks': tasks.map((t) => t.toMap()).toList(),
        'projects': projects.map((p) => {'id': p.id, 'name': p.name}).toList(),
        'journalEntries': journalEntries.map((j) => j.toMap()).toList(),
        'focusSessions': focusSessions
            .map((session) => session.toMap())
            .toList(),
      },
    };

    return Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(exportData)),
    );
  }

  /// Export all data to CSV format (multiple files in a directory).
  /// Returns the directory path on success, null on error.
  Future<String?> exportToCsv() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final exportDir = Directory(
        '${directory.path}/zenit_csv_export_$timestamp',
      );

      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }

      // Export habits
      final habits = await _db.getHabits();
      await _writeCsvFile(
        '${exportDir.path}/habits.csv',
        [
          'id',
          'title',
          'description',
          'recurrence',
          'category',
          'reminder_enabled',
          'reminder_hour',
          'reminder_minute',
          'reminder_weekday',
          'reminder_day_of_month',
          'created_at',
          'completion_dates',
        ],
        habits
            .map(
              (h) => [
                h.id?.toString() ?? '',
                _escapeCsv(h.title),
                _escapeCsv(h.description),
                h.recurrence.index.toString(),
                _escapeCsv(h.category),
                h.reminderEnabled ? '1' : '0',
                h.reminderHour?.toString() ?? '',
                h.reminderMinute?.toString() ?? '',
                h.reminderWeekday?.toString() ?? '',
                h.reminderDayOfMonth?.toString() ?? '',
                h.createdAt.toIso8601String(),
                _escapeCsv(h.completionDates.join(',')),
              ],
            )
            .toList(),
      );

      // Export tasks
      final tasks = await _db.getTasks();
      await _writeCsvFile(
        '${exportDir.path}/tasks.csv',
        [
          'id',
          'title',
          'project_id',
          'parent_id',
          'priority',
          'due_date',
          'reminder_at',
          'is_pinned',
          'completed',
          'created_at',
        ],
        tasks
            .map(
              (t) => [
                t.id?.toString() ?? '',
                _escapeCsv(t.title),
                t.projectId?.toString() ?? '',
                t.parentId?.toString() ?? '',
                t.priority.toString(),
                t.dueDate?.toIso8601String() ?? '',
                t.reminderAt?.toIso8601String() ?? '',
                t.pinned ? '1' : '0',
                t.completed ? '1' : '0',
                t.createdAt.toIso8601String(),
              ],
            )
            .toList(),
      );

      final focusSessions = await _db.getFocusSessions();
      await _writeCsvFile(
        '${exportDir.path}/focus_sessions.csv',
        [
          'id',
          'task_id',
          'task_title_snapshot',
          'status',
          'phase',
          'focus_duration_seconds',
          'break_duration_seconds',
          'remaining_seconds',
          'completed_focus_sessions',
          'started_at',
          'updated_at',
          'completed_at',
        ],
        focusSessions
            .map(
              (session) => [
                session.id?.toString() ?? '',
                session.taskId?.toString() ?? '',
                _escapeCsv(session.taskTitleSnapshot ?? ''),
                session.status.name,
                session.phase.name,
                session.focusDuration.inSeconds.toString(),
                session.breakDuration.inSeconds.toString(),
                session.remaining.inSeconds.toString(),
                session.completedFocusSessions.toString(),
                session.startedAt.toIso8601String(),
                session.updatedAt.toIso8601String(),
                session.completedAt?.toIso8601String() ?? '',
              ],
            )
            .toList(),
      );

      // Export projects
      final projects = await _db.getProjects();
      await _writeCsvFile(
        '${exportDir.path}/projects.csv',
        ['id', 'name'],
        projects.map((p) => [p.id.toString(), _escapeCsv(p.name)]).toList(),
      );

      // Export journal entries
      final now = DateTime.now();
      final journalEntries = <JournalEntry>[];
      for (int i = 0; i < 12; i++) {
        final date = DateTime(now.year, now.month - i, 1);
        final entries = await _db.getJournalEntriesForMonth(
          date.year,
          date.month,
        );
        journalEntries.addAll(entries);
      }
      await _writeCsvFile(
        '${exportDir.path}/journal_entries.csv',
        ['id', 'timestamp', 'title', 'content', 'mood'],
        journalEntries
            .map(
              (j) => [
                j.id?.toString() ?? '',
                j.timestamp.toIso8601String(),
                _escapeCsv(j.title),
                _escapeCsv(j.content),
                _escapeCsv(j.mood ?? ''),
              ],
            )
            .toList(),
      );

      return exportDir.path;
    } catch (e) {
      debugPrint('CSV export error: $e');
      return null;
    }
  }

  /// Import data from a JSON file.
  /// Returns true on success, false on error.
  Future<bool> importFromJson(String filePath) async {
    final result = await importFromJsonDetailed(filePath);
    return result.success;
  }

  Future<DataImportResult> importFromJsonDetailed(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const DataImportResult(
          success: false,
          message: 'Selected backup file was not found.',
        );
      }

      // Parse every record before opening the write transaction. In particular,
      // never treat a missing or malformed collection as an empty backup.
      final backup = _parseBackup(jsonDecode(await file.readAsString()));
      final db = await _restoreDatabase();
      await db.transaction((txn) async {
        await DatabaseHelper.resetUserData(txn);

        final projectIdMap = <int, int>{};
        final projectsByName = <String, int>{
          for (final row in await txn.query('projects'))
            (row['name'] as String).toLowerCase(): row['id'] as int,
        };
        for (final project in backup.projects) {
          final name = project.name.toLowerCase();
          final id =
              projectsByName[name] ??
              await txn.insert('projects', {'name': project.name});
          projectsByName[name] = id;
          projectIdMap[project.id] = id;
        }

        for (final habit in backup.habits) {
          await txn.insert('habits', habit.toMap());
        }

        final taskIds = {for (final task in backup.tasks) task.id};
        for (final task in backup.tasks) {
          // Retain exported task IDs so child tasks, focus history, and
          // already-scheduled reminders still refer to the same tasks.
          await txn.insert('tasks', {
            ...task.toMap(),
            'project_id': projectIdMap[task.projectId],
            'parent_id': taskIds.contains(task.parentId) ? task.parentId : null,
          });
        }

        for (final entry in backup.journalEntries) {
          await txn.insert('journal_entries', entry.toMap());
        }

        for (final session in backup.focusSessions) {
          // Historical sessions can refer to a deleted task. Preserve their
          // snapshot and history, but don't persist a dangling link.
          await txn.insert('focus_sessions', {
            ...session.toMap(),
            'task_id': taskIds.contains(session.taskId) ? session.taskId : null,
          });
        }
      });

      return DataImportResult(
        success: true,
        message: 'Backup restored successfully.',
        settings: backup.settings,
      );
    } on FormatException {
      return const DataImportResult(
        success: false,
        message:
            'Backup is invalid or unsupported. Existing data was not changed.',
      );
    } catch (_) {
      // SQLite rolls back all writes, including clearing the old data.
      // Avoid logging backup contents or database errors containing row values.
      return const DataImportResult(
        success: false,
        message: 'Backup could not be restored. Existing data was not changed.',
      );
    }
  }

  ({
    List<({int id, String name})> projects,
    List<Habit> habits,
    List<Task> tasks,
    List<JournalEntry> journalEntries,
    List<FocusSession> focusSessions,
    Map<String, dynamic>? settings,
  })
  _parseBackup(dynamic decoded) {
    if (decoded is! Map<String, dynamic> ||
        !const {'1.0', '1.1', '1.2'}.contains(decoded['version']?.toString()) ||
        decoded['data'] is! Map<String, dynamic> ||
        (decoded['settings'] != null &&
            decoded['settings'] is! Map<String, dynamic>)) {
      throw const FormatException('Invalid backup header');
    }
    final data = decoded['data'] as Map<String, dynamic>;

    List<T> collection<T>(
      String key,
      T Function(Map<String, dynamic>) parseRow, {
      bool optional = false,
    }) {
      if (optional && !data.containsKey(key)) return [];
      final rows = data[key];
      if (rows is! List) throw FormatException('Invalid $key collection');
      final seen = <int>{};
      return rows
          .map((row) {
            if (row is! Map<String, dynamic>) {
              throw FormatException('Invalid $key record');
            }
            final id = row['id'];
            if (id != null && (id is! int || id <= 0 || !seen.add(id))) {
              throw FormatException('Invalid or duplicate $key ID');
            }
            return parseRow(row);
          })
          .toList(growable: false);
    }

    void flag(Map<String, dynamic> row, String key) {
      final value = row[key];
      if (value != null && (value is! int || (value != 0 && value != 1))) {
        throw FormatException('Invalid $key flag');
      }
    }

    final projects = collection('projects', (row) {
      final id = row['id'];
      final name = row['name'];
      if (id is! int || name is! String || name.trim().isEmpty) {
        throw const FormatException('Invalid project');
      }
      return (id: id, name: name);
    });
    final habits = collection('habits', (row) {
      flag(row, 'reminder_enabled');
      return Habit.fromMap(row);
    });
    final tasks = collection('tasks', (row) {
      if (row['id'] is! int) throw const FormatException('Missing task ID');
      flag(row, 'is_pinned');
      flag(row, 'completed');
      return Task.fromMap(row);
    });
    final journalEntries = collection('journalEntries', (row) {
      if (row['timestamp'] == null && row['date'] == null) {
        throw const FormatException('Missing journal timestamp');
      }
      return JournalEntry.fromMap(row);
    });
    final restoredAt = DateTime.now();
    final focusSessions = collection('focusSessions', (row) {
      final session = FocusSession.fromMap(row);
      if (!session.isActive) return session;
      return session.copyWith(
        status: session.completedFocusSessions > 0
            ? FocusSessionStatus.completed
            : FocusSessionStatus.cancelled,
        updatedAt: restoredAt,
        completedAt: restoredAt,
      );
    }, optional: decoded['version']?.toString() != '1.2');

    return (
      projects: projects,
      habits: habits,
      tasks: tasks,
      journalEntries: journalEntries,
      focusSessions: focusSessions,
      settings: decoded['settings'] as Map<String, dynamic>?,
    );
  }

  // Helper methods

  String _escapeCsv(String value) {
    if (value.isEmpty) return '';
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  Future<void> _writeCsvFile(
    String path,
    List<String> headers,
    List<List<String>> rows,
  ) async {
    final file = File(path);
    final buffer = StringBuffer();

    // Write headers
    buffer.writeln(headers.join(','));

    // Write rows
    for (final row in rows) {
      buffer.writeln(row.join(','));
    }

    await file.writeAsString(buffer.toString());
  }
}
