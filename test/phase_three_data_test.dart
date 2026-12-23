import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zenit/core/providers/settings_provider.dart';
import 'package:zenit/core/services/data_export_service.dart';
import 'package:zenit/core/utils/database_helper.dart';
import 'package:zenit/features/calendar_journal/models/journal_entry.dart';
import 'package:zenit/features/habit_tracker/models/habit.dart';
import 'package:zenit/features/todo/models/task_model.dart';
import 'package:zenit/features/todo/providers/todo_provider.dart';
import 'package:zenit/shared/utils/date_utils.dart';

void main() {
  sqfliteFfiInit();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Database db;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('zenit_phase3_');
    db = await databaseFactoryFfi.openDatabase(
      path.join(dir.path, 'phase3.db'),
      options: OpenDatabaseOptions(
        version: DatabaseHelper.schemaVersion,
        onConfigure: (database) => database.execute('PRAGMA foreign_keys = ON'),
        onCreate: DatabaseHelper.createSchema,
      ),
    );
    DatabaseHelper.setDatabaseForTest(db);
  });

  tearDown(() async {
    DatabaseHelper.setDatabaseForTest(null);
    await db.close();
    await dir.delete(recursive: true);
  });

  test('localDateKey and parseLocalDateKey validate strict calendar dates', () {
    expect(localDateKey(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    expect(parseLocalDateKey('2024-02-29'), DateTime(2024, 2, 29));
    expect(parseLocalDateKey('2026-02-29'), isNull);
    expect(parseLocalDateKey('2026-02-30'), isNull);
    expect(parseLocalDateKey('2026-1-5'), isNull);
    expect(parseLocalDateKey('not-a-date'), isNull);
  });

  test('shared daily reflection updates by identity and preserves ordinary entries', () async {
    final helper = DatabaseHelper();
    await helper.insertJournalEntry(
      JournalEntry(
        timestamp: DateTime(2026, 1, 5, 9, 30),
        title: 'Daily reflection',
        content: 'Ordinary entry with matching title',
        mood: '🙂',
      ),
    );
    expect(await helper.getDailyReflection('2026-01-05'), isNull);

    final firstSave = await helper.saveDailyReflection(
      reflectionDate: '2026-01-05',
      content: 'First note',
      mood: '😌',
      reflectionSnapshot: {'focusMinutes': 40},
      savedAt: DateTime(2026, 1, 5, 21, 0),
    );
    final secondSave = await helper.saveDailyReflection(
      reflectionDate: '2026-01-05',
      content: 'Edited note',
      mood: '✨',
      savedAt: DateTime(2026, 1, 6, 8, 15),
    );

    expect(secondSave.id, firstSave.id);
    expect(secondSave.timestamp, DateTime(2026, 1, 5, 21, 0));
    expect(secondSave.updatedAt, DateTime(2026, 1, 6, 8, 15));
    expect(secondSave.reflectionSnapshot, {'focusMinutes': 40});
    expect(secondSave.content, 'Edited note');

    final dayEntries = await helper.getJournalEntriesForDate(
      DateTime(2026, 1, 5),
    );
    expect(dayEntries, hasLength(2));
    expect(
      dayEntries.where((e) => e.reflectionDate == null).single.content,
      'Ordinary entry with matching title',
    );
  });

  test('getJournalEntriesForMonth includes entries on the last day of the month', () async {
    final helper = DatabaseHelper();
    await helper.insertJournalEntry(
      JournalEntry(
        timestamp: DateTime(2026, 1, 31, 22, 45),
        title: 'Month end',
        content: 'Should be returned',
      ),
    );
    await helper.insertJournalEntry(
      JournalEntry(
        timestamp: DateTime(2026, 2, 1, 0, 5),
        title: 'Next month',
        content: 'Should be excluded',
      ),
    );

    final janEntries = await helper.getJournalEntriesForMonth(2026, 1);
    expect(janEntries.map((e) => e.title), ['Month end']);
  });

  test('journal drafts persist, replace by key, and clear when linked entry is deleted', () async {
    final helper = DatabaseHelper();
    final entryId = await helper.insertJournalEntry(
      JournalEntry(
        timestamp: DateTime(2026, 3, 10, 18, 0),
        title: 'Initial',
        content: 'Body',
      ),
    );
    final editKey = JournalDraft.editEntryKey(entryId);
    await helper.saveJournalDraft(
      JournalDraft(
        draftKey: editKey,
        entryId: entryId,
        targetDate: '2026-03-10',
        title: 'Edited draft',
        content: 'Work in progress',
        updatedAt: DateTime(2026, 3, 10, 18, 5),
      ),
    );
    await helper.saveJournalDraft(
      JournalDraft(
        draftKey: editKey,
        entryId: entryId,
        targetDate: '2026-03-10',
        title: 'Edited draft v2',
        content: 'Updated body',
        updatedAt: DateTime(2026, 3, 10, 18, 10),
      ),
    );
    final recovered = await helper.getJournalDraft(editKey);
    expect(recovered?.title, 'Edited draft v2');

    await helper.deleteJournalEntry(entryId);
    expect(await helper.getJournalDraft(editKey), isNull);
  });

  test('habit schedule history records initial schedule and only schedule edits', () async {
    final helper = DatabaseHelper();
    final createdAt = DateTime(2026, 2, 1, 9, 0);
    final habitId = await helper.insertHabit(
      Habit(
        title: 'Stretch',
        recurrence: HabitRecurrence.daily,
        createdAt: createdAt,
      ),
    );
    final initial = (await helper.getHabits()).single;

    // Non-schedule edits must not create spurious history entries.
    await helper.updateHabit(
      initial.copyWith(
        title: 'Morning stretch',
        completionDates: [DateTime(2026, 2, 1)],
      ),
      effectiveFrom: DateTime(2026, 2, 2, 9, 0),
    );
    expect(await helper.getHabitScheduleHistory(habitId: habitId), hasLength(1));

    // Changing recurrence appends a new effective row.
    await helper.updateHabit(
      initial.copyWith(recurrence: HabitRecurrence.weekly, reminderWeekday: 1),
      effectiveFrom: DateTime(2026, 2, 3, 9, 0),
    );
    final history = await helper.getHabitScheduleHistory(habitId: habitId);
    expect(history, hasLength(2));
    expect(history.first.recurrence, HabitRecurrence.daily);
    expect(history.last.recurrence, HabitRecurrence.weekly);
    expect(history.last.reminderWeekday, 1);

    await helper.deleteHabit(habitId);
    expect(await helper.getHabitScheduleHistory(habitId: habitId), isEmpty);
  });

  test('TaskNotifier records completedAt on completion and clears it on reopen', () async {
    final helper = DatabaseHelper();
    final legacyId = await helper.insertTask(
      Task(
        title: 'Legacy done task',
        completed: true,
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    final activeId = await helper.insertTask(
      Task(
        title: 'Active task',
        completed: false,
        createdAt: DateTime(2026, 1, 2),
      ),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(taskListProvider.notifier);
    final legacy = (await helper.getTaskById(legacyId))!;
    expect(legacy.completedAt, isNull);
    await notifier.updateTask(legacy.copyWith(title: 'Legacy renamed'));
    expect((await helper.getTaskById(legacyId))!.completedAt, isNull);

    final active = (await helper.getTaskById(activeId))!;
    await notifier.toggleTask(active);
    final done = (await helper.getTaskById(activeId))!;
    expect(done.completed, isTrue);
    expect(done.completedAt, isNotNull);

    await notifier.toggleTask(done);
    final reopened = (await helper.getTaskById(activeId))!;
    expect(reopened.completed, isFalse);
    expect(reopened.completedAt, isNull);
  });

  test('SettingsNotifier persists privacy/appearance and preserves them across legacy backup import', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(settingsProvider.notifier);
    await container.read(settingsProvider.future);
    await notifier.setThemeMode(AppThemeMode.light);
    await notifier.setReducedMotion(true);
    await notifier.setHapticsEnabled(false);
    await notifier.setJournalLockEnabled(true);
    await notifier.setJournalAutoLock(JournalAutoLock.fiveMinutes);
    await notifier.setJournalHidePreviews(true);
    final exportTime = DateTime(2026, 4, 1, 12, 0);
    await notifier.setLastExportedAt(exportTime);

    // Simulate a legacy v1.2 backup map with currency and without privacy/theme keys.
    await notifier.applyBackupMap({
      'currency': '₹',
      'focusDurationMinutes': 40,
      'breakDurationMinutes': 10,
      'hasCompletedOnboarding': true,
    });
    final restored = await container.read(settingsProvider.future);
    expect(restored.currency, '₹');
    expect(restored.focusDurationMinutes, 40);
    expect(restored.themeMode, AppThemeMode.light);
    expect(restored.reducedMotion, isTrue);
    expect(restored.hapticsEnabled, isFalse);
    expect(restored.journalLockEnabled, isTrue);
    expect(restored.journalAutoLock, JournalAutoLock.fiveMinutes);
    expect(restored.journalHidePreviews, isTrue);
    expect(await notifier.getLastExportedAt(), exportTime);

    // Export v1.3 JSON round-trip includes new schema fields.
    final bytes = await DataExportService().createJsonBackup(
      settings: await notifier.exportBackupMap(),
    );
    final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    expect(decoded['version'], '1.3');
    final data = decoded['data'] as Map<String, dynamic>;
    expect(data.containsKey('habitScheduleHistory'), isTrue);
    expect(data.containsKey('journalDrafts'), isTrue);
    expect(decoded['settings']['journalLockEnabled'], isTrue);
  });
}
