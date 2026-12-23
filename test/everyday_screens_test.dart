import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';
import 'package:zenit/core/theme/app_theme.dart';
import 'package:zenit/features/habit_tracker/models/habit.dart';
import 'package:zenit/features/habit_tracker/providers/habit_provider.dart';
import 'package:zenit/features/habit_tracker/views/habit_tracker_view.dart';
import 'package:zenit/features/todo/models/task_model.dart';
import 'package:zenit/features/todo/providers/todo_provider.dart';
import 'package:zenit/features/todo/views/todo_view.dart';
import 'package:zenit/features/zen_mode/providers/focus_stats_provider.dart';
import 'package:zenit/features/more/views/more_view.dart';
import 'package:zenit/shared/widgets/item_actions.dart';

class _Access extends ProAccessNotifier {
  @override
  Future<bool> build() async => true;
}

class _Projects extends ProjectNotifier {
  @override
  Future<List<Project>> build() async => [];
}

class _Habits extends HabitNotifier {
  int? deleted;
  bool toggled = false;
  @override
  Future<List<Habit>> build() async => [
    Habit(id: 1, title: 'Read daily', createdAt: DateTime.now()),
  ];
  @override
  Future<void> deleteHabit(int id) async {
    deleted = id;
  }

  @override
  Future<void> toggleHabitCompletion(Habit habit, DateTime date) async {
    toggled = true;
  }
}

class _Tasks extends TaskNotifier {
  int? deleted;
  bool toggled = false;
  @override
  Future<List<Task>> build() async => [
    Task(
      id: 2,
      title: 'Read daily',
      createdAt: DateTime.now(),
      dueDate: DateTime.now(),
      reminderAt: DateTime.now(),
    ),
  ];
  @override
  Future<void> deleteTask(int id) async {
    deleted = id;
  }

  @override
  Future<void> toggleTask(Task task) async {
    toggled = true;
  }
}

void main() {
  testWidgets('More keeps settings and membership without a review shortcut', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [proAccessProvider.overrideWith(_Access.new)],
        child: MaterialApp(home: MoreView()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Daily review'), findsNothing);
    expect(find.text('Settings & backup'), findsNothing);
    expect(find.text('Currency symbol'), findsNothing);
    expect(find.text('ZENiT Pro'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Data & privacy'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('About'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('About'), findsOneWidget);
  });
  for (final name in ['habit', 'task']) {
    testWidgets(
      '$name card supports accessible actions, keyboard and confirmed deletion',
      (tester) async {
        final habit = name == 'habit';
        final habits = _Habits();
        final tasks = _Tasks();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(340, 720);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              proAccessProvider.overrideWith(_Access.new),
              habitListProvider.overrideWith(() => habits),
              taskListProvider.overrideWith(() => tasks),
              projectListProvider.overrideWith(_Projects.new),
              taskFocusStatsProvider(2).overrideWith(
                (ref) async =>
                    const TaskFocusStats(todayMinutes: 0, weekCycles: 0),
              ),
            ],
            child: MaterialApp(
              theme: habit ? AppTheme.premiumLight : AppTheme.premiumDark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
              home: habit ? const HabitTrackerView() : const TodoView(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = find.text('Read daily');
        expect(find.text('Efficiency'), findsNothing);
        if (habit) expect(find.text('Completed today'), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
        final semantics = tester.getSemantics(find.byType(ItemActionSurface));
        expect(
          semantics.getSemanticsData().customSemanticsActionIds,
          hasLength(2),
        );
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
        expect(habit ? habits.toggled : tasks.toggled, isTrue);
        Future<void> tap(String label) async {
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }

        Future<void> openActions() async {
          await tester.longPress(title);
          await tester.pumpAndSettle();
          expect(find.text('Edit $name'), findsOneWidget);
        }

        Future<void> checkForm(String save) async {
          await tester.tap(find.byType(TextField).first);
          tester.view.viewInsets = const FakeViewPadding(bottom: 340);
          await tester.pumpAndSettle();
          expect(find.text(save).hitTestable(), findsOneWidget);
          expect(find.text('Cancel').hitTestable(), findsOneWidget);
          await tap('Cancel');
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        }

        await tap(habit ? 'New habit' : 'Add task');
        await checkForm('Create');
        await openActions();
        await tap('Edit $name');
        await checkForm(habit ? 'Save changes' : 'Save');
        if (!habit) {
          await tap('Read daily');
          await checkForm('Save');
        }
        await openActions();
        await tap('Delete $name');
        await tap('Cancel');
        expect(habit ? habits.deleted : tasks.deleted, isNull);
        await openActions();
        await tap('Delete $name');
        await tap('Delete');
        expect(habit ? habits.deleted : tasks.deleted, habit ? 1 : 2);
      },
    );
  }
}
