import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zenit/core/utils/database_helper.dart';

void main() {
  sqfliteFfiInit();
  test(
    'opening a populated Build 6 database preserves original rows and links',
    () async {
      final dir = await Directory.systemTemp.createTemp('zenit_v9_');
      addTearDown(() => dir.delete(recursive: true));
      final file = path.join(dir.path, 'app.db');
      final sql = await File('test/fixtures/build6_v9.sql').readAsString();
      final old = await databaseFactoryFfi.openDatabase(
        file,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (db, _) async {
            for (final statement in sql.split(';')) {
              if (statement.trim().isNotEmpty) await db.execute(statement);
            }
          },
        ),
      );
      const tables = [
        'projects',
        'tasks',
        'habits',
        'focus_sessions',
        'journal_entries',
      ];
      final original = <String, List<Map<String, Object?>>>{};
      try {
        for (final table in tables) {
          original[table] = await old.query(table, orderBy: 'id');
        }
      } finally {
        await old.close();
      }
      final current = await databaseFactoryFfi.openDatabase(
        file,
        options: OpenDatabaseOptions(
          version: DatabaseHelper.schemaVersion,
          onUpgrade: DatabaseHelper.upgradeSchema,
        ),
      );
      addTearDown(current.close);
      for (final table in tables) {
        final rows = original[table]!;
        expect(
          await current.query(
            table,
            columns: rows.first.keys.toList(),
            orderBy: 'id',
          ),
          rows,
          reason: table,
        );
      }
      expect(await current.getVersion(), DatabaseHelper.schemaVersion);
      for (final table in tables) {
        final rows = original[table]!;
        expect(
          await current.query(
            table,
            columns: rows.first.keys.toList(),
            orderBy: 'id',
          ),
          rows,
          reason: table,
        );
      }
      // Verify additive v10 fields never fabricate historical values.
      final taskRow = (await current.query('tasks', where: 'id = 2')).single;
      expect(taskRow['completed'], 1);
      expect(taskRow['completed_at'], isNull);

      final ordinaryReflectionRow = (await current.query(
        'journal_entries',
        where: 'id = 5',
      )).single;
      expect(ordinaryReflectionRow['title'], 'Daily reflection');
      expect(ordinaryReflectionRow['reflection_date'], isNull);
      expect(ordinaryReflectionRow['reflection_snapshot'], isNull);
      expect(ordinaryReflectionRow['updated_at'], isNull);

      expect(await current.query('habit_schedule_history'), isEmpty);
      expect(await current.query('journal_drafts'), isEmpty);
      expect(await current.rawQuery('PRAGMA foreign_key_check'), isEmpty);

      // Verify upgrade step is idempotent.
      await DatabaseHelper.upgradeSchema(
        current,
        9,
        DatabaseHelper.schemaVersion,
      );
      expect(
        await current.query('journal_entries', orderBy: 'id'),
        hasLength(2),
      );

      // Unique partial index allows multiple ordinary entries on the same day,
      // but only one explicitly marked daily reflection per local date.
      await current.insert('journal_entries', {
        'timestamp': '2026-01-05T21:00:00',
        'title': 'Daily reflection',
        'content': 'Explicit reflection',
        'reflection_date': '2026-01-05',
      });
      await expectLater(
        current.insert('journal_entries', {
          'timestamp': '2026-01-05T22:00:00',
          'title': 'Duplicate reflection',
          'content': 'Should fail',
          'reflection_date': '2026-01-05',
        }),
        throwsA(isA<DatabaseException>()),
      );
    },
  );
}
