import '../../../shared/utils/date_utils.dart';
import '../../habit_tracker/models/habit.dart';
import '../../todo/models/task_model.dart';
import '../../zen_mode/models/focus_session.dart';

enum ReviewTimeOfDay { morning, afternoon, evening }

enum ReviewPeriod {
  yesterday,
  last7Days,
  last30Days;

  String get label => switch (this) {
    ReviewPeriod.yesterday => 'Yesterday',
    ReviewPeriod.last7Days => '7 days',
    ReviewPeriod.last30Days => '30 days',
  };

  int get dayCount => switch (this) {
    ReviewPeriod.yesterday => 1,
    ReviewPeriod.last7Days => 7,
    ReviewPeriod.last30Days => 30,
  };
}

class MetricComparison {
  final int currentValue;
  final int? baselineValue;
  final int? totalScheduled;
  final String? unavailableReason;
  final bool isPartialDay;

  const MetricComparison({
    required this.currentValue,
    this.baselineValue,
    this.totalScheduled,
    this.unavailableReason,
    this.isPartialDay = false,
  });

  bool get hasComparison => baselineValue != null;
  int? get delta =>
      baselineValue == null ? null : currentValue - baselineValue!;
}

class DailyReviewHighlight {
  final String title;
  final String detail;

  const DailyReviewHighlight({required this.title, required this.detail});
}

class DailyReviewData {
  final DateTime referenceNow;
  final String dateKey;
  final ReviewTimeOfDay timeOfDay;
  final ReviewPeriod selectedPeriod;
  final String periodLabel;
  final bool isPartialDay;
  final int tasksCompletedToday;
  final int tasksDueTodayCount;
  final int legacyCompletedWithoutTimestampCount;
  final int habitsCompletedToday;
  final int habitsScheduledToday;
  final int focusMinutesToday;
  final MetricComparison taskComparison;
  final MetricComparison habitComparison;
  final MetricComparison focusComparison;
  final bool hasSufficientComparisonHistory;
  final String? comparisonNote;
  final String? personalizedInsight;
  final List<DailyReviewHighlight> highlights;
  final List<Task> overdueTasks;
  final List<Task> dueTodayTasks;

  const DailyReviewData({
    required this.referenceNow,
    required this.dateKey,
    required this.timeOfDay,
    required this.selectedPeriod,
    required this.periodLabel,
    required this.isPartialDay,
    required this.tasksCompletedToday,
    required this.tasksDueTodayCount,
    required this.legacyCompletedWithoutTimestampCount,
    required this.habitsCompletedToday,
    required this.habitsScheduledToday,
    required this.focusMinutesToday,
    required this.taskComparison,
    required this.habitComparison,
    required this.focusComparison,
    required this.hasSufficientComparisonHistory,
    this.comparisonNote,
    this.personalizedInsight,
    required this.highlights,
    required this.overdueTasks,
    required this.dueTodayTasks,
  });

  Map<String, dynamic> toSnapshotMap() => {
    'dateKey': dateKey,
    'tasksCompleted': tasksCompletedToday,
    'habitsCompleted': habitsCompletedToday,
    'habitsScheduled': habitsScheduledToday,
    'focusMinutes': focusMinutesToday,
    'overdueCount': overdueTasks.length,
    'dueTodayCount': dueTodayTasks.length,
  };
}

/// Builds Daily Review metrics strictly from recorded timestamps and schedule
/// history without inventing historical values or counting the full task list.
class DailyReviewService {
  static ReviewTimeOfDay classifyTimeOfDay(DateTime now) {
    if (now.hour < 12) return ReviewTimeOfDay.morning;
    if (now.hour < 17) return ReviewTimeOfDay.afternoon;
    return ReviewTimeOfDay.evening;
  }

  static DailyReviewData build({
    required DateTime now,
    required List<Task> tasks,
    required List<Habit> habits,
    required List<HabitScheduleChange> scheduleHistory,
    required List<FocusSession> focusSessions,
    required ReviewPeriod period,
    required bool isPro,
  }) {
    final effectivePeriod = isPro ? period : ReviewPeriod.yesterday;
    final todayStart = startOfLocalDay(now);
    final tomorrowStart = endOfLocalDayExclusive(now);
    final elapsedToday = now.difference(todayStart);
    final isPartialDay = elapsedToday < const Duration(hours: 23, minutes: 55);
    final todayKey = localDateKey(now);
    final timeOfDay = classifyTimeOfDay(now);

    final historyByHabit = <int, List<HabitScheduleChange>>{};
    for (final change in scheduleHistory) {
      historyByHabit.putIfAbsent(change.habitId, () => []).add(change);
    }
    for (final list in historyByHabit.values) {
      list.sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    }

    // 1. Tasks completed today (ONLY tasks with explicit completedAt timestamp).
    var tasksCompletedToday = 0;
    var legacyCompletedNoTimestamp = 0;
    var overdueCompletedToday = 0;
    final taskCompletedDates = <String>{};
    for (final task in tasks) {
      if (task.completed) {
        if (task.completedAt == null) {
          legacyCompletedNoTimestamp++;
          continue;
        }
        final completedAt = task.completedAt!;
        taskCompletedDates.add(localDateKey(completedAt));
        if (!completedAt.isBefore(todayStart) &&
            completedAt.isBefore(tomorrowStart)) {
          tasksCompletedToday++;
          if (task.dueDate != null &&
              startOfLocalDay(task.dueDate!).isBefore(todayStart)) {
            overdueCompletedToday++;
          }
        }
      }
    }

    // Separate due-today and overdue active tasks (Unfinished business).
    final overdueTasks = <Task>[];
    final dueTodayTasks = <Task>[];
    var tasksDueTodayCount = 0;
    for (final task in tasks) {
      if (task.dueDate == null) continue;
      final dueDay = startOfLocalDay(task.dueDate!);
      if (isSameDay(dueDay, todayStart)) {
        tasksDueTodayCount++;
      }
      if (task.completed) continue;
      if (dueDay.isBefore(todayStart)) {
        overdueTasks.add(task);
      } else if (isSameDay(dueDay, todayStart)) {
        dueTodayTasks.add(task);
      }
    }
    overdueTasks.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    dueTodayTasks.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    // 2. Habits scheduled and completed today.
    var habitsScheduledToday = 0;
    var habitsCompletedToday = 0;
    for (final habit in habits) {
      if (startOfLocalDay(habit.createdAt).isAfter(todayStart)) continue;
      final scheduled = isHabitScheduledOn(
        habit: habit,
        day: todayStart,
        history: historyByHabit[habit.id] ?? const [],
        allowCurrentFallback: true,
      );
      if (scheduled == true) habitsScheduledToday++;
      if (habit.completionDates.any((d) => isSameDay(d, todayStart))) {
        habitsCompletedToday++;
      }
    }

    // 3. Focus time today (non-cancelled or with completed cycles).
    final todayFocusSeconds = _focusSecondsInWindow(
      focusSessions,
      startInclusive: todayStart,
      endExclusive: now.isAfter(todayStart) ? now.add(const Duration(seconds: 1)) : tomorrowStart,
    );
    final focusMinutesToday = todayFocusSeconds ~/ 60;

    // 4. Period comparison using equivalent elapsed periods where supported.
    final elapsedTimeLabel =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final periodDays = effectivePeriod.dayCount;
    final hasAnyPastTaskHistory = taskCompletedDates.any(
      (key) => key.compareTo(todayKey) < 0,
    );
    final pastDaysWithTaskHistory = <String>{
      for (final key in taskCompletedDates)
        if (_isWithinPastDays(key, todayStart, periodDays)) key,
    };

    final pastFocusDays = <String>{};
    for (final session in focusSessions) {
      if (session.status == FocusSessionStatus.cancelled &&
          session.completedFocusSessions == 0) {
        continue;
      }
      final dayKey = localDateKey(session.startedAt);
      if (_isWithinPastDays(dayKey, todayStart, periodDays)) {
        pastFocusDays.add(dayKey);
      }
    }

    // Check which habits have real schedule history on past dates.
    final pastHabitHistoryAvailable = habits.any(
      (habit) => (historyByHabit[habit.id] ?? const []).any(
        (c) => startOfLocalDay(c.effectiveFrom).isBefore(todayStart),
      ),
    );

    MetricComparison taskComparison;
    MetricComparison habitComparison;
    MetricComparison focusComparison;
    String periodLabel;
    String? comparisonNote;

    if (effectivePeriod == ReviewPeriod.yesterday) {
      final yesterdayStart = todayStart.subtract(const Duration(days: 1));
      final yesterdayCutoff = isPartialDay
          ? yesterdayStart.add(elapsedToday)
          : todayStart;
      periodLabel = isPartialDay
          ? 'Compared to yesterday by $elapsedTimeLabel'
          : 'Compared to yesterday';

      if (hasAnyPastTaskHistory) {
        final yTasks = tasks.where((t) {
          if (!t.completed || t.completedAt == null) return false;
          final c = t.completedAt!;
          return !c.isBefore(yesterdayStart) && c.isBefore(yesterdayCutoff);
        }).length;
        taskComparison = MetricComparison(
          currentValue: tasksCompletedToday,
          baselineValue: yTasks,
          isPartialDay: isPartialDay,
        );
      } else {
        taskComparison = MetricComparison(
          currentValue: tasksCompletedToday,
          unavailableReason: 'Available after a second day of task completions',
        );
      }

      if (pastHabitHistoryAvailable) {
        var yCompleted = 0;
        var yScheduled = 0;
        for (final habit in habits) {
          final scheduled = isHabitScheduledOn(
            habit: habit,
            day: yesterdayStart,
            history: historyByHabit[habit.id] ?? const [],
            allowCurrentFallback: false,
          );
          if (scheduled == true) yScheduled++;
          if (habit.completionDates.any((d) => isSameDay(d, yesterdayStart))) {
            yCompleted++;
          }
        }
        habitComparison = MetricComparison(
          currentValue: habitsCompletedToday,
          baselineValue: yCompleted,
          totalScheduled: habitsScheduledToday > 0 ? habitsScheduledToday : null,
          unavailableReason: yScheduled == 0 ? null : null,
        );
      } else {
        habitComparison = MetricComparison(
          currentValue: habitsCompletedToday,
          totalScheduled: habitsScheduledToday > 0 ? habitsScheduledToday : null,
          unavailableReason:
              'Schedule history begins from new or updated habits onward',
        );
      }

      if (pastFocusDays.isNotEmpty) {
        final yFocus = _focusSecondsInWindow(
          focusSessions,
          startInclusive: yesterdayStart,
          endExclusive: yesterdayCutoff,
        ) ~/ 60;
        focusComparison = MetricComparison(
          currentValue: focusMinutesToday,
          baselineValue: yFocus,
          isPartialDay: isPartialDay,
        );
      } else {
        focusComparison = MetricComparison(
          currentValue: focusMinutesToday,
          unavailableReason: 'No focus sessions recorded yesterday',
        );
      }
    } else {
      periodLabel = 'Daily average over previous ${effectivePeriod.label}';
      final recordedDaysCount = <String>{
        ...pastDaysWithTaskHistory,
        ...pastFocusDays,
      }.length;

      if (pastDaysWithTaskHistory.length >= 2) {
        final windowStart = todayStart.subtract(Duration(days: periodDays));
        final total = tasks.where((t) {
          if (!t.completed || t.completedAt == null) return false;
          final c = t.completedAt!;
          return !c.isBefore(windowStart) && c.isBefore(todayStart);
        }).length;
        taskComparison = MetricComparison(
          currentValue: tasksCompletedToday,
          baselineValue: (total / pastDaysWithTaskHistory.length).round(),
        );
      } else {
        taskComparison = MetricComparison(
          currentValue: tasksCompletedToday,
          unavailableReason: 'Needs at least 2 recorded days in this period',
        );
      }

      if (pastHabitHistoryAvailable) {
        final windowStart = todayStart.subtract(Duration(days: periodDays));
        var trackedDays = 0;
        var totalCompleted = 0;
        for (var i = 1; i <= periodDays; i++) {
          final day = todayStart.subtract(Duration(days: i));
          final anyTracked = habits.any(
            (h) => (historyByHabit[h.id] ?? const []).any(
              (c) => startOfLocalDay(c.effectiveFrom).isBefore(
                endOfLocalDayExclusive(day),
              ),
            ),
          );
          if (!anyTracked) continue;
          trackedDays++;
          totalCompleted += habits
              .where((h) => h.completionDates.any((d) => isSameDay(d, day)))
              .length;
        }
        habitComparison = trackedDays >= 2
            ? MetricComparison(
                currentValue: habitsCompletedToday,
                baselineValue: (totalCompleted / trackedDays).round(),
                totalScheduled: habitsScheduledToday > 0
                    ? habitsScheduledToday
                    : null,
              )
            : MetricComparison(
                currentValue: habitsCompletedToday,
                totalScheduled: habitsScheduledToday > 0
                    ? habitsScheduledToday
                    : null,
                unavailableReason: 'Needs at least 2 days of schedule history',
              );
        if (windowStart.isBefore(todayStart) && trackedDays < periodDays) {
          comparisonNote =
              'Based on $trackedDays recorded day${trackedDays == 1 ? '' : 's'} in this window.';
        }
      } else {
        habitComparison = MetricComparison(
          currentValue: habitsCompletedToday,
          totalScheduled: habitsScheduledToday > 0 ? habitsScheduledToday : null,
          unavailableReason: 'Needs recorded habit schedule history',
        );
      }

      if (pastFocusDays.length >= 2) {
        final windowStart = todayStart.subtract(Duration(days: periodDays));
        final totalMinutes = _focusSecondsInWindow(
          focusSessions,
          startInclusive: windowStart,
          endExclusive: todayStart,
        ) ~/ 60;
        focusComparison = MetricComparison(
          currentValue: focusMinutesToday,
          baselineValue: (totalMinutes / pastFocusDays.length).round(),
        );
        comparisonNote ??=
            'Based on $recordedDaysCount recorded day${recordedDaysCount == 1 ? '' : 's'} in this window.';
      } else {
        focusComparison = MetricComparison(
          currentValue: focusMinutesToday,
          unavailableReason: 'Needs at least 2 recorded days in this period',
        );
      }
    }

    final hasSufficientHistory =
        taskComparison.hasComparison ||
        habitComparison.hasComparison ||
        focusComparison.hasComparison;

    if (!hasSufficientHistory) {
      comparisonNote =
          'Comparisons appear once activity is recorded across more than one day.';
    }

    // 5. Earned highlights (never repeat raw totals).
    final highlights = <DailyReviewHighlight>[];
    for (final habit in habits) {
      final streak = habitStreakEndingOn(habit, todayStart);
      if (const {3, 7, 14, 21, 30, 50, 100}.contains(streak)) {
        highlights.add(
          DailyReviewHighlight(
            title: '$streak-day streak',
            detail: habit.title,
          ),
        );
      }
    }
    if (overdueCompletedToday > 0) {
      highlights.add(
        DailyReviewHighlight(
          title: overdueCompletedToday == 1
              ? 'Cleared an overdue task'
              : 'Cleared $overdueCompletedToday overdue tasks',
          detail: 'Marked complete today.',
        ),
      );
    }
    final longestTodaySessionMinutes = focusSessions
        .where(
          (s) =>
              !(s.status == FocusSessionStatus.cancelled &&
                  s.completedFocusSessions == 0) &&
              !s.startedAt.isBefore(todayStart) &&
              s.startedAt.isBefore(tomorrowStart),
        )
        .fold<int>(0, (best, s) {
          final mins =
              (s.focusDuration.inSeconds * s.completedFocusSessions) ~/ 60;
          return mins > best ? mins : best;
        });
    if (longestTodaySessionMinutes >= 45) {
      highlights.add(
        DailyReviewHighlight(
          title: 'Deep focus session',
          detail: '$longestTodaySessionMinutes min logged in a single session.',
        ),
      );
    }

    // 6. Personalized insight (suppressed if empty/quiet day with no history).
    final insight = _buildInsight(
      isPro: isPro,
      timeOfDay: timeOfDay,
      tasksCompletedToday: tasksCompletedToday,
      overdueCompletedToday: overdueCompletedToday,
      habitsCompletedToday: habitsCompletedToday,
      habitsScheduledToday: habitsScheduledToday,
      focusMinutesToday: focusMinutesToday,
      overdueCount: overdueTasks.length,
      focusSessions: focusSessions,
      todayStart: todayStart,
    );

    return DailyReviewData(
      referenceNow: now,
      dateKey: todayKey,
      timeOfDay: timeOfDay,
      selectedPeriod: effectivePeriod,
      periodLabel: periodLabel,
      isPartialDay: isPartialDay,
      tasksCompletedToday: tasksCompletedToday,
      tasksDueTodayCount: tasksDueTodayCount,
      legacyCompletedWithoutTimestampCount: legacyCompletedNoTimestamp,
      habitsCompletedToday: habitsCompletedToday,
      habitsScheduledToday: habitsScheduledToday,
      focusMinutesToday: focusMinutesToday,
      taskComparison: taskComparison,
      habitComparison: habitComparison,
      focusComparison: focusComparison,
      hasSufficientComparisonHistory: hasSufficientHistory,
      comparisonNote: comparisonNote,
      personalizedInsight: insight,
      highlights: highlights,
      overdueTasks: overdueTasks,
      dueTodayTasks: dueTodayTasks,
    );
  }

  /// Returns `true`/`false` if schedule is known for [day], or `null` when
  /// past schedule history is unavailable (pre-v10 habit with no history row).
  static bool? isHabitScheduledOn({
    required Habit habit,
    required DateTime day,
    required List<HabitScheduleChange> history,
    required bool allowCurrentFallback,
  }) {
    final dayStart = startOfLocalDay(day);
    final dayEnd = endOfLocalDayExclusive(day);

    HabitScheduleChange? effective;
    for (final change in history) {
      if (change.effectiveFrom.isBefore(dayEnd)) {
        effective = change;
      }
    }

    if (effective != null) {
      return _matchesSchedule(
        recurrence: effective.recurrence,
        weekday: effective.reminderWeekday,
        dayOfMonth: effective.reminderDayOfMonth,
        day: dayStart,
      );
    }

    if (!allowCurrentFallback) return null;
    return _matchesSchedule(
      recurrence: habit.recurrence,
      weekday: habit.reminderWeekday,
      dayOfMonth: habit.reminderDayOfMonth,
      day: dayStart,
    );
  }

  static bool _matchesSchedule({
    required HabitRecurrence recurrence,
    required int? weekday,
    required int? dayOfMonth,
    required DateTime day,
  }) {
    switch (recurrence) {
      case HabitRecurrence.daily:
        return true;
      case HabitRecurrence.weekly:
        return weekday == null || weekday == day.weekday;
      case HabitRecurrence.monthly:
        if (dayOfMonth == null) return true;
        final daysInMonth = DateTime(day.year, day.month + 1, 0).day;
        final effectiveDay = dayOfMonth > daysInMonth ? daysInMonth : dayOfMonth;
        return day.day == effectiveDay;
    }
  }

  static int habitStreakEndingOn(Habit habit, DateTime day) {
    final completedDays = habit.completionDates.map(localDateKey).toSet();
    final target = startOfLocalDay(day);
    if (!completedDays.contains(localDateKey(target))) return 0;
    var streak = 0;
    var cursor = target;
    while (completedDays.contains(localDateKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  static int _focusSecondsInWindow(
    List<FocusSession> sessions, {
    required DateTime startInclusive,
    required DateTime endExclusive,
  }) {
    var total = 0;
    for (final session in sessions) {
      if (session.status == FocusSessionStatus.cancelled &&
          session.completedFocusSessions == 0) {
        continue;
      }
      if (session.startedAt.isBefore(startInclusive) ||
          !session.startedAt.isBefore(endExclusive)) {
        continue;
      }
      total += session.focusDuration.inSeconds * session.completedFocusSessions;
    }
    return total;
  }

  static bool _isWithinPastDays(
    String dateKey,
    DateTime todayStart,
    int dayCount,
  ) {
    final date = parseLocalDateKey(dateKey);
    if (date == null) return false;
    final windowStart = todayStart.subtract(Duration(days: dayCount));
    return !date.isBefore(windowStart) && date.isBefore(todayStart);
  }

  static String? _buildInsight({
    required bool isPro,
    required ReviewTimeOfDay timeOfDay,
    required int tasksCompletedToday,
    required int overdueCompletedToday,
    required int habitsCompletedToday,
    required int habitsScheduledToday,
    required int focusMinutesToday,
    required int overdueCount,
    required List<FocusSession> focusSessions,
    required DateTime todayStart,
  }) {
    if (isPro) {
      final weekdayMinutes = <int, int>{};
      final recordedDays = <String>{};
      final windowStart = todayStart.subtract(const Duration(days: 30));
      for (final s in focusSessions) {
        if (s.status == FocusSessionStatus.cancelled &&
            s.completedFocusSessions == 0) {
          continue;
        }
        if (s.startedAt.isBefore(windowStart) ||
            !s.startedAt.isBefore(todayStart)) {
          continue;
        }
        final mins = (s.focusDuration.inSeconds * s.completedFocusSessions) ~/ 60;
        if (mins <= 0) continue;
        weekdayMinutes[s.startedAt.weekday] =
            (weekdayMinutes[s.startedAt.weekday] ?? 0) + mins;
        recordedDays.add(localDateKey(s.startedAt));
      }
      if (recordedDays.length >= 3 && weekdayMinutes.isNotEmpty) {
        final best = weekdayMinutes.entries.reduce(
          (a, b) => b.value > a.value ? b : a,
        );
        const names = [
          'Mondays',
          'Tuesdays',
          'Wednesdays',
          'Thursdays',
          'Fridays',
          'Saturdays',
          'Sundays',
        ];
        return 'Over the last 30 days, most of your recorded focus happened on ${names[best.key - 1]} (${best.value}m total).';
      }
    }

    if (tasksCompletedToday == 0 &&
        habitsCompletedToday == 0 &&
        focusMinutesToday == 0) {
      return overdueCount > 0 && timeOfDay == ReviewTimeOfDay.morning
          ? 'You have $overdueCount overdue task${overdueCount == 1 ? '' : 's'} waiting to review when you are ready.'
          : null;
    }

    if (overdueCompletedToday > 0) {
      return 'Clearing overdue work earlier reduces tomorrow’s carry-over.';
    }
    if (habitsScheduledToday > 0 &&
        habitsCompletedToday >= habitsScheduledToday) {
      return 'All habits scheduled for today are checked off.';
    }
    if (focusMinutesToday >= 50) {
      return 'You logged $focusMinutesToday minutes of focused time so far today.';
    }
    if (tasksCompletedToday > 0) {
      return 'You completed $tasksCompletedToday task${tasksCompletedToday == 1 ? '' : 's'} today.';
    }
    return null;
  }
}

