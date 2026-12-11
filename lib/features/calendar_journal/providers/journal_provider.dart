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
    await future;
  }

  Future<void> updateEntry(JournalEntry entry) async {
    await _db.updateJournalEntry(entry);
    ref.invalidateSelf();
    ref.invalidate(daysWithEntriesProvider);
    await future;
  }
}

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
