import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/habit_tracker/providers/habit_provider.dart';
import '../../features/todo/providers/todo_provider.dart';
import '../../features/calendar_journal/providers/journal_provider.dart';
import '../../features/zen_mode/providers/focus_history_provider.dart';
import '../../features/zen_mode/providers/focus_stats_provider.dart';
import '../../features/zen_mode/providers/zen_mode_provider.dart';

/// Invalidates all data providers to force a refresh
void invalidateAllProviders(WidgetRef ref) {
  ref.invalidate(habitListProvider);
  ref.invalidate(habitScheduleHistoryProvider);
  ref.invalidate(projectListProvider);
  ref.invalidate(taskListProvider);
  ref.invalidate(journalProvider);
  ref.invalidate(allJournalEntriesProvider);
  ref.invalidate(allJournalDraftsProvider);
  ref.invalidate(daysWithEntriesProvider);
  ref.invalidate(dailyReflectionProvider);
  ref.invalidate(allFocusSessionsProvider);
  ref.invalidate(recentFocusSessionsProvider);
  ref.invalidate(todayTotalFocusStatsProvider);
  ref.invalidate(zenTimerProvider);
}
