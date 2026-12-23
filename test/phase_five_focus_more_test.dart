import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:zenit/core/providers/pro_access_provider.dart';
import 'package:zenit/core/providers/settings_provider.dart';
import 'package:zenit/core/services/data_export_service.dart';
import 'package:zenit/core/theme/app_theme.dart';
import 'package:zenit/features/more/views/more_view.dart';
import 'package:zenit/features/todo/models/task_model.dart';
import 'package:zenit/features/todo/providers/todo_provider.dart';
import 'package:zenit/features/zen_mode/models/focus_session.dart';
import 'package:zenit/features/zen_mode/providers/focus_history_provider.dart';
import 'package:zenit/features/zen_mode/providers/focus_stats_provider.dart';
import 'package:zenit/features/zen_mode/providers/zen_mode_provider.dart';
import 'package:zenit/features/zen_mode/views/focus_history_view.dart';
import 'package:zenit/features/zen_mode/views/zen_mode_view.dart';
import 'package:zenit/features/zen_mode/widgets/focus_settings_sheet.dart';

class _FixedPro extends ProAccessNotifier {
  final bool value;
  _FixedPro(this.value);

  @override
  Future<bool> build() async => value;
}

class _FixedTasks extends TaskNotifier {
  @override
  Future<List<Task>> build() async => [
    Task(id: 1, title: 'Ship Phase 5', createdAt: DateTime(2026, 5, 10)),
  ];
}

class _FakeZenTimer extends ZenTimerNotifier {
  final ZenTimerState initial;
  bool resetCalled = false;

  _FakeZenTimer(this.initial);

  @override
  ZenTimerState build() => initial;

  @override
  Future<void> reset() async {
    resetCalled = true;
    state = ZenTimerState.initial(
      focusDuration: state.focusDuration,
      breakDuration: state.breakDuration,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'inspectJsonBackup previews valid counts and rejects malformed files',
    () async {
      final dir = await Directory.systemTemp.createTemp('zenit_preview_');
      addTearDown(() => dir.delete(recursive: true));

      final service = DataExportService();
      final validFile = File(path.join(dir.path, 'valid.json'));
      await validFile.writeAsString(
        jsonEncode({
          'version': '1.3',
          'exportedAt': '2026-05-10T10:30:00.000',
          'settings': {'themeMode': 'dark'},
          'data': {
            'projects': [
              {'id': 1, 'name': 'PERSONAL'},
            ],
            'habits': [
              {
                'id': 1,
                'title': 'Read',
                'created_at': '2026-05-01T08:00:00.000',
              },
            ],
            'habitScheduleHistory': [],
            'tasks': [
              {
                'id': 1,
                'title': 'Task 1',
                'created_at': '2026-05-01T08:00:00.000',
              },
            ],
            'journalEntries': [
              {
                'id': 1,
                'timestamp': '2026-05-09T21:00:00.000',
                'title': 'Note',
                'content': 'Body',
              },
            ],
            'journalDrafts': [],
            'focusSessions': [],
          },
        }),
      );

      final preview = await service.inspectJsonBackup(validFile.path);
      expect(preview.isValid, isTrue);
      expect(preview.version, '1.3');
      expect(preview.projectsCount, 1);
      expect(preview.habitsCount, 1);
      expect(preview.tasksCount, 1);
      expect(preview.journalEntriesCount, 1);
      expect(preview.focusSessionsCount, 0);

      final badFile = File(path.join(dir.path, 'bad.json'));
      await badFile.writeAsString('{"version":"9.9","data":{}}');
      final invalid = await service.inspectJsonBackup(badFile.path);
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, isNotNull);
    },
  );

  testWidgets(
    'ZenModeView idle shows single Start focus button, Silent Focus, and Pro Ambient badge on narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(340, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proAccessProvider.overrideWith(() => _FixedPro(false)),
            taskListProvider.overrideWith(_FixedTasks.new),
            todayTotalFocusStatsProvider.overrideWith(
              (_) async =>
                  const TaskFocusStats(todayMinutes: 25, weekCycles: 2),
            ),
            zenTimerProvider.overrideWith(
              () => _FakeZenTimer(ZenTimerState.initial()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const ZenModeView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('25:00'), findsOneWidget);
      expect(find.text('Start focus'), findsOneWidget);
      expect(find.text('Quick focus'), findsNothing);
      expect(find.text('Start with task'), findsNothing);
      expect(find.text('Silent Focus'), findsOneWidget);
      expect(find.text('Ambient · Pro'), findsOneWidget);
      expect(find.textContaining('Today: 25m'), findsOneWidget);
    },
  );

  testWidgets('ZenModeView running shows Pause, Skip, and confirmed End', (
    tester,
  ) async {
    final fakeTimer = _FakeZenTimer(
      ZenTimerState(
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        remaining: const Duration(minutes: 18),
        phase: FocusSessionPhase.focus,
        isRunning: true,
        completedFocusSessions: 0,
        activeSessionId: 10,
        linkedTaskId: 1,
        linkedTaskTitle: 'Ship Phase 5',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          proAccessProvider.overrideWith(() => _FixedPro(true)),
          taskListProvider.overrideWith(_FixedTasks.new),
          todayTotalFocusStatsProvider.overrideWith(
            (_) async => const TaskFocusStats(todayMinutes: 0, weekCycles: 0),
          ),
          zenTimerProvider.overrideWith(() => fakeTimer),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: const ZenModeView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start focus'), findsNothing);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('End'), findsOneWidget);
    expect(find.text('Ambient View'), findsOneWidget);

    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(find.text('End focus session?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(fakeTimer.resetCalled, isFalse);

    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End session'));
    await tester.pumpAndSettle();
    expect(fakeTimer.resetCalled, isTrue);
  });

  testWidgets('FocusHistoryView groups sessions by date and shows totals', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10, 0);
    final yesterday = today.subtract(const Duration(days: 1));
    final sessions = [
      FocusSession(
        id: 1,
        taskTitleSnapshot: 'Deep work',
        status: FocusSessionStatus.completed,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        remaining: Duration.zero,
        completedFocusSessions: 2,
        startedAt: today,
        updatedAt: today,
        completedAt: today,
      ),
      FocusSession(
        id: 2,
        status: FocusSessionStatus.cancelled,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        remaining: const Duration(minutes: 15),
        completedFocusSessions: 0,
        startedAt: yesterday,
        updatedAt: yesterday,
        completedAt: yesterday,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allFocusSessionsProvider.overrideWith((_) async => sessions),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: const FocusHistoryView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsOneWidget);
    expect(find.text('Quick focus'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Ended early'), findsOneWidget);
    expect(find.textContaining('Today ·'), findsOneWidget);
    expect(find.textContaining('Yesterday ·'), findsOneWidget);
    expect(find.text('50m'), findsWidgets);
  });

  testWidgets('FocusSettingsSheet renders presets and Silent Focus toggle', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          zenTimerProvider.overrideWith(
            () => _FakeZenTimer(ZenTimerState.initial()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: const Scaffold(body: FocusSettingsSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('15 / 3'), findsOneWidget);
    expect(find.text('25 / 5'), findsOneWidget);
    expect(find.text('45 / 10'), findsOneWidget);
    expect(find.text('50 / 10'), findsOneWidget);
    expect(find.text('Silent Focus'), findsOneWidget);
  });

  testWidgets('MoreView opens Appearance sheet and updates themeMode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(340, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [proAccessProvider.overrideWith(() => _FixedPro(false))],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.2)),
            child: child!,
          ),
          home: const MoreView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Explore Pro'), findsOneWidget);
    expect(find.text('Settings & backup'), findsNothing);
    expect(find.text('Currency symbol'), findsNothing);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Reduced motion'), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(
      container.read(settingsProvider).value?.themeMode,
      AppThemeMode.light,
    );
  });
}
