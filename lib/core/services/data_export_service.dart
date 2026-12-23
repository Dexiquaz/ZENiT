import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../utils/database_helper.dart';
import '../../shared/utils/date_utils.dart';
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

class BackupPreview {
  final bool isValid;
  final String? errorMessage;
  final String? version;
  final DateTime? exportedAt;
  final int projectsCount;
  final int habitsCount;
  final int tasksCount;
  final int journalEntriesCount;
  final int journalDraftsCount;
  final int focusSessionsCount;

  const BackupPreview({
    required this.isValid,
    this.errorMessage,
    this.version,
    this.exportedAt,
    this.projectsCount = 0,
    this.habitsCount = 0,
    this.tasksCount = 0,
    this.journalEntriesCount = 0,
    this.journalDraftsCount = 0,
    this.focusSessionsCount = 0,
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

  static const supportedBackupVersions = {'1.0', '1.1', '1.2', '1.3'};

  /// Serializes user data and settings as a UTF-8 JSON backup.
  Future<Uint8List> createJsonBackup({Map<String, dynamic>? settings}) async {
    // Gather all data
    final habits = await _db.getHabits();
    final habitScheduleHistory = await _db.getHabitScheduleHistory();
    final tasks = await _db.getTasks();
    final projects = await _db.getProjects();
    final journalEntries = await _db.getAllJournalEntries();
    final journalDrafts = await _db.getAllJournalDrafts();
    final focusSessions = await _db.getFocusSessions();

    // Create export object
    final exportData = {
      'version': '1.3',
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings ?? <String, dynamic>{},
      'data': {
        'habits': habits.map((h) => h.toMap()).toList(),
        'habitScheduleHistory': habitScheduleHistory
            .map((change) => change.toMap())
            .toList(),
        'tasks': tasks.map((t) => t.toMap()).toList(),
        'projects': projects.map((p) => {'id': p.id, 'name': p.name}).toList(),
        'journalEntries': journalEntries.map((j) => j.toMap()).toList(),
        'journalDrafts': journalDrafts.map((d) => d.toMap()).toList(),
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
          'completed_at',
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
                t.completedAt?.toIso8601String() ?? '',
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
      final journalEntries = await _db.getAllJournalEntries();
      await _writeCsvFile(
        '${exportDir.path}/journal_entries.csv',
        [
          'id',
          'timestamp',
          'title',
          'content',
          'mood',
          'reflection_date',
          'updated_at',
        ],
        journalEntries
            .map(
              (j) => [
                j.id?.toString() ?? '',
                j.timestamp.toIso8601String(),
                _escapeCsv(j.title),
                _escapeCsv(j.content),
                _escapeCsv(j.mood ?? ''),
                j.reflectionDate ?? '',
                j.updatedAt?.toIso8601String() ?? '',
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

  /// Validates a JSON backup file without modifying the database and returns
  /// metadata and record counts for user confirmation before restore.
  Future<BackupPreview> inspectJsonBackup(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const BackupPreview(
          isValid: false,
          errorMessage: 'Selected backup file was not found.',
        );
      }
      final decoded = jsonDecode(await file.readAsString());
      final backup = _parseBackup(decoded);
      final header = decoded as Map<String, dynamic>;
      final exportedAtRaw = header['exportedAt']?.toString();
      return BackupPreview(
        isValid: true,
        version: header['version']?.toString(),
        exportedAt: exportedAtRaw == null
            ? null
            : DateTime.tryParse(exportedAtRaw),
        projectsCount: backup.projects.length,
        habitsCount: backup.habits.length,
        tasksCount: backup.tasks.length,
        journalEntriesCount: backup.journalEntries.length,
        journalDraftsCount: backup.journalDrafts.length,
        focusSessionsCount: backup.focusSessions.length,
      );
    } on FormatException {
      return const BackupPreview(
        isValid: false,
        errorMessage:
            'Backup is invalid or unsupported. Existing data was not changed.',
      );
    } catch (_) {
      return const BackupPreview(
        isValid: false,
        errorMessage: 'Could not read the selected backup file.',
      );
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

        final habitIds = <int>{};
        for (final habit in backup.habits) {
          final id = await txn.insert('habits', habit.toMap());
          habitIds.add(habit.id ?? id);
        }

        for (final change in backup.habitScheduleHistory) {
          if (!habitIds.contains(change.habitId)) continue;
          await txn.insert('habit_schedule_history', change.toMap());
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

        final journalIds = <int>{};
        for (final entry in backup.journalEntries) {
          final id = await txn.insert('journal_entries', entry.toMap());
          journalIds.add(entry.id ?? id);
        }

        for (final draft in backup.journalDrafts) {
          final linkedEntryId =
              draft.entryId != null && journalIds.contains(draft.entryId)
              ? draft.entryId
              : null;
          await txn.insert(
            'journal_drafts',
            draft.copyWith(entryId: linkedEntryId).toMap(),
          );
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
    List<HabitScheduleChange> habitScheduleHistory,
    List<Task> tasks,
    List<JournalEntry> journalEntries,
    List<JournalDraft> journalDrafts,
    List<FocusSession> focusSessions,
    Map<String, dynamic>? settings,
  })
  _parseBackup(dynamic decoded) {
    final version = decoded is Map<String, dynamic>
        ? decoded['version']?.toString()
        : null;
    if (decoded is! Map<String, dynamic> ||
        !supportedBackupVersions.contains(version) ||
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
      bool enforceNumericId = true,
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
            if (enforceNumericId) {
              final id = row['id'];
              if (id != null && (id is! int || id <= 0 || !seen.add(id))) {
                throw FormatException('Invalid or duplicate $key ID');
              }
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
    final habitScheduleHistory = collection('habitScheduleHistory', (row) {
      if (row['habit_id'] is! int || (row['habit_id'] as int) <= 0) {
        throw const FormatException('Invalid habit schedule habit_id');
      }
      return HabitScheduleChange.fromMap(row);
    }, optional: true);
    final tasks = collection('tasks', (row) {
      if (row['id'] is! int) throw const FormatException('Missing task ID');
      flag(row, 'is_pinned');
      flag(row, 'completed');
      return Task.fromMap(row);
    });
    final seenReflectionDates = <String>{};
    final journalEntries = collection('journalEntries', (row) {
      if (row['timestamp'] == null && row['date'] == null) {
        throw const FormatException('Missing journal timestamp');
      }
      final reflectionDate = row['reflection_date'];
      if (reflectionDate != null) {
        if (reflectionDate is! String ||
            parseLocalDateKey(reflectionDate) == null) {
          throw const FormatException('Invalid reflection_date');
        }
        if (!seenReflectionDates.add(reflectionDate)) {
          throw const FormatException('Duplicate reflection_date');
        }
      }
      return JournalEntry.fromMap(row);
    });
    final seenDraftKeys = <String>{};
    final journalDrafts = collection(
      'journalDrafts',
      (row) {
        final targetDate = row['target_date'];
        if (targetDate != null &&
            (targetDate is! String || parseLocalDateKey(targetDate) == null)) {
          throw const FormatException('Invalid journal draft target_date');
        }
        final entryId = row['entry_id'];
        if (entryId != null && (entryId is! int || entryId <= 0)) {
          throw const FormatException('Invalid journal draft entry_id');
        }
        final draft = JournalDraft.fromMap(row);
        if (!seenDraftKeys.add(draft.draftKey)) {
          throw const FormatException('Duplicate journal draft key');
        }
        return draft;
      },
      optional: true,
      enforceNumericId: false,
    );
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
    }, optional: version != '1.2' && version != '1.3');

    return (
      projects: projects,
      habits: habits,
      habitScheduleHistory: habitScheduleHistory,
      tasks: tasks,
      journalEntries: journalEntries,
      journalDrafts: journalDrafts,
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
