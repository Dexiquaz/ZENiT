import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/journal_entry.dart';
import '../../../core/utils/database_helper.dart';

final journalProvider =
    AsyncNotifierProvider<JournalNotifier, List<JournalEntry>>(
      JournalNotifier.new,
    );

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(
  SelectedDateNotifier.new,
);

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();
  void select(DateTime date) => state = date;
}

class JournalNotifier extends AsyncNotifier<List<JournalEntry>> {
  final _db = DatabaseHelper();
  @override
  Future<List<JournalEntry>> build() async {
    final date = ref.watch(selectedDateProvider);
    return _db.getJournalEntriesForDate(date);
  }

  Future<void> addEntry(String title, String content, {String? mood}) async {
    final date = ref.read(selectedDateProvider);
    final timestamp = DateTime(
      date.year,
      date.month,
      date.day,
      DateTime.now().hour,
      DateTime.now().minute,
    );
    await _db.insertJournalEntry(
      JournalEntry(
        timestamp: timestamp,
        title: title,
        content: content,
        mood: mood,
      ),
    );
    ref.invalidateSelf();
    ref.invalidate(daysWithEntriesProvider);
    await future;
  }

  Future<void> deleteEntry(int id) async {
    await _db.deleteJournalEntry(id);
    ref.invalidateSelf();
    ref.invalidate(daysWithEntriesProvider);
    ref.invalidate(dailyReflectionProvider);
    await future;
  }

  Future<void> updateEntry(JournalEntry entry) async {
    final updated = entry.copyWith(updatedAt: DateTime.now());
    await _db.updateJournalEntry(updated);
    ref.invalidateSelf();
    ref.invalidate(daysWithEntriesProvider);
    if (updated.reflectionDate != null) {
      ref.invalidate(dailyReflectionProvider(updated.reflectionDate!));
    }
    await future;
  }

  Future<JournalEntry> saveDailyReflection({
    required String reflectionDate,
    required String content,
    String title = 'Daily reflection',
    String? mood,
    Map<String, dynamic>? reflectionSnapshot,
  }) async {
    final saved = await _db.saveDailyReflection(
      reflectionDate: reflectionDate,
      title: title,
      content: content,
      mood: mood,
      reflectionSnapshot: reflectionSnapshot,
    );
    await _db.deleteJournalDraft(JournalDraft.reflectionKey(reflectionDate));
    ref.invalidateSelf();
    ref.invalidate(daysWithEntriesProvider);
    ref.invalidate(dailyReflectionProvider(reflectionDate));
    await future;
    return saved;
  }
}

final dailyReflectionProvider = FutureProvider.family<JournalEntry?, String>((
  ref,
  reflectionDate,
) async {
  return DatabaseHelper().getDailyReflection(reflectionDate);
});

// Provider for getting days with journal entries in a month
final daysWithEntriesProvider = FutureProvider.family<Set<int>, DateTime>((
  ref,
  monthDate,
) async {
  final db = DatabaseHelper();
  final entries = await db.getJournalEntriesForMonth(
    monthDate.year,
    monthDate.month,
  );
  // Extract unique days from entries
  return entries.map((e) => e.timestamp.day).toSet();
});
