import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';
import 'package:zenit/core/providers/settings_provider.dart';
import 'package:zenit/core/theme/app_theme.dart';
import 'package:zenit/core/utils/database_helper.dart';
import 'package:zenit/features/calendar_journal/models/journal_entry.dart';
import 'package:zenit/features/calendar_journal/providers/journal_provider.dart';
import 'package:zenit/features/calendar_journal/services/journal_insights_service.dart';
import 'package:zenit/features/calendar_journal/services/journal_lock_service.dart';
import 'package:zenit/features/calendar_journal/services/journal_prompts.dart';
import 'package:zenit/features/calendar_journal/views/calendar_journal_view.dart';
import 'package:zenit/features/calendar_journal/widgets/journal_editor_view.dart';
import 'package:zenit/features/dashboard/services/daily_review_service.dart';
import 'package:zenit/features/dashboard/widgets/daily_review_dialog.dart';
import 'package:zenit/features/habit_tracker/models/habit.dart';
import 'package:zenit/features/habit_tracker/providers/habit_provider.dart';
import 'package:zenit/features/todo/models/task_model.dart';
import 'package:zenit/features/todo/providers/todo_provider.dart';
import 'package:zenit/features/zen_mode/models/focus_session.dart';
import 'package:zenit/features/zen_mode/providers/focus_history_provider.dart';

class _FakeAuthClient implements JournalAuthClient {
  bool supported = true;
  JournalAuthOutcome nextOutcome;
  int calls = 0;

  _FakeAuthClient({
    this.nextOutcome = const JournalAuthOutcome(
      status: JournalAuthStatus.authenticated,
    ),
  });

  @override
  Future<bool> canAuthenticate() async => supported;

  @override
  Future<JournalAuthOutcome> authenticate({required String reason}) async {
    calls++;
    return nextOutcome;
  }
}

class _FixedProNotifier extends ProAccessNotifier {
  final bool value;
  _FixedProNotifier(this.value);

  @override
  Future<bool> build() async => value;
}

class _FixedTasksNotifier extends TaskNotifier {
  @override
  Future<List<Task>> build() async => const [];
}

class _FixedHabitsNotifier extends HabitNotifier {
  @override
  Future<List<Habit>> build() async => const [];
}

class _MemoryJournalNotifier extends JournalNotifier {
  final List<JournalEntry> entries;
  final Map<String, JournalDraft> drafts;

  _MemoryJournalNotifier({
    List<JournalEntry>? entries,
    Map<String, JournalDraft>? drafts,
  }) : entries = entries ?? [],
       drafts = drafts ?? {};

  @override
  Future<List<JournalEntry>> build() async => List.of(entries);

  @override
  Future<JournalDraft?> loadDraft(String draftKey) async => drafts[draftKey];

  @override
  Future<void> saveDraft(JournalDraft draft) async {
    if (draft.isEmpty) {
      drafts.remove(draft.draftKey);
    } else {
      drafts[draft.draftKey] = draft;
    }
  }

  @override
  Future<void> deleteDraft(String draftKey) async {
    drafts.remove(draftKey);
  }

  @override
  Future<int> addEntry(
    String title,
    String content, {
    String? mood,
    DateTime? dateOverride,
    String? draftKeyToClear,
  }) async {
    final id = entries.length + 1;
    entries.add(
      JournalEntry(
        id: id,
        timestamp: dateOverride ?? DateTime.now(),
        title: title,
        content: content,
        mood: mood,
      ),
    );
    if (draftKeyToClear != null) drafts.remove(draftKeyToClear);
    return id;
  }
}

void main() {
  sqfliteFfiInit();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Database db;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('zenit_phase4_');
    db = await databaseFactoryFfi.openDatabase(
      path.join(dir.path, 'phase4.db'),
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

  group('DailyReviewService', () {
    test(
      'counts only timestamped completions today and separates legacy tasks',
      () {
        final now = DateTime(2026, 5, 10, 14, 30);
        final tasks = [
          // Legacy completed without completed_at -> MUST NOT count today.
          Task(
            id: 1,
            title: 'Legacy done',
            completed: true,
            createdAt: DateTime(2026, 5, 1),
          ),
          // Completed today (even though due yesterday -> counts as overdue cleared).
          Task(
            id: 2,
            title: 'Cleared overdue',
            completed: true,
            dueDate: DateTime(2026, 5, 9, 10, 0),
            createdAt: DateTime(2026, 5, 1),
            completedAt: DateTime(2026, 5, 10, 11, 0),
          ),
          // Active overdue -> Unfinished business.
          Task(
            id: 3,
            title: 'Overdue active',
            completed: false,
            dueDate: DateTime(2026, 5, 8, 9, 0),
            createdAt: DateTime(2026, 5, 1),
          ),
          // Active due today -> Unfinished business.
          Task(
            id: 4,
            title: 'Due today active',
            completed: false,
            dueDate: DateTime(2026, 5, 10, 18, 0),
            createdAt: DateTime(2026, 5, 10, 8, 0),
          ),
          // Active future -> MUST NOT appear in Unfinished business.
          Task(
            id: 5,
            title: 'Tomorrow task',
            completed: false,
            dueDate: DateTime(2026, 5, 11, 9, 0),
            createdAt: DateTime(2026, 5, 10, 8, 0),
          ),
          // Completed yesterday before 14:30 -> included in elapsed comparison.
          Task(
            id: 6,
            title: 'Yesterday morning',
            completed: true,
            createdAt: DateTime(2026, 5, 8),
            completedAt: DateTime(2026, 5, 9, 10, 0),
          ),
          // Completed yesterday AFTER 14:30 -> excluded from elapsed comparison.
          Task(
            id: 7,
            title: 'Yesterday evening',
            completed: true,
            createdAt: DateTime(2026, 5, 8),
            completedAt: DateTime(2026, 5, 9, 20, 0),
          ),
        ];

        final review = DailyReviewService.build(
          now: now,
          tasks: tasks,
          habits: const [],
          scheduleHistory: const [],
          focusSessions: const [],
          period: ReviewPeriod.yesterday,
          isPro: false,
        );

        expect(review.tasksCompletedToday, 1);
        expect(review.legacyCompletedWithoutTimestampCount, 1);
        expect(review.taskComparison.baselineValue, 1);
        expect(review.isPartialDay, isTrue);
        expect(review.periodLabel, contains('14:30'));
        expect(review.overdueTasks.map((t) => t.title), ['Overdue active']);
        expect(review.dueTodayTasks.map((t) => t.title), ['Due today active']);
        expect(
          review.highlights.any((h) => h.title.contains('overdue')),
          isTrue,
        );
      },
    );

    test(
      'uses habit schedule history without guessing pre-v10 past schedules',
      () {
        final now = DateTime(2026, 5, 10, 18, 0);
        final habit = Habit(
          id: 1,
          title: 'Walk',
          recurrence: HabitRecurrence.daily,
          createdAt: DateTime(2026, 4, 1),
          completionDates: [
            DateTime(2026, 5, 8),
            DateTime(2026, 5, 9),
            DateTime(2026, 5, 10),
          ],
        );

        final withoutHistory = DailyReviewService.build(
          now: now,
          tasks: const [],
          habits: [habit],
          scheduleHistory: const [],
          focusSessions: const [],
          period: ReviewPeriod.yesterday,
          isPro: false,
        );
        expect(withoutHistory.habitsScheduledToday, 1);
        expect(withoutHistory.habitComparison.hasComparison, isFalse);
        expect(
          withoutHistory.highlights.any((h) => h.title == '3-day streak'),
          isTrue,
        );

        final withHistory = DailyReviewService.build(
          now: now,
          tasks: const [],
          habits: [habit],
          scheduleHistory: [
            HabitScheduleChange(
              id: 1,
              habitId: 1,
              recurrence: HabitRecurrence.daily,
              effectiveFrom: DateTime(2026, 5, 1),
            ),
          ],
          focusSessions: const [],
          period: ReviewPeriod.yesterday,
          isPro: false,
        );
        expect(withHistory.habitComparison.hasComparison, isTrue);
        expect(withHistory.habitComparison.baselineValue, 1);
      },
    );

    test(
      'suppresses insight and highlights on a quiet day with no history',
      () {
        final review = DailyReviewService.build(
          now: DateTime(2026, 5, 10, 20, 0),
          tasks: const [],
          habits: const [],
          scheduleHistory: const [],
          focusSessions: const [],
          period: ReviewPeriod.last7Days,
          isPro: true,
        );
        expect(review.personalizedInsight, isNull);
        expect(review.highlights, isEmpty);
        expect(review.hasSufficientComparisonHistory, isFalse);
      },
    );
  });

  group('JournalInsightsService & Prompts', () {
    test('separates basic and advanced prompts', () {
      expect(JournalPrompts.basic, isNotEmpty);
      expect(JournalPrompts.advanced, isNotEmpty);
      expect(JournalPrompts.basic.every((p) => !p.isAdvanced), isTrue);
      expect(JournalPrompts.advanced.every((p) => p.isAdvanced), isTrue);
    });

    test(
      'computes streaks, word counts, monthly report, and mood/activity only with 3+ days',
      () {
        final now = DateTime(2026, 5, 10, 20, 0);
        final entries = [
          JournalEntry(
            id: 1,
            timestamp: DateTime(2026, 5, 8, 21, 0),
            title: 'Day 1',
            content: 'One two three',
            mood: '😊',
          ),
          JournalEntry(
            id: 2,
            timestamp: DateTime(2026, 5, 9, 21, 0),
            title: 'Day 2',
            content: 'Four five',
            mood: '😊',
          ),
          JournalEntry(
            id: 3,
            timestamp: DateTime(2026, 5, 10, 21, 0),
            title: 'Daily reflection',
            content: 'Six seven eight nine',
            mood: '🎯',
            reflectionDate: '2026-05-10',
          ),
        ];
        final tasks = [
          Task(
            id: 1,
            title: 'T1',
            completed: true,
            createdAt: DateTime(2026, 5, 8),
            completedAt: DateTime(2026, 5, 8, 12, 0),
          ),
          Task(
            id: 2,
            title: 'T2',
            completed: true,
            createdAt: DateTime(2026, 5, 9),
            completedAt: DateTime(2026, 5, 9, 12, 0),
          ),
        ];
        final focus = [
          FocusSession(
            id: 1,
            status: FocusSessionStatus.completed,
            phase: FocusSessionPhase.focus,
            focusDuration: const Duration(minutes: 25),
            breakDuration: const Duration(minutes: 5),
            remaining: Duration.zero,
            completedFocusSessions: 1,
            startedAt: DateTime(2026, 5, 10, 9, 0),
            updatedAt: DateTime(2026, 5, 10, 9, 25),
            completedAt: DateTime(2026, 5, 10, 9, 25),
          ),
        ];

        expect(JournalInsightsService.countWords('  hello\n\tworld  '), 2);
        final snapshot = JournalInsightsService.compute(
          entries: entries,
          tasks: tasks,
          focusSessions: focus,
          now: now,
        );
        expect(snapshot.totalEntries, 3);
        expect(snapshot.daysJournaled, 3);
        expect(snapshot.currentStreak, 3);
        expect(snapshot.longestStreak, 3);
        expect(snapshot.overlappingActivityDays, 3);
        expect(snapshot.moodProductivity, hasLength(2));

        final report = JournalInsightsService.buildMonthlyReport(
          entries: entries,
          year: 2026,
          month: 5,
        );
        expect(report.entryCount, 3);
        expect(report.reflectionCount, 1);
        expect(report.daysJournaled, 3);
      },
    );
  });

  group('JournalLockNotifier', () {
    test(
      'handles canceled/unavailable auth, immediate lock, and timed grace period',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'setting_journal_lock_enabled': 'true',
          'setting_journal_auto_lock': 'fiveMinutes',
        });
        var clock = DateTime(2026, 5, 10, 10, 0);
        final fakeAuth = _FakeAuthClient(
          nextOutcome: const JournalAuthOutcome(
            status: JournalAuthStatus.canceled,
            message: 'Canceled by user',
          ),
        );
        final container = ProviderContainer(
          overrides: [
            journalAuthClientProvider.overrideWithValue(fakeAuth),
            journalClockProvider.overrideWithValue(() => clock),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.future);

        final lock = container.read(journalLockProvider.notifier);
        expect(lock.isContentLocked, isTrue);

        // Canceled authentication keeps content locked.
        final canceled = await lock.authenticate();
        expect(canceled.isAuthenticated, isFalse);
        expect(lock.isContentLocked, isTrue);

        // Unavailable authentication keeps content locked.
        fakeAuth.nextOutcome = const JournalAuthOutcome(
          status: JournalAuthStatus.unavailable,
          message: 'Unavailable',
        );
        final unavailable = await lock.authenticate();
        expect(unavailable.isAuthenticated, isFalse);
        expect(lock.isContentLocked, isTrue);

        // Successful unlock.
        fakeAuth.nextOutcome = const JournalAuthOutcome(
          status: JournalAuthStatus.authenticated,
        );
        expect((await lock.authenticate()).isAuthenticated, isTrue);
        expect(lock.isContentLocked, isFalse);

        // Background for 2 minutes (< 5 min grace) -> stays unlocked.
        lock.onAppBackgrounded();
        clock = clock.add(const Duration(minutes: 2));
        lock.onAppResumed();
        expect(lock.isContentLocked, isFalse);

        // Background for 6 minutes (>= 5 min grace) -> locks.
        lock.onAppBackgrounded();
        clock = clock.add(const Duration(minutes: 6));
        lock.onAppResumed();
        expect(lock.isContentLocked, isTrue);

        // Immediate auto-lock locks as soon as app goes to background.
        await container
            .read(settingsProvider.notifier)
            .setJournalAutoLock(JournalAutoLock.immediate);
        await lock.authenticate();
        expect(lock.isContentLocked, isFalse);
        lock.onAppBackgrounded();
        expect(lock.isContentLocked, isTrue);
      },
    );
  });

  group('Shared reflections & midnight rollover', () {
    test(
      'repeated saves, Journal edits, deletion, and midnight rollover share one record per day',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(journalProvider.notifier);

        await notifier.addEntry(
          'Daily reflection',
          'Ordinary entry',
          mood: '🙂',
        );
        final first = await notifier.saveDailyReflection(
          reflectionDate: '2026-05-10',
          content: 'First note',
          mood: '😌',
          reflectionSnapshot: {'focusMinutes': 30},
        );
        final second = await notifier.saveDailyReflection(
          reflectionDate: '2026-05-10',
          content: 'Updated from review',
          mood: '✨',
        );
        expect(second.id, first.id);
        expect(second.timestamp, first.timestamp);
        expect(second.reflectionSnapshot, {'focusMinutes': 30});

        // Editing from Journal updates the same record read by Daily Review.
        await notifier.updateEntry(
          second.copyWith(content: 'Updated from journal'),
        );
        final reloaded = await container.read(
          dailyReflectionProvider('2026-05-10').future,
        );
        expect(reloaded?.id, first.id);
        expect(reloaded?.content, 'Updated from journal');

        // Midnight rollover: next day has no reflection yet.
        expect(
          await container.read(dailyReflectionProvider('2026-05-11').future),
          isNull,
        );

        // Deleting the reflection preserves the ordinary entry with matching title.
        await notifier.deleteEntry(first.id!);
        expect(
          await container.read(dailyReflectionProvider('2026-05-10').future),
          isNull,
        );
        final all = await DatabaseHelper().getAllJournalEntries();
        expect(all.single.content, 'Ordinary entry');
        expect(all.single.reflectionDate, isNull);
      },
    );
  });

  group('Journal & Daily Review widgets', () {
    testWidgets(
      'locked journal hides titles, bodies, search, and Daily Review reflection',
      (tester) async {
        final today = DateTime.now();
        final todayKey =
            '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
        final secretEntry = JournalEntry(
          id: 1,
          timestamp: today,
          title: 'Secret title',
          content: 'Very private content',
          mood: '😌',
          reflectionDate: todayKey,
        );
        FlutterSecureStorage.setMockInitialValues({
          'setting_journal_lock_enabled': 'true',
        });
        final fakeAuth = _FakeAuthClient();

        final sharedOverrides = [
          journalAuthClientProvider.overrideWithValue(fakeAuth),
          proAccessProvider.overrideWith(() => _FixedProNotifier(false)),
          taskListProvider.overrideWith(_FixedTasksNotifier.new),
          habitListProvider.overrideWith(_FixedHabitsNotifier.new),
          habitScheduleHistoryProvider.overrideWith((_) async => const []),
          allFocusSessionsProvider.overrideWith((_) async => const []),
          allJournalEntriesProvider.overrideWith((_) async => [secretEntry]),
          allJournalDraftsProvider.overrideWith((_) async => const []),
          daysWithEntriesProvider.overrideWith((_, __) async => {today.day}),
          dailyReflectionProvider.overrideWith((_, __) async => secretEntry),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: sharedOverrides,
            child: MaterialApp(
              theme: AppTheme.premiumDark,
              home: const CalendarJournalView(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Journal is locked'), findsOneWidget);
        expect(find.text('Secret title'), findsNothing);
        expect(find.text('Very private content'), findsNothing);
        expect(find.text('New entry'), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            overrides: sharedOverrides,
            child: MaterialApp(
              theme: AppTheme.premiumDark,
              home: const Scaffold(body: DailyReviewDialog()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Reflection is hidden while your journal is locked.'),
          findsOneWidget,
        );
        expect(find.text('Very private content'), findsNothing);
      },
    );

    testWidgets('Journal hides previews when journalHidePreviews is enabled', (
      tester,
    ) async {
      final today = DateTime.now();
      final entry = JournalEntry(
        id: 1,
        timestamp: today,
        title: 'Visible heading',
        content: 'Hidden snippet text',
        mood: '😊',
      );
      FlutterSecureStorage.setMockInitialValues({
        'setting_journal_hide_previews': 'true',
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proAccessProvider.overrideWith(() => _FixedProNotifier(false)),
            taskListProvider.overrideWith(_FixedTasksNotifier.new),
            allFocusSessionsProvider.overrideWith((_) async => const []),
            allJournalEntriesProvider.overrideWith((_) async => [entry]),
            allJournalDraftsProvider.overrideWith((_) async => const []),
            daysWithEntriesProvider.overrideWith((_, __) async => {today.day}),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: const CalendarJournalView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Visible heading'), findsOneWidget);
      expect(find.text('Hidden snippet text'), findsNothing);
      expect(find.text('Preview hidden. Tap to read.'), findsOneWidget);
    });

    testWidgets(
      'DailyReviewDialog fits narrow screen with enlarged text and keyboard',
      (tester) async {
        tester.view.physicalSize = const Size(340, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              proAccessProvider.overrideWith(() => _FixedProNotifier(false)),
              taskListProvider.overrideWith(_FixedTasksNotifier.new),
              habitListProvider.overrideWith(_FixedHabitsNotifier.new),
              habitScheduleHistoryProvider.overrideWith((_) async => const []),
              allFocusSessionsProvider.overrideWith((_) async => const []),
              dailyReflectionProvider.overrideWith((_, __) async => null),
            ],
            child: MaterialApp(
              theme: AppTheme.premiumDark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.3),
                  viewInsets: const EdgeInsets.only(bottom: 340),
                ),
                child: child!,
              ),
              home: const Scaffold(body: DailyReviewDialog()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Daily review'), findsOneWidget);
        expect(find.text('Quick reflection'), findsOneWidget);
      },
    );

    testWidgets('JournalEditorView recovers saved draft and clears on save', (
      tester,
    ) async {
      final today = DateTime(2026, 5, 10, 12, 0);
      final draftKey = JournalDraft.newEntryKey('2026-05-10');
      final memoryNotifier = _MemoryJournalNotifier(
        drafts: {
          draftKey: JournalDraft(
            draftKey: draftKey,
            targetDate: '2026-05-10',
            title: 'Recovered title',
            content: 'Recovered note body',
            mood: '✨',
            updatedAt: today,
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proAccessProvider.overrideWith(() => _FixedProNotifier(false)),
            journalProvider.overrideWith(() => memoryNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: JournalEditorView(targetDate: today),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saved draft found from earlier.'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(find.text('Recovered title'), findsOneWidget);
      expect(find.text('Recovered note body'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(memoryNotifier.entries, hasLength(1));
      expect(memoryNotifier.entries.single.title, 'Recovered title');
      expect(memoryNotifier.drafts, isEmpty);
    });
  });
}
