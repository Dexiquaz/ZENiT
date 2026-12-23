import '../../../shared/utils/date_utils.dart';
import '../../todo/models/task_model.dart';
import '../../zen_mode/models/focus_session.dart';
import '../models/journal_entry.dart';

class MoodCount {
  final String mood;
  final int count;

  const MoodCount({required this.mood, required this.count});
}

class MoodProductivityStat {
  final String mood;
  final int daysCount;
  final double averageTasksCompleted;
  final double averageFocusMinutes;

  const MoodProductivityStat({
    required this.mood,
    required this.daysCount,
    required this.averageTasksCompleted,
    required this.averageFocusMinutes,
  });
}

class WeeklyMoodBucket {
  final DateTime weekStart;
  final int entryCount;
  final String? topMood;

  const WeeklyMoodBucket({
    required this.weekStart,
    required this.entryCount,
    this.topMood,
  });
}

class MonthlyReflectionReport {
  final int year;
  final int month;
  final int entryCount;
  final int daysJournaled;
  final int reflectionCount;
  final int totalWords;
  final int averageWords;
  final List<MoodCount> topMoods;

  const MonthlyReflectionReport({
    required this.year,
    required this.month,
    required this.entryCount,
    required this.daysJournaled,
    required this.reflectionCount,
    required this.totalWords,
    required this.averageWords,
    required this.topMoods,
  });
}

class JournalInsightsSnapshot {
  final int totalEntries;
  final int daysJournaled;
  final int currentStreak;
  final int longestStreak;
  final List<MoodCount> moodCounts;
  final Map<String, int> heatmapCounts;
  final List<WeeklyMoodBucket> recentWeeks;
  final List<MoodProductivityStat> moodProductivity;
  final int overlappingActivityDays;

  const JournalInsightsSnapshot({
    required this.totalEntries,
    required this.daysJournaled,
    required this.currentStreak,
    required this.longestStreak,
    required this.moodCounts,
    required this.heatmapCounts,
    required this.recentWeeks,
    required this.moodProductivity,
    required this.overlappingActivityDays,
  });
}

/// Computes local, non-medical journal summaries strictly from saved entries.
class JournalInsightsService {
  static int countWords(String text) {
    var count = 0;
    var inWord = false;
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      final isSpace =
          code == 0x20 ||
          code == 0x09 ||
          code == 0x0A ||
          code == 0x0D ||
          code == 0x0C ||
          code == 0x0B ||
          code == 0x00A0;
      if (isSpace) {
        inWord = false;
      } else if (!inWord) {
        inWord = true;
        count++;
      }
    }
    return count;
  }

  static JournalInsightsSnapshot compute({
    required List<JournalEntry> entries,
    required List<Task> tasks,
    required List<FocusSession> focusSessions,
    DateTime? now,
  }) {
    final today = startOfLocalDay(now ?? DateTime.now());
    final entriesByDay = <String, List<JournalEntry>>{};
    final moodMap = <String, int>{};

    for (final entry in entries) {
      final key = localDateKey(entry.timestamp);
      entriesByDay.putIfAbsent(key, () => []).add(entry);
      final mood = entry.mood?.trim();
      if (mood != null && mood.isNotEmpty) {
        moodMap[mood] = (moodMap[mood] ?? 0) + 1;
      }
    }

    final sortedDayKeys = entriesByDay.keys.toList()..sort();
    final daySet = sortedDayKeys.toSet();

    // Current streak: consecutive local days ending today or yesterday.
    var currentStreak = 0;
    var cursor = daySet.contains(localDateKey(today))
        ? today
        : today.subtract(const Duration(days: 1));
    while (daySet.contains(localDateKey(cursor))) {
      currentStreak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Longest streak across all recorded entries.
    var longestStreak = 0;
    var running = 0;
    DateTime? prevDate;
    for (final key in sortedDayKeys) {
      final date = parseLocalDateKey(key);
      if (date == null) continue;
      if (prevDate != null && date.difference(prevDate).inDays == 1) {
        running++;
      } else {
        running = 1;
      }
      if (running > longestStreak) longestStreak = running;
      prevDate = date;
    }

    final moodCounts = moodMap.entries
        .map((e) => MoodCount(mood: e.key, count: e.value))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    // Heatmap for the last 84 local days (12 weeks).
    final heatmapCounts = <String, int>{};
    for (var i = 83; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      final key = localDateKey(day);
      heatmapCounts[key] = entriesByDay[key]?.length ?? 0;
    }

    // Weekly trend buckets for last 8 weeks (Monday-based).
    final startOfCurrentWeek = today.subtract(
      Duration(days: today.weekday - DateTime.monday),
    );
    final recentWeeks = <WeeklyMoodBucket>[];
    for (var w = 7; w >= 0; w--) {
      final weekStart = startOfCurrentWeek.subtract(Duration(days: w * 7));
      final weekMoods = <String, int>{};
      var count = 0;
      for (var d = 0; d < 7; d++) {
        final key = localDateKey(weekStart.add(Duration(days: d)));
        final dayEntries = entriesByDay[key] ?? const [];
        count += dayEntries.length;
        for (final entry in dayEntries) {
          final mood = entry.mood?.trim();
          if (mood != null && mood.isNotEmpty) {
            weekMoods[mood] = (weekMoods[mood] ?? 0) + 1;
          }
        }
      }
      String? topMood;
      if (weekMoods.isNotEmpty) {
        final best = weekMoods.entries.reduce(
          (a, b) => b.value > a.value ? b : a,
        );
        topMood = best.key;
      }
      recentWeeks.add(
        WeeklyMoodBucket(
          weekStart: weekStart,
          entryCount: count,
          topMood: topMood,
        ),
      );
    }

    // Mood & productivity comparison using ONLY days with explicit recorded
    // task completion timestamps or non-cancelled focus cycles.
    final tasksDoneByDay = <String, int>{};
    for (final task in tasks) {
      if (!task.completed || task.completedAt == null) continue;
      final key = localDateKey(task.completedAt!);
      tasksDoneByDay[key] = (tasksDoneByDay[key] ?? 0) + 1;
    }
    final focusSecondsByDay = <String, int>{};
    for (final session in focusSessions) {
      if (session.status == FocusSessionStatus.cancelled &&
          session.completedFocusSessions == 0) {
        continue;
      }
      final seconds =
          session.focusDuration.inSeconds * session.completedFocusSessions;
      if (seconds <= 0) continue;
      final key = localDateKey(session.startedAt);
      focusSecondsByDay[key] = (focusSecondsByDay[key] ?? 0) + seconds;
    }

    final moodDays = <String, List<({int tasks, double focusMinutes})>>{};
    final overlappingDays = <String>{};
    for (final entry in entriesByDay.entries) {
      final key = entry.key;
      final hasActivity =
          tasksDoneByDay.containsKey(key) || focusSecondsByDay.containsKey(key);
      if (!hasActivity) continue;
      final dayMoods = entry.value
          .map((e) => e.mood?.trim())
          .whereType<String>()
          .where((m) => m.isNotEmpty)
          .toSet();
      if (dayMoods.isEmpty) continue;
      overlappingDays.add(key);
      final dayTasks = tasksDoneByDay[key] ?? 0;
      final dayFocusMinutes = (focusSecondsByDay[key] ?? 0) / 60.0;
      for (final mood in dayMoods) {
        moodDays
            .putIfAbsent(mood, () => [])
            .add((tasks: dayTasks, focusMinutes: dayFocusMinutes));
      }
    }

    final moodProductivity = <MoodProductivityStat>[];
    if (overlappingDays.length >= 3) {
      for (final item in moodDays.entries) {
        final samples = item.value;
        final avgTasks =
            samples.fold<int>(0, (sum, s) => sum + s.tasks) / samples.length;
        final avgFocus =
            samples.fold<double>(0, (sum, s) => sum + s.focusMinutes) /
            samples.length;
        moodProductivity.add(
          MoodProductivityStat(
            mood: item.key,
            daysCount: samples.length,
            averageTasksCompleted: avgTasks,
            averageFocusMinutes: avgFocus,
          ),
        );
      }
      moodProductivity.sort((a, b) => b.daysCount.compareTo(a.daysCount));
    }

    return JournalInsightsSnapshot(
      totalEntries: entries.length,
      daysJournaled: entriesByDay.length,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      moodCounts: moodCounts,
      heatmapCounts: heatmapCounts,
      recentWeeks: recentWeeks,
      moodProductivity: moodProductivity,
      overlappingActivityDays: overlappingDays.length,
    );
  }

  static MonthlyReflectionReport buildMonthlyReport({
    required List<JournalEntry> entries,
    required int year,
    required int month,
  }) {
    final matching = entries
        .where((e) => e.timestamp.year == year && e.timestamp.month == month)
        .toList();
    final uniqueDays = matching.map((e) => localDateKey(e.timestamp)).toSet();
    final reflectionCount = matching.where((e) => e.isDailyReflection).length;
    final totalWords = matching.fold<int>(
      0,
      (sum, e) => sum + countWords('${e.title} ${e.content}'),
    );
    final moodMap = <String, int>{};
    for (final entry in matching) {
      final mood = entry.mood?.trim();
      if (mood != null && mood.isNotEmpty) {
        moodMap[mood] = (moodMap[mood] ?? 0) + 1;
      }
    }
    final topMoods = moodMap.entries
        .map((e) => MoodCount(mood: e.key, count: e.value))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    return MonthlyReflectionReport(
      year: year,
      month: month,
      entryCount: matching.length,
      daysJournaled: uniqueDays.length,
      reflectionCount: reflectionCount,
      totalWords: totalWords,
      averageWords: matching.isEmpty ? 0 : (totalWords / matching.length).round(),
      topMoods: topMoods,
    );
  }
}
