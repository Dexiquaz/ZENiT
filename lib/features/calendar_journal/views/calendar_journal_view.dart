import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/utils/date_utils.dart';
import '../../../shared/widgets/item_actions.dart';
import '../../../shared/widgets/module_bottom_action.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../../todo/providers/todo_provider.dart';
import '../../zen_mode/providers/focus_history_provider.dart';
import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import '../services/journal_lock_service.dart';
import '../widgets/journal_editor_view.dart';
import '../widgets/journal_entry_reader_view.dart';
import '../widgets/journal_insights_sheet.dart';
import '../widgets/journal_lock_gate.dart';

class CalendarJournalView extends ConsumerStatefulWidget {
  const CalendarJournalView({super.key});

  @override
  ConsumerState<CalendarJournalView> createState() =>
      _CalendarJournalViewState();
}

class _CalendarJournalViewState extends ConsumerState<CalendarJournalView> {
  final _searchController = TextEditingController();
  late DateTime _focusedDay;
  late DateTime _selectedDay;
  bool _monthExpanded = false;
  bool _filterToSelectedDay = false;
  String _searchQuery = '';
  String? _moodFilter;
  DateTimeRange? _dateRangeFilter;

  @override
  void initState() {
    super.initState();
    final now = startOfLocalDay(DateTime.now());
    _focusedDay = now;
    _selectedDay = now;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _moodFilter != null ||
      _dateRangeFilter != null ||
      _filterToSelectedDay;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _moodFilter = null;
      _dateRangeFilter = null;
      _filterToSelectedDay = false;
    });
  }

  void _jumpToToday() {
    final today = startOfLocalDay(DateTime.now());
    setState(() {
      _focusedDay = today;
      _selectedDay = today;
      _filterToSelectedDay = false;
    });
    ref.read(selectedDateProvider.notifier).select(today);
  }

  void _selectDay(DateTime date) {
    final normalized = startOfLocalDay(date);
    setState(() {
      _selectedDay = normalized;
      _focusedDay = normalized;
      _filterToSelectedDay = true;
    });
    ref.read(selectedDateProvider.notifier).select(normalized);
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _dateRangeFilter,
    );
    if (picked != null && mounted) {
      setState(() {
        _dateRangeFilter = picked;
        _filterToSelectedDay = false;
      });
    }
  }

  Future<void> _openEditor({
    JournalEntry? entry,
    DateTime? targetDate,
    String? reflectionDate,
  }) async {
    await JournalEditorView.open(
      context,
      targetDate: targetDate ?? _selectedDay,
      existingEntry: entry,
      reflectionDate: reflectionDate,
    );
  }

  Future<void> _openDraft(JournalDraft draft) async {
    JournalEntry? existing;
    if (draft.entryId != null) {
      final all = ref.read(allJournalEntriesProvider).value ?? const [];
      for (final entry in all) {
        if (entry.id == draft.entryId) {
          existing = entry;
          break;
        }
      }
    }
    final isReflection = draft.draftKey.startsWith('reflection:');
    final reflectionDate = isReflection
        ? draft.draftKey.substring('reflection:'.length)
        : null;
    final date =
        parseLocalDateKey(draft.targetDate) ??
        existing?.timestamp ??
        _selectedDay;
    await _openEditor(
      entry: existing,
      targetDate: date,
      reflectionDate: existing == null ? reflectionDate : null,
    );
  }

  List<JournalEntry> _applyFilters(List<JournalEntry> entries) {
    final query = _searchQuery.trim().toLowerCase();
    return entries.where((entry) {
      if (_filterToSelectedDay && !isSameDay(entry.timestamp, _selectedDay)) {
        return false;
      }
      if (_dateRangeFilter != null) {
        final day = startOfLocalDay(entry.timestamp);
        final start = startOfLocalDay(_dateRangeFilter!.start);
        final end = startOfLocalDay(_dateRangeFilter!.end);
        if (day.isBefore(start) || day.isAfter(end)) return false;
      }
      if (_moodFilter != null && entry.mood != _moodFilter) {
        return false;
      }
      if (query.isNotEmpty) {
        final title = entry.title.toLowerCase();
        final content = entry.content.toLowerCase();
        if (!title.contains(query) && !content.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value;
    final lockState = ref.watch(journalLockProvider);
    final lockEnabled = settings?.journalLockEnabled ?? false;
    final hidePreviews = settings?.journalHidePreviews ?? false;

    if (lockEnabled && !lockState.isUnlocked) {
      return Scaffold(
        body: JournalLockGate(
          onUnlocked: () => ref.invalidate(allJournalEntriesProvider),
        ),
      );
    }

    final allEntriesAsync = ref.watch(allJournalEntriesProvider);
    final draftsAsync = ref.watch(allJournalDraftsProvider);
    final daysWithEntriesAsync = ref.watch(
      daysWithEntriesProvider(DateTime(_focusedDay.year, _focusedDay.month)),
    );
    final daysWithEntries = daysWithEntriesAsync.value ?? const <int>{};
    final allEntries = allEntriesAsync.value ?? const <JournalEntry>[];
    final availableMoods = allEntries
        .map((e) => e.mood?.trim())
        .whereType<String>()
        .where((m) => m.isNotEmpty)
        .toSet()
        .toList();

    return Scaffold(
      bottomNavigationBar: ModuleBottomAction(
        onPressed: () => _openEditor(targetDate: _selectedDay),
        icon: Icons.add,
        label: 'New entry',
      ),
      body: CustomScrollView(
        key: const PageStorageKey<String>('journal_timeline_scroll'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderRow(
                    context,
                    lockEnabled: lockEnabled,
                    allEntries: allEntries,
                  ),
                  const SizedBox(height: 12),
                  _buildCalendarCard(context, daysWithEntries),
                  const SizedBox(height: 14),
                  _buildSearchAndFilters(context, availableMoods),
                  const SizedBox(height: 12),
                  draftsAsync.when(
                    data: (drafts) {
                      final nonEmpty = drafts
                          .where((d) => !d.isEmpty)
                          .toList(growable: false);
                      if (nonEmpty.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _DraftsBanner(
                          drafts: nonEmpty,
                          onOpenDraft: _openDraft,
                        ),
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                  if (_hasActiveFilters)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_filterToSelectedDay)
                            InputChip(
                              label: Text(
                                DateFormat('MMM d').format(_selectedDay),
                              ),
                              onDeleted: () =>
                                  setState(() => _filterToSelectedDay = false),
                            ),
                          if (_moodFilter != null)
                            InputChip(
                              label: Text(_moodFilter!),
                              onDeleted: () =>
                                  setState(() => _moodFilter = null),
                            ),
                          if (_dateRangeFilter != null)
                            InputChip(
                              label: Text(
                                '${DateFormat('MMM d').format(_dateRangeFilter!.start)} – ${DateFormat('MMM d').format(_dateRangeFilter!.end)}',
                              ),
                              onDeleted: () =>
                                  setState(() => _dateRangeFilter = null),
                            ),
                          TextButton(
                            onPressed: _clearFilters,
                            child: const Text('Clear filters'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          allEntriesAsync.when(
            data: (entries) {
              final filtered = _applyFilters(entries);
              if (filtered.isEmpty) {
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                  sliver: SliverToBoxAdapter(
                    child: ModuleEmptyState(
                      icon: Icons.menu_book_outlined,
                      title: _hasActiveFilters
                          ? 'No matching entries'
                          : 'No journal entries yet',
                      subtitle: _hasActiveFilters
                          ? 'Try clearing a filter or changing your search.'
                          : 'Tap New entry below to write your first note.',
                    ),
                  ),
                );
              }
              final grouped = _groupByLocalDate(filtered);
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                sliver: SliverList.builder(
                  itemCount: grouped.length,
                  itemBuilder: (context, index) {
                    final group = grouped[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(
                            top: index == 0 ? 4 : 18,
                            bottom: 8,
                          ),
                          child: Semantics(
                            header: true,
                            child: Text(
                              _dayHeaderLabel(group.date),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        for (final entry in group.entries)
                          _JournalEntryCard(
                            entry: entry,
                            hidePreview: hidePreviews,
                            onTap: () =>
                                JournalEntryReaderView.open(context, entry),
                            onEdit: () => _openEditor(entry: entry),
                            onDelete: () async {
                              if (entry.id != null) {
                                await ref
                                    .read(journalProvider.notifier)
                                    .deleteEntry(entry.id!);
                              }
                            },
                          ),
                      ],
                    );
                  },
                ),
              );
            },
            loading: () => const SliverPadding(
              padding: EdgeInsets.all(20),
              sliver: SliverToBoxAdapter(
                child: ModuleCardListSkeleton(
                  itemCount: 3,
                  shrinkWrap: true,
                  horizontalPadding: 0,
                  topPadding: 0,
                  bottomPadding: 0,
                ),
              ),
            ),
            error: (_, __) => SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverToBoxAdapter(
                child: ModuleErrorState(
                  title: 'Could not load journal entries',
                  subtitle: 'Please try again.',
                  onRetry: () => ref.invalidate(allJournalEntriesProvider),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderRow(
    BuildContext context, {
    required bool lockEnabled,
    required List<JournalEntry> allEntries,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _monthExpanded = !_monthExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      DateFormat('MMMM yyyy').format(_focusedDay),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _monthExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: _jumpToToday,
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          child: const Text('Today'),
        ),
        IconButton(
          tooltip: 'Journal insights',
          icon: const Icon(Icons.insights_outlined),
          onPressed: () {
            final tasks = ref.read(allTaskListProvider).value ?? const [];
            final sessions =
                ref.read(allFocusSessionsProvider).value ?? const [];
            showJournalInsightsSheet(
              context,
              entries: allEntries,
              tasks: tasks,
              focusSessions: sessions,
            );
          },
        ),
        if (lockEnabled)
          IconButton(
            tooltip: 'Lock journal now',
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: () => ref.read(journalLockProvider.notifier).lockNow(),
          ),
        IconButton(
          tooltip: 'Journal privacy',
          icon: const Icon(Icons.shield_outlined),
          onPressed: () => showJournalPrivacySheet(context, ref),
        ),
      ],
    );
  }

  Widget _buildCalendarCard(BuildContext context, Set<int> daysWithEntries) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          children: [
            if (_monthExpanded)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(() {
                      _focusedDay = DateTime(
                        _focusedDay.year,
                        _focusedDay.month - 1,
                      );
                    }),
                  ),
                  Text(
                    DateFormat('MMM yyyy').format(_focusedDay),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(() {
                      _focusedDay = DateTime(
                        _focusedDay.year,
                        _focusedDay.month + 1,
                      );
                    }),
                  ),
                ],
              ),
            _monthExpanded
                ? _buildMonthGrid(context, daysWithEntries)
                : _buildWeekStrip(context, daysWithEntries),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekStrip(BuildContext context, Set<int> daysWithEntries) {
    final weekStart = _selectedDay.subtract(
      Duration(days: _selectedDay.weekday - DateTime.monday),
    );
    final days = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous week',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_left, size: 20),
          onPressed: () {
            final prev = _selectedDay.subtract(const Duration(days: 7));
            setState(() {
              _selectedDay = prev;
              _focusedDay = prev;
            });
            ref.read(selectedDateProvider.notifier).select(prev);
          },
        ),
        for (final date in days)
          Expanded(
            child: _DayCell(
              date: date,
              weekdayLabel: DateFormat('E').format(date).substring(0, 1),
              isSelected: isSameDay(date, _selectedDay),
              isToday: isSameDay(date, DateTime.now()),
              hasEntries:
                  date.year == _focusedDay.year &&
                  date.month == _focusedDay.month &&
                  daysWithEntries.contains(date.day),
              onTap: () => _selectDay(date),
            ),
          ),
        IconButton(
          tooltip: 'Next week',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_right, size: 20),
          onPressed: () {
            final next = _selectedDay.add(const Duration(days: 7));
            setState(() {
              _selectedDay = next;
              _focusedDay = next;
            });
            ref.read(selectedDateProvider.notifier).select(next);
          },
        ),
      ],
    );
  }

  Widget _buildMonthGrid(BuildContext context, Set<int> daysWithEntries) {
    final theme = Theme.of(context);
    final firstDay = DateTime(_focusedDay.year, _focusedDay.month, 1);
    final daysInMonth = DateTime(_focusedDay.year, _focusedDay.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      children: [
        Row(
          children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemBuilder: (context, index) {
            if (index < leadingBlanks || index >= leadingBlanks + daysInMonth) {
              return const SizedBox.shrink();
            }
            final day = index - leadingBlanks + 1;
            final date = DateTime(_focusedDay.year, _focusedDay.month, day);
            return _DayCell(
              date: date,
              isSelected: isSameDay(date, _selectedDay),
              isToday: isSameDay(date, DateTime.now()),
              hasEntries: daysWithEntries.contains(day),
              onTap: () => _selectDay(date),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSearchAndFilters(
    BuildContext context,
    List<String> availableMoods,
  ) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: 'Search titles and notes',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Filter by date range',
          icon: Icon(
            Icons.date_range_outlined,
            color: _dateRangeFilter != null
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          onPressed: _pickDateRange,
        ),
        if (availableMoods.isNotEmpty) ...[
          const SizedBox(width: 6),
          PopupMenuButton<String?>(
            tooltip: 'Filter by mood',
            icon: Text(
              _moodFilter ?? '🙂',
              style: const TextStyle(fontSize: 18),
            ),
            onSelected: (value) => setState(() => _moodFilter = value),
            itemBuilder: (_) => [
              const PopupMenuItem<String?>(
                value: null,
                child: Text('All moods'),
              ),
              for (final mood in availableMoods)
                PopupMenuItem<String?>(value: mood, child: Text(mood)),
            ],
          ),
        ],
      ],
    );
  }

  List<({DateTime date, List<JournalEntry> entries})> _groupByLocalDate(
    List<JournalEntry> entries,
  ) {
    final map = <String, List<JournalEntry>>{};
    for (final entry in entries) {
      final key = localDateKey(entry.timestamp);
      map.putIfAbsent(key, () => []).add(entry);
    }
    final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final key in keys)
        (
          date: parseLocalDateKey(key) ?? DateTime.now(),
          entries: map[key]!
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp)),
        ),
    ];
  }

  String _dayHeaderLabel(DateTime date) {
    final today = startOfLocalDay(DateTime.now());
    if (isSameDay(date, today)) {
      return 'Today · ${DateFormat('MMM d').format(date)}';
    }
    if (isSameDay(date, today.subtract(const Duration(days: 1)))) {
      return 'Yesterday · ${DateFormat('MMM d').format(date)}';
    }
    return DateFormat('EEEE, MMM d, y').format(date);
  }
}

class _DayCell extends StatelessWidget {
  final DateTime date;
  final String? weekdayLabel;
  final bool isSelected;
  final bool isToday;
  final bool hasEntries;
  final VoidCallback onTap;

  const _DayCell({
    required this.date,
    this.weekdayLabel,
    required this.isSelected,
    required this.isToday,
    required this.hasEntries,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label =
        '${DateFormat('EEE, MMM d').format(date)}${hasEntries ? ', has entries' : ''}';
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: isToday && isSelected
                ? theme.colorScheme.primary
                : (isSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.14)
                      : null),
            border: isSelected && !isToday
                ? Border.all(color: theme.colorScheme.primary, width: 1.5)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (weekdayLabel != null)
                Text(
                  weekdayLabel!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: isToday && isSelected
                        ? theme.colorScheme.onPrimary.withValues(alpha: 0.85)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              Text(
                '${date.day}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isToday && isSelected
                      ? theme.colorScheme.onPrimary
                      : (isToday
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasEntries
                      ? (isToday && isSelected
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.primary)
                      : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftsBanner extends StatelessWidget {
  final List<JournalDraft> drafts;
  final ValueChanged<JournalDraft> onOpenDraft;

  const _DraftsBanner({required this.drafts, required this.onOpenDraft});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = drafts.first;
    final count = drafts.length;
    return Card(
      elevation: 0,
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.35),
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.edit_note_outlined),
        title: Text(
          count == 1 ? '1 unsaved draft' : '$count unsaved drafts',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          first.title.trim().isNotEmpty ? first.title : 'Tap to continue writing',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => onOpenDraft(first),
      ),
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  final JournalEntry entry;
  final bool hidePreview;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  const _JournalEntryCard({
    required this.entry,
    required this.hidePreview,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayTitle = entry.title.trim().isNotEmpty
        ? entry.title.trim()
        : (entry.isDailyReflection ? 'Daily reflection' : 'Untitled note');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ItemActionSurface(
        title: displayTitle,
        itemName: 'entry',
        onTap: onTap,
        onEdit: onEdit,
        onDelete: onDelete,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (entry.mood != null && entry.mood!.isNotEmpty) ...[
                    Text(
                      entry.mood!,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      displayTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (entry.isDailyReflection) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.nightlight_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                  const SizedBox(width: 8),
                  Text(
                    DateFormat('HH:mm').format(entry.timestamp),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (entry.content.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  hidePreview
                      ? 'Preview hidden. Tap to read.'
                      : entry.content.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: hidePreview ? FontStyle.italic : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
