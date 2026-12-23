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

final allJournalEntriesProvider = FutureProvider<List<JournalEntry>>((
  ref,
) async {
  return DatabaseHelper().getAllJournalEntries();
});

final allJournalDraftsProvider = FutureProvider<List<JournalDraft>>((
  ref,
) async {
  return DatabaseHelper().getAllJournalDrafts();
});

class JournalNotifier extends AsyncNotifier<List<JournalEntry>> {
  final _db = DatabaseHelper();
  @override
  Future<List<JournalEntry>> build() async {
    final date = ref.watch(selectedDateProvider);
    return _db.getJournalEntriesForDate(date);
  }

  void _invalidateDerived() {
    ref.invalidateSelf();
    ref.invalidate(allJournalEntriesProvider);
    ref.invalidate(allJournalDraftsProvider);
    ref.invalidate(daysWithEntriesProvider);
    ref.invalidate(dailyReflectionProvider);
  }

  Future<int> addEntry(
    String title,
    String content, {
    String? mood,
    DateTime? dateOverride,
    String? draftKeyToClear,
  }) async {
    final DateTime date = dateOverride ?? ref.read(selectedDateProvider);
    final now = DateTime.now();
    final timestamp = DateTime(
      date.year,
      date.month,
      date.day,
      now.hour,
      now.minute,
      now.second,
    );
    final id = await _db.insertJournalEntry(
      JournalEntry(
        timestamp: timestamp,
        title: title,
        content: content,
        mood: mood,
      ),
    );
    if (draftKeyToClear != null) {
      await _db.deleteJournalDraft(draftKeyToClear);
    }
    _invalidateDerived();
    await future;
    return id;
  }

  Future<void> deleteEntry(int id) async {
    await _db.deleteJournalEntry(id);
    _invalidateDerived();
    await future;
  }

  Future<void> updateEntry(
    JournalEntry entry, {
    String? draftKeyToClear,
  }) async {
    final updated = entry.copyWith(updatedAt: DateTime.now());
    await _db.updateJournalEntry(updated);
    if (draftKeyToClear != null) {
      await _db.deleteJournalDraft(draftKeyToClear);
    }
    _invalidateDerived();
    await future;
  }

  Future<void> saveDraft(JournalDraft draft) async {
    if (draft.isEmpty) {
      await _db.deleteJournalDraft(draft.draftKey);
    } else {
      await _db.saveJournalDraft(draft);
    }
    ref.invalidate(allJournalDraftsProvider);
  }

  Future<JournalDraft?> loadDraft(String draftKey) {
    return _db.getJournalDraft(draftKey);
  }

  Future<void> deleteDraft(String draftKey) async {
    await _db.deleteJournalDraft(draftKey);
    ref.invalidate(allJournalDraftsProvider);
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
    _invalidateDerived();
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
