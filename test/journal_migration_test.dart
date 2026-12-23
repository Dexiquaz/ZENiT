import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zenit/core/utils/database_helper.dart';

void main() {
  sqfliteFfiInit();

  for (final legacyDateColumn in [true, false]) {
    final schema = legacyDateColumn ? 'date' : 'timestamp';
    test('v5 journal with $schema preserves entries on upgrade', () async {
      final directory = await Directory.systemTemp.createTemp('zenit_journal_');
      addTearDown(() => directory.delete(recursive: true));
      final databasePath = path.join(directory.path, 'journal.db');
      final original = await databaseFactoryFfi.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(version: 5),
      );
      final entry = <String, Object?>{
        'id': 42,
        schema: legacyDateColumn ? '2025-06-10' : '2025-06-10T09:30:00',
        'content': 'First entry',
        if (!legacyDateColumn) ...{'title': 'Morning', 'mood': 'happy'},
      };
      try {
        await original.execute(
          legacyDateColumn
              ? 'CREATE TABLE journal_entries(id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT UNIQUE, content TEXT)'
              : 'CREATE TABLE journal_entries(id INTEGER PRIMARY KEY AUTOINCREMENT, timestamp TEXT NOT NULL, title TEXT, content TEXT, mood TEXT)',
        );
        await original.insert('journal_entries', entry);
      } finally {
        await original.close();
      }

      final upgraded = await databaseFactoryFfi.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: DatabaseHelper.schemaVersion,
          onUpgrade: DatabaseHelper.upgradeSchema,
        ),
      );
      addTearDown(upgraded.close);
      expect(await upgraded.getVersion(), DatabaseHelper.schemaVersion);
      expect(await upgraded.query('journal_entries'), [
        {
          'id': 42,
          'timestamp': entry[schema],
          'title': entry['title'],
          'content': entry['content'],
          'mood': entry['mood'],
          'reflection_date': null,
          'reflection_snapshot': null,
          'updated_at': null,
        },
      ]);
      await upgraded.insert('journal_entries', {
        'timestamp': '2025-06-10T18:30:00',
        'content': 'Another entry on the same day',
      });
      expect(await upgraded.query('journal_entries'), hasLength(2));
    });
  }
}
