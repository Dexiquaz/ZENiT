import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'secure_storage_helper.dart';
import '../../shared/utils/date_utils.dart';
import '../../features/habit_tracker/models/habit.dart';
import '../../features/todo/models/task_model.dart';
import '../../features/calendar_journal/models/journal_entry.dart';
import '../../features/zen_mode/models/focus_session.dart';

class DatabaseHelper {
  static const schemaVersion = 10;

  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;
  static Future<Database>? _databaseFuture;

  @visibleForTesting
  static void setDatabaseForTest(Database? db) {
    _database = db;
    _databaseFuture = null;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;

    // If initialization is already in progress, wait for it
    if (_databaseFuture != null) {
      return await _databaseFuture!;
    }

    // Start initialization and store the future to prevent duplicate parallel calls
    _databaseFuture = _initDatabase();
    try {
      return _database = await _databaseFuture!;
    } finally {
      _databaseFuture = null;
    }
  }

  Future<Database> _initDatabase() async {
    final path = join(await getDatabasesPath(), 'personal_organizer_secure.db');

    String? encryptionKey = await SecureStorageHelper.getString(
      'db_encryption_key',
    );
    if (encryptionKey == null) {
      if (await databaseExists(path)) {
        throw StateError(
          'The encryption key for the existing database is unavailable.',
        );
      }
      final random = Random.secure();
      final values = List<int>.generate(32, (i) => random.nextInt(256));
      encryptionKey = base64UrlEncode(values);
      await SecureStorageHelper.setString('db_encryption_key', encryptionKey);
    }

    return openDatabase(
      path,
      password: encryptionKey,
      version: schemaVersion,
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
  }

  @visibleForTesting
  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE habits(
        id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, description TEXT,
        recurrence INTEGER, category TEXT, reminder_enabled INTEGER DEFAULT 0,
        reminder_hour INTEGER, reminder_minute INTEGER, reminder_weekday INTEGER,
        reminder_day_of_month INTEGER, created_at TEXT, completion_dates TEXT
      )''');
    await db.execute('''
      CREATE TABLE projects(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT
      )''');
    await db.execute('''
      CREATE TABLE tasks(
        id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, project_id INTEGER,
        parent_id INTEGER, priority INTEGER, due_date TEXT, reminder_at TEXT,
        is_pinned INTEGER DEFAULT 0, completed INTEGER,
        created_at TEXT, completed_at TEXT,
        FOREIGN KEY(project_id) REFERENCES projects(id)
      )''');
    await db.execute('''
      CREATE TABLE focus_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title_snapshot TEXT,
        status INTEGER NOT NULL,
        phase INTEGER NOT NULL,
        focus_duration_seconds INTEGER NOT NULL,
        break_duration_seconds INTEGER NOT NULL,
        remaining_seconds INTEGER NOT NULL,
        completed_focus_sessions INTEGER NOT NULL DEFAULT 0,
        started_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT,
        FOREIGN KEY(task_id) REFERENCES tasks(id)
      )''');
    await _createJournalTable(db);
    await _createSchemaV10Objects(db);
    // Seed default project
    await db.insert('projects', {'name': 'PERSONAL'});
    await db.insert('projects', {'name': 'WORK'});
  }

  static Future<void> _createJournalTable(Database db) => db.execute('''
    CREATE TABLE journal_entries(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      timestamp TEXT NOT NULL,
      title TEXT,
      content TEXT,
      mood TEXT,
      reflection_date TEXT,
      reflection_snapshot TEXT,
      updated_at TEXT
    )''');

  static Future<void> _createSchemaV10Objects(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS habit_schedule_history(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        habit_id INTEGER NOT NULL,
        recurrence INTEGER NOT NULL,
        reminder_weekday INTEGER,
        reminder_day_of_month INTEGER,
        effective_from TEXT NOT NULL,
        FOREIGN KEY(habit_id) REFERENCES habits(id) ON DELETE CASCADE
      )''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_habit_schedule_history_habit_id
      ON habit_schedule_history(habit_id, effective_from)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_drafts(
        draft_key TEXT PRIMARY KEY,
        entry_id INTEGER,
        target_date TEXT,
        title TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        mood TEXT,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(entry_id) REFERENCES journal_entries(id) ON DELETE CASCADE
      )''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_journal_entries_reflection_date
      ON journal_entries(reflection_date)
      WHERE reflection_date IS NOT NULL
    ''');
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.isEmpty || columns.any((c) => c['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  @visibleForTesting
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 3) {
      final taskColumns = await db.rawQuery('PRAGMA table_info(tasks)');
      final hasPinnedColumn = taskColumns.any((c) => c['name'] == 'is_pinned');
      if (!hasPinnedColumn) {
        await db.execute(
          'ALTER TABLE tasks ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0',
        );
      }
    }

    if (oldVersion < 4) {
      final taskColumns = await db.rawQuery('PRAGMA table_info(tasks)');
      final hasReminderColumn = taskColumns.any(
        (c) => c['name'] == 'reminder_at',
      );
      if (!hasReminderColumn) {
        await db.execute('ALTER TABLE tasks ADD COLUMN reminder_at TEXT');
      }
    }

    if (oldVersion < 5) {
      final habitColumns = await db.rawQuery('PRAGMA table_info(habits)');
      final hasReminderEnabled = habitColumns.any(
        (c) => c['name'] == 'reminder_enabled',
      );
      final hasReminderHour = habitColumns.any(
        (c) => c['name'] == 'reminder_hour',
      );
      final hasReminderMinute = habitColumns.any(
        (c) => c['name'] == 'reminder_minute',
      );
      final hasReminderWeekday = habitColumns.any(
        (c) => c['name'] == 'reminder_weekday',
      );
      final hasReminderDayOfMonth = habitColumns.any(
        (c) => c['name'] == 'reminder_day_of_month',
      );

      if (!hasReminderEnabled) {
        await db.execute(
          'ALTER TABLE habits ADD COLUMN reminder_enabled INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!hasReminderHour) {
        await db.execute('ALTER TABLE habits ADD COLUMN reminder_hour INTEGER');
      }
      if (!hasReminderMinute) {
        await db.execute(
          'ALTER TABLE habits ADD COLUMN reminder_minute INTEGER',
        );
      }
      if (!hasReminderWeekday) {
        await db.execute(
          'ALTER TABLE habits ADD COLUMN reminder_weekday INTEGER',
        );
      }
      if (!hasReminderDayOfMonth) {
        await db.execute(
          'ALTER TABLE habits ADD COLUMN reminder_day_of_month INTEGER',
        );
      }
    }

    if (oldVersion < 6) {
      final columns = await db.rawQuery('PRAGMA table_info(journal_entries)');
      if (columns.isEmpty) {
        await _createJournalTable(db);
      } else if (columns.any((column) => column['name'] == 'date')) {
        // Sqflite runs the entire upgrade callback in a transaction.
        await db.execute(
          'ALTER TABLE journal_entries RENAME TO legacy_journal_entries',
        );
        await _createJournalTable(db);
        await db.execute('''
          INSERT INTO journal_entries (id, timestamp, content)
          SELECT id, COALESCE(date, CURRENT_TIMESTAMP), content
          FROM legacy_journal_entries
        ''');
        await db.execute('DROP TABLE legacy_journal_entries');
      }
    }

    if (oldVersion < 7) {
      await db.execute('''CREATE TABLE IF NOT EXISTS focus_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title_snapshot TEXT,
        status INTEGER NOT NULL,
        phase INTEGER NOT NULL,
        focus_duration_seconds INTEGER NOT NULL,
        break_duration_seconds INTEGER NOT NULL,
        remaining_seconds INTEGER NOT NULL,
        completed_focus_sessions INTEGER NOT NULL DEFAULT 0,
        started_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT,
        FOREIGN KEY(task_id) REFERENCES tasks(id)
      )''');
    }

    if (oldVersion < 9) {
      await db.execute('DROP TABLE IF EXISTS transactions_log');
      await db.execute('DROP TABLE IF EXISTS bills');
    }

    if (oldVersion < 10) {
      // Never backfill historical completion times, schedule histories, or
      // daily reflection identities from title/date heuristics.
      await _addColumnIfMissing(db, 'tasks', 'completed_at', 'TEXT');
      await _addColumnIfMissing(
        db,
        'journal_entries',
        'reflection_date',
        'TEXT',
      );
      await _addColumnIfMissing(
        db,
        'journal_entries',
        'reflection_snapshot',
        'TEXT',
      );
      await _addColumnIfMissing(db, 'journal_entries', 'updated_at', 'TEXT');
      await _createSchemaV10Objects(db);
    }
  }

  // ── Habits ──
  Future<int> insertHabit(Habit habit) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('habits', habit.toMap());
      await txn.insert(
        'habit_schedule_history',
        HabitScheduleChange(
          habitId: id,
          recurrence: habit.recurrence,
          reminderWeekday: habit.reminderWeekday,
          reminderDayOfMonth: habit.reminderDayOfMonth,
          effectiveFrom: habit.createdAt,
        ).toMap(),
      );
      return id;
    });
  }

  Future<List<Habit>> getHabits() async =>
      (await (await database).query('habits')).map(Habit.fromMap).toList();

  Future<int> updateHabit(Habit habit, {DateTime? effectiveFrom}) async {
    final db = await database;
    return db.transaction((txn) async {
      Map<String, Object?>? previous;
      if (habit.id != null) {
        final rows = await txn.query(
          'habits',
          columns: ['recurrence', 'reminder_weekday', 'reminder_day_of_month'],
          where: 'id = ?',
          whereArgs: [habit.id],
          limit: 1,
        );
        if (rows.isNotEmpty) previous = rows.first;
      }

      final updatedCount = await txn.update(
        'habits',
        habit.toMap(),
        where: 'id = ?',
        whereArgs: [habit.id],
      );

      final scheduleChanged =
          previous != null &&
          (previous['recurrence'] != habit.recurrence.index ||
              previous['reminder_weekday'] != habit.reminderWeekday ||
              previous['reminder_day_of_month'] != habit.reminderDayOfMonth);
      if (scheduleChanged && habit.id != null) {
        await txn.insert(
          'habit_schedule_history',
          HabitScheduleChange(
            habitId: habit.id!,
            recurrence: habit.recurrence,
            reminderWeekday: habit.reminderWeekday,
            reminderDayOfMonth: habit.reminderDayOfMonth,
            effectiveFrom: effectiveFrom ?? DateTime.now(),
          ).toMap(),
        );
      }
      return updatedCount;
    });
  }

  Future<int> deleteHabit(int id) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete(
        'habit_schedule_history',
        where: 'habit_id = ?',
        whereArgs: [id],
      );
      return txn.delete('habits', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<HabitScheduleChange>> getHabitScheduleHistory({
    int? habitId,
  }) async {
    final db = await database;
    final maps = habitId == null
        ? await db.query(
            'habit_schedule_history',
            orderBy: 'effective_from ASC, id ASC',
          )
        : await db.query(
            'habit_schedule_history',
            where: 'habit_id = ?',
            whereArgs: [habitId],
            orderBy: 'effective_from ASC, id ASC',
          );
    return maps.map(HabitScheduleChange.fromMap).toList();
  }

  // ── Projects ──
  Future<int> insertProject(String name) async =>
      (await database).insert('projects', {'name': name});
  Future<List<Project>> getProjects() async {
    final db = await database;
    final projects = await db.query('projects');
    final result = <Project>[];
    for (final p in projects) {
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM tasks WHERE project_id = ?',
              [p['id']],
            ),
          ) ??
          0;
      result.add(
        Project(
          id: p['id'] as int,
          name: p['name'] as String,
          taskCount: count,
        ),
      );
    }
    return result;
  }

  Future<int> deleteProject(int id) async {
    final db = await database;
    // Delete all tasks associated with this project first
    await db.delete('tasks', where: 'project_id = ?', whereArgs: [id]);
    return await db.delete('projects', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<int>> getTaskIdsForProject(int projectId) async {
    final db = await database;
    final maps = await db.query(
      'tasks',
      columns: ['id'],
      where: 'project_id = ?',
      whereArgs: [projectId],
    );
    return maps
        .map((row) => row['id'])
        .whereType<int>()
        .toList(growable: false);
  }

  Future<Task?> getTaskById(int id) async {
    final db = await database;
    final maps = await db.query(
      'tasks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return Task.fromMap(maps.first);
  }

  // ── Tasks ──
  Future<int> insertTask(Task task) async =>
      (await database).insert('tasks', task.toMap());
  Future<List<Task>> getTasks({int? projectId}) async {
    final db = await database;
    final maps = projectId != null
        ? await db.query(
            'tasks',
            where: 'project_id = ?',
            whereArgs: [projectId],
          )
        : await db.query('tasks');
    return maps.map(Task.fromMap).toList();
  }

  Future<int> updateTask(Task task) async => (await database).update(
    'tasks',
    task.toMap(),
    where: 'id = ?',
    whereArgs: [task.id],
  );
  Future<int> deleteTask(int id) async =>
      (await database).delete('tasks', where: 'id = ?', whereArgs: [id]);

  Future<void> unlinkFocusSessionsForTask(int taskId) async {
    await (await database).update(
      'focus_sessions',
      {'task_id': null},
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }

  Future<void> unlinkFocusSessionsForTasks(List<int> taskIds) async {
    if (taskIds.isEmpty) return;

    final placeholders = List.filled(taskIds.length, '?').join(', ');
    await (await database).update(
      'focus_sessions',
      {'task_id': null},
      where: 'task_id IN ($placeholders)',
      whereArgs: taskIds,
    );
  }

  Future<void> deleteAllData() async =>
      (await database).transaction(resetUserData);

  /// Clears app data and restores default projects inside the caller's transaction.
  static Future<void> resetUserData(DatabaseExecutor txn) async {
    await txn.delete('journal_drafts');
    await txn.delete('habit_schedule_history');
    await txn.delete('focus_sessions');
    await txn.delete('habits');
    await txn.delete('tasks');
    await txn.delete('projects');
    await txn.delete('journal_entries');
    await txn.insert('projects', {'name': 'PERSONAL'});
    await txn.insert('projects', {'name': 'WORK'});
  }

  // ── Journal ──
  Future<int> insertJournalEntry(JournalEntry j) async {
    final db = await database;
    return db.insert('journal_entries', j.toMap());
  }

  Future<JournalEntry?> getJournalEntryById(int id) async {
    final db = await database;
    final maps = await db.query(
      'journal_entries',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return JournalEntry.fromMap(maps.first);
  }

  Future<List<JournalEntry>> getJournalEntriesForDate(DateTime date) async {
    final db = await database;
    final dateStr = localDateKey(date);
    final maps = await db.query(
      'journal_entries',
      where: 'timestamp LIKE ?',
      whereArgs: ['$dateStr%'],
      orderBy: 'timestamp DESC',
    );
    return maps.map((m) => JournalEntry.fromMap(m)).toList();
  }

  Future<void> deleteJournalEntry(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('journal_drafts', where: 'entry_id = ?', whereArgs: [id]);
      await txn.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> updateJournalEntry(JournalEntry j) async {
    final db = await database;
    await db.update(
      'journal_entries',
      j.toMap(),
      where: 'id = ?',
      whereArgs: [j.id],
    );
  }

  /// Looks up an explicitly saved Daily Review reflection by local `YYYY-MM-DD`.
  /// Never infers reflection identity from title or timestamp alone.
  Future<JournalEntry?> getDailyReflection(String reflectionDate) async {
    final db = await database;
    final maps = await db.query(
      'journal_entries',
      where: 'reflection_date = ?',
      whereArgs: [reflectionDate],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return JournalEntry.fromMap(maps.first);
  }

  /// Atomically creates or updates the single Daily Review reflection for
  /// [reflectionDate] (`YYYY-MM-DD`), preserving original ID and timestamp.
  Future<JournalEntry> saveDailyReflection({
    required String reflectionDate,
    required String content,
    String title = 'Daily reflection',
    String? mood,
    Map<String, dynamic>? reflectionSnapshot,
    DateTime? savedAt,
  }) async {
    if (parseLocalDateKey(reflectionDate) == null) {
      throw ArgumentError.value(
        reflectionDate,
        'reflectionDate',
        'Expected strict YYYY-MM-DD local date key',
      );
    }
    final db = await database;
    final now = savedAt ?? DateTime.now();
    return db.transaction((txn) async {
      final existingRows = await txn.query(
        'journal_entries',
        where: 'reflection_date = ?',
        whereArgs: [reflectionDate],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        final created = JournalEntry(
          timestamp: now,
          title: title,
          content: content,
          mood: mood,
          reflectionDate: reflectionDate,
          reflectionSnapshot: reflectionSnapshot,
          updatedAt: now,
        );
        final id = await txn.insert('journal_entries', created.toMap());
        return created.copyWith(id: id);
      }
      final existing = JournalEntry.fromMap(existingRows.first);
      final updated = existing.copyWith(
        title: title,
        content: content,
        mood: mood,
        reflectionSnapshot: reflectionSnapshot ?? existing.reflectionSnapshot,
        updatedAt: now,
      );
      await txn.update(
        'journal_entries',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      return updated;
    });
  }

  // ── Journal Drafts ──
  Future<void> saveJournalDraft(JournalDraft draft) async {
    final db = await database;
    await db.insert(
      'journal_drafts',
      draft.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<JournalDraft?> getJournalDraft(String draftKey) async {
    final db = await database;
    final maps = await db.query(
      'journal_drafts',
      where: 'draft_key = ?',
      whereArgs: [draftKey],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return JournalDraft.fromMap(maps.first);
  }

  Future<List<JournalDraft>> getAllJournalDrafts() async {
    final db = await database;
    final maps = await db.query('journal_drafts', orderBy: 'updated_at DESC');
    return maps.map(JournalDraft.fromMap).toList();
  }

  Future<void> deleteJournalDraft(String draftKey) async {
    final db = await database;
    await db.delete(
      'journal_drafts',
      where: 'draft_key = ?',
      whereArgs: [draftKey],
    );
  }

  Future<void> upsertJournalEntry(JournalEntry j) async {
    final reflectionDate = j.reflectionDate;
    if (reflectionDate != null) {
      await saveDailyReflection(
        reflectionDate: reflectionDate,
        title: j.title,
        content: j.content,
        mood: j.mood,
        reflectionSnapshot: j.reflectionSnapshot,
        savedAt: j.updatedAt ?? j.timestamp,
      );
      return;
    }
    final db = await database;
    final dateStr = localDateKey(j.timestamp);
    final existing = await db.query(
      'journal_entries',
      where: 'timestamp LIKE ? AND title = ? AND reflection_date IS NULL',
      whereArgs: ['$dateStr%', j.title],
    );
    if (existing.isEmpty) {
      await db.insert('journal_entries', j.toMap());
    } else {
      await db.update(
        'journal_entries',
        j.toMap(),
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    }
  }

  Future<JournalEntry?> getJournalEntry(DateTime date) async {
    final db = await database;
    final dateStr = localDateKey(date);
    final maps = await db.query(
      'journal_entries',
      where: 'timestamp LIKE ?',
      whereArgs: ['$dateStr%'],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return JournalEntry.fromMap(maps.first);
  }

  Future<List<JournalEntry>> getJournalEntriesForMonth(
    int year,
    int month,
  ) async {
    final db = await database;
    final startStr = localDateKey(DateTime(year, month, 1));
    final nextMonthStr = localDateKey(DateTime(year, month + 1, 1));
    final maps = await db.query(
      'journal_entries',
      where: 'timestamp >= ? AND timestamp < ?',
      whereArgs: [startStr, nextMonthStr],
      orderBy: 'timestamp DESC',
    );
    return maps.map((m) => JournalEntry.fromMap(m)).toList();
  }

  Future<List<JournalEntry>> getAllJournalEntries() async {
    final db = await database;
    final maps = await db.query('journal_entries', orderBy: 'timestamp DESC');
    return maps.map((m) => JournalEntry.fromMap(m)).toList();
  }

  // ── Focus Sessions ──
  Future<int> insertFocusSession(FocusSession session) async =>
      (await database).insert('focus_sessions', session.toMap());

  Future<int> updateFocusSession(FocusSession session) async =>
      (await database).update(
        'focus_sessions',
        session.toMap(),
        where: 'id = ?',
        whereArgs: [session.id],
      );

  Future<FocusSession?> getActiveFocusSession() async {
    final db = await database;
    final maps = await db.query(
      'focus_sessions',
      where: 'status IN (?, ?)',
      whereArgs: [
        FocusSessionStatus.running.index,
        FocusSessionStatus.paused.index,
      ],
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return FocusSession.fromMap(maps.first);
  }

  Future<List<FocusSession>> getFocusSessions({int? taskId}) async {
    final db = await database;
    final maps = taskId == null
        ? await db.query('focus_sessions', orderBy: 'started_at DESC')
        : await db.query(
            'focus_sessions',
            where: 'task_id = ?',
            whereArgs: [taskId],
            orderBy: 'started_at DESC',
          );
    return maps.map(FocusSession.fromMap).toList();
  }

  Future<int> getCompletedFocusSecondsForTask(int taskId) async {
    final db = await database;
    final totalSeconds =
        Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COALESCE(SUM(focus_duration_seconds * completed_focus_sessions), 0)
            FROM focus_sessions
            WHERE task_id = ? AND status != ?
            ''',
            [taskId, FocusSessionStatus.cancelled.index],
          ),
        ) ??
        0;
    return totalSeconds;
  }

  Future<Map<String, int>> getTaskFocusStatsInRange(
    int taskId, {
    required DateTime startInclusive,
    required DateTime endExclusive,
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(focus_duration_seconds * completed_focus_sessions), 0) AS total_seconds,
        COALESCE(SUM(completed_focus_sessions), 0) AS total_cycles
      FROM focus_sessions
      WHERE task_id = ?
        AND status != ?
        AND started_at >= ?
        AND started_at < ?
      ''',
      [
        taskId,
        FocusSessionStatus.cancelled.index,
        startInclusive.toIso8601String(),
        endExclusive.toIso8601String(),
      ],
    );

    final row = rows.isNotEmpty ? rows.first : const <String, Object?>{};

    int parseInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    return {
      'totalSeconds': parseInt(row['total_seconds']),
      'totalCycles': parseInt(row['total_cycles']),
    };
  }

  Future<Map<String, int>> getTotalFocusStatsInRange({
    required DateTime startInclusive,
    required DateTime endExclusive,
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(focus_duration_seconds * completed_focus_sessions), 0) AS total_seconds,
        COALESCE(SUM(completed_focus_sessions), 0) AS total_cycles
      FROM focus_sessions
      WHERE status != ?
        AND started_at >= ?
        AND started_at < ?
      ''',
      [
        FocusSessionStatus.cancelled.index,
        startInclusive.toIso8601String(),
        endExclusive.toIso8601String(),
      ],
    );

    final row = rows.isNotEmpty ? rows.first : const <String, Object?>{};

    int parseInt(Object? value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    return {
      'totalSeconds': parseInt(row['total_seconds']),
      'totalCycles': parseInt(row['total_cycles']),
    };
  }
}
