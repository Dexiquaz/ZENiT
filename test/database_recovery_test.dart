import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:zenit/core/utils/database_helper.dart';
import 'package:zenit/core/utils/secure_storage_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.davidmartos96.sqflite_sqlcipher');
  const keyName = 'db_encryption_key';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory directory;
  late File file;
  const contents = 'existing database contents';

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zenit_recovery_');
    await databaseFactory.setDatabasesPath(directory.path);
    file = File(path.join(directory.path, 'personal_organizer_secure.db'));
    await file.writeAsString(contents);
    FlutterSecureStorage.setMockInitialValues({keyName: 'original-key'});
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });

  for (final migration in [false, true]) {
    final stage = migration ? 'migration' : 'open';
    test('failed $stage preserves the database and key across retries', () async {
      final passwords = <String>[];
      var rollbacks = 0;
      final failure = PlatformException(code: 'test_failure', message: stage);
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'openDatabase':
            passwords.add(call.arguments['password'] as String);
            if (!migration) throw failure;
            return 1;
          case 'query':
            return {
              'columns': ['user_version'],
              'rows': [[8]],
            };
          case 'execute':
            final sql = call.arguments['sql'] as String;
            if (sql.startsWith('DROP TABLE')) throw failure;
            if (sql == 'ROLLBACK') rollbacks++;
            return null;
          case 'closeDatabase':
            return null;
          case 'deleteDatabase':
            await file.delete();
            return null;
          default:
            throw StateError('Unexpected database call: ${call.method}');
        }
      });

      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          DatabaseHelper().database,
          throwsA(isA<PlatformException>().having((e) => e.message, 'message', stage)),
        );
        expect(await file.readAsString(), contents);
        expect(await SecureStorageHelper.getString(keyName), 'original-key');
      }
      expect(passwords, ['original-key', 'original-key']);
      expect(rollbacks, migration ? 2 : 0);
    });
  }

  test('an existing database with a missing key is left intact', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await expectLater(DatabaseHelper().database, throwsStateError);
    expect(await file.readAsString(), contents);
    expect(await SecureStorageHelper.getString(keyName), isNull);
  });
}
