import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zenit/core/services/data_export_service.dart';
import 'package:zenit/core/utils/database_helper.dart';

const _date = '2025-06-10T09:30:00';

Map<String, dynamic> _task(int id, String title, {int? parentId}) => {
  'id': id,
  'title': title,
  'project_id': 10,
  'parent_id': parentId,
  'created_at': _date,
};

Map<String, dynamic> _session(int id, int taskId) => {
  'id': id,
  'task_id': taskId,
  'task_title_snapshot': 'A task',
  'started_at': _date,
  'updated_at': _date,
  'completed_focus_sessions': 1,
};

Map<String, dynamic> _backup({String version = '1.3'}) => {
  'version': version,
  'settings': {'dark': true},
  'data': <String, dynamic>{
    'habits': [
      {'id': 21, 'title': 'A habit', 'created_at': _date},
    ],
    if (version == '1.3')
      'habitScheduleHistory': [
        {
          'id': 1,
          'habit_id': 21,
          'recurrence': 0,
          'effective_from': _date,
        },
        {
          'id': 2,
          'habit_id': 999,
          'recurrence': 1,
          'effective_from': _date,
        },
      ],
    'projects': [
      {'id': 10, 'name': 'IMPORT PROJECT'},
    ],
    'tasks': [
      _task(31, 'Child', parentId: 32),
      {
        ..._task(32, 'A task'),
        if (version == '1.3') ...{
          'completed': 1,
          'completed_at': '2025-06-10T11:00:00',
        },
      },
    ],
    'journalEntries': [
      {
        'id': 41,
        if (version == '1.2' || version == '1.3')
          'timestamp': _date
        else
          'date': '2025-06-10',
        'content': 'A journal entry',
        if (version == '1.3') ...{
          'reflection_date': '2025-06-10',
          'reflection_snapshot': {'focusMinutes': 25},
          'updated_at': '2025-06-10T20:00:00',
        },
      },
    ],
    if (version == '1.3')
      'journalDrafts': [
        {
          'draft_key': 'edit:41',
          'entry_id': 41,
          'target_date': '2025-06-10',
          'title': 'Draft title',
          'content': 'Draft content',
          'mood': '🙂',
          'updated_at': '2025-06-10T21:00:00',
        },
        {
          'draft_key': 'new:2025-06-11',
          'entry_id': 999,
          'target_date': '2025-06-11',
          'title': 'Orphaned',
          'content': 'Still kept without dangling link',
          'updated_at': '2025-06-11T08:00:00',
        },
      ],
    if (version == '1.2' || version == '1.3')
      'focusSessions': [_session(51, 32), _session(52, 99)],
  },
};

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late Database db;
  late DataExportService importer;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zenit_restore_');
    addTearDown(() => directory.delete(recursive: true));
    db = await databaseFactoryFfi.openDatabase(
      path.join(directory.path, 'restore.db'),
      options: OpenDatabaseOptions(
        version: DatabaseHelper.schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: DatabaseHelper.createSchema,
      ),
    );
    addTearDown(db.close);
    await db.insert('habits', {'title': 'Existing habit'});
    await db.insert('tasks', {'title': 'Existing task'});
    await db.insert('journal_entries', {
      'timestamp': _date,
      'content': 'Existing journal entry',
    });
    importer = DataExportService.forRestoreTest(() async => db);
  });

  Future<String> fileFor(Map<String, dynamic> backup) async {
    final file = File(path.join(directory.path, 'backup.json'));
    await file.writeAsString(jsonEncode(backup));
    return file.path;
  }

  Future<Map<String, Object>> snapshot() async => {
    for (final table in [
      'habits',
      'habit_schedule_history',
      'projects',
      'tasks',
      'journal_entries',
      'journal_drafts',
      'focus_sessions',
    ])
      table: await db.query(
        table,
        orderBy: table == 'journal_drafts' ? 'draft_key' : 'id',
      ),
  };

  test('invalid late row is rejected before the database is opened', () async {
    final before = await snapshot();
    final backup = _backup();
    backup['data']['focusSessions'][1]['updated_at'] = 'bad date';
    var accesses = 0;
    importer = DataExportService.forRestoreTest(() async {
      accesses++;
      return db;
    });
    final result = await importer.importFromJsonDetailed(await fileFor(backup));
    expect(result.success, isFalse);
    expect(accesses, 0);
    expect(await snapshot(), before);
  });

  test('a missing collection cannot be mistaken for an empty backup', () async {
    final before = await snapshot();
    final backup = _backup();
    backup['data'].remove('focusSessions');
    final result = await importer.importFromJsonDetailed(await fileFor(backup));
    expect(result.success, isFalse);
    expect(await snapshot(), before);
  });

  test(
    'a write failure rolls back the clear and all earlier inserts',
    () async {
      final before = await snapshot();
      await db.execute("""
      CREATE TRIGGER reject_restored_journal
      BEFORE INSERT ON journal_entries
      BEGIN
        SELECT RAISE(ABORT, 'simulated write failure');
      END
      """);
      final result = await importer.importFromJsonDetailed(
        await fileFor(_backup()),
      );
      expect(result.success, isFalse);
      expect(result.settings, isNull);
      expect(await snapshot(), before);
    },
  );

  test(
    'replaces data and preserves task, project, parent and focus links',
    () async {
      final result = await importer.importFromJsonDetailed(
        await fileFor(_backup()),
      );
      expect(result.success, isTrue);
      expect(result.settings, {'dark': true});
      expect((await db.query('habits')).single['title'], 'A habit');
      final projects = await db.query(
        'projects',
        where: 'name = ?',
        whereArgs: ['IMPORT PROJECT'],
      );
      final tasks = await db.query('tasks', orderBy: 'id');
      expect(tasks.map((t) => t['id']), [31, 32]);
      expect(tasks.first['parent_id'], 32);
      expect(tasks.first['project_id'], projects.single['id']);
      final focus = await db.query('focus_sessions', orderBy: 'id');
      expect(focus.first['task_id'], 32);
      expect(focus.first['completed_at'], isNotNull);
      expect(focus.last['task_id'], isNull);
      expect(focus.last['task_title_snapshot'], 'A task');
      expect(tasks.last['completed_at'], '2025-06-10T11:00:00.000');
      final history = await db.query('habit_schedule_history', orderBy: 'id');
      expect(history, hasLength(1));
      expect(history.single['habit_id'], 21);
      final entry = (await db.query('journal_entries')).single;
      expect(entry['reflection_date'], '2025-06-10');
      expect(entry['reflection_snapshot'], '{"focusMinutes":25}');
      expect(entry['updated_at'], '2025-06-10T20:00:00.000');
      final drafts = await db.query('journal_drafts', orderBy: 'draft_key');
      expect(drafts, hasLength(2));
      expect(drafts.first['entry_id'], 41);
      expect(drafts.last['entry_id'], isNull);
    },
  );

  test('rejects duplicate reflection_date before opening database', () async {
    final before = await snapshot();
    final backup = _backup();
    (backup['data']['journalEntries'] as List).add({
      'id': 42,
      'timestamp': '2025-06-10T22:00:00',
      'content': 'Duplicate',
      'reflection_date': '2025-06-10',
    });
    var accesses = 0;
    importer = DataExportService.forRestoreTest(() async {
      accesses++;
      return db;
    });
    final result = await importer.importFromJsonDetailed(await fileFor(backup));
    expect(result.success, isFalse);
    expect(accesses, 0);
    expect(await snapshot(), before);
  });

  test('rejects invalid reflection_date and completed_at', () async {
    final before = await snapshot();
    final badReflection = _backup();
    badReflection['data']['journalEntries'][0]['reflection_date'] =
        '2025-02-30';
    expect(
      (await importer.importFromJsonDetailed(
        await fileFor(badReflection),
      )).success,
      isFalse,
    );
    final badCompleted = _backup();
    badCompleted['data']['tasks'][1]['completed_at'] = 'not-a-date';
    expect(
      (await importer.importFromJsonDetailed(
        await fileFor(badCompleted),
      )).success,
      isFalse,
    );
    expect(await snapshot(), before);
  });

  test('restores a 1.2 backup without v1.3 fields', () async {
    final result = await importer.importFromJsonDetailed(
      await fileFor(_backup(version: '1.2')),
    );
    expect(result.success, isTrue);
    expect(await db.query('habit_schedule_history'), isEmpty);
    expect(await db.query('journal_drafts'), isEmpty);
    final task = (await db.query('tasks', where: 'id = 32')).single;
    expect(task['completed_at'], isNull);
    final entry = (await db.query('journal_entries')).single;
    expect(entry['reflection_date'], isNull);
    expect(entry['reflection_snapshot'], isNull);
    expect(entry['updated_at'], isNull);
  });

  for (final version in ['1.0', '1.1']) {
    test(
      'restores a $version backup with no focus history and legacy journal date',
      () async {
        final result = await importer.importFromJsonDetailed(
          await fileFor(_backup(version: version)),
        );
        expect(result.success, isTrue);
        expect(await db.query('focus_sessions'), isEmpty);
        expect(await db.query('habit_schedule_history'), isEmpty);
        expect(await db.query('journal_drafts'), isEmpty);
        final entry = (await db.query('journal_entries')).single;
        expect(entry['timestamp'], '2025-06-10T00:00:00.000');
        expect(entry['content'], 'A journal entry');
        expect(entry['reflection_date'], isNull);
      },
    );
  }
}
