import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../todo/models/task_model.dart';
import '../../zen_mode/models/focus_session.dart';
import '../models/journal_entry.dart';
import '../services/journal_insights_service.dart';

Future<void> showJournalInsightsSheet(
  BuildContext context, {
  required List<JournalEntry> entries,
  required List<Task> tasks,
  required List<FocusSession> focusSessions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _JournalInsightsSheet(
      entries: entries,
      tasks: tasks,
      focusSessions: focusSessions,
    ),
  );
}

class _JournalInsightsSheet extends ConsumerStatefulWidget {
  final List<JournalEntry> entries;
  final List<Task> tasks;
  final List<FocusSession> focusSessions;

  const _JournalInsightsSheet({
    required this.entries,
    required this.tasks,
    required this.focusSessions,
  });

  @override
  ConsumerState<_JournalInsightsSheet> createState() =>
      _JournalInsightsSheetState();
}

class _JournalInsightsSheetState extends ConsumerState<_JournalInsightsSheet> {
  late DateTime _reportMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _reportMonth = DateTime(now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(proAccessProvider);
    final isPro = ref
        .read(proAccessProvider.notifier)
        .journalInsightsDecision()
        .allowed;
    final insights = JournalInsightsService.compute(
      entries: widget.entries,
      tasks: widget.tasks,
      focusSessions: widget.focusSessions,
    );
    final report = JournalInsightsService.buildMonthlyReport(
      entries: widget.entries,
      year: _reportMonth.year,
      month: _reportMonth.month,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Semantics(
            header: true,
            child: Text('Journal insights', style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: 4),
          Text(
            'Calculated locally from saved entries. Drafts are excluded.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Entries',
                  value: '${insights.totalEntries}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'Days',
                  value: '${insights.daysJournaled}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'Streak',
                  value: '${insights.currentStreak}d',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'Best',
                  value: '${insights.longestStreak}d',
                ),
              ),
            ],
          ),
          if (insights.moodCounts.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Most logged moods',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: insights.moodCounts.take(8).map((item) {
                return Chip(
                  label: Text('${item.mood}  ${item.count}'),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Text(
                'Trends & monthly report',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              if (!isPro) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.workspace_premium_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (!isPro)
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'See 12-week writing heatmap, mood trends, activity comparisons, and monthly reflection reports with ZENiT Pro.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: () {
                        Navigator.pop(context);
                        context.push('/upgrade');
                      },
                      child: const Text('Explore Pro'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            _HeatmapCard(heatmapCounts: insights.heatmapCounts),
            const SizedBox(height: 14),
            _WeeklyTrendCard(weeks: insights.recentWeeks),
            const SizedBox(height: 14),
            _MoodProductivityCard(
              stats: insights.moodProductivity,
              overlappingDays: insights.overlappingActivityDays,
            ),
            const SizedBox(height: 14),
            _MonthlyReportCard(
              report: report,
              onPrev: () => setState(() {
                _reportMonth = DateTime(
                  _reportMonth.year,
                  _reportMonth.month - 1,
                );
              }),
              onNext: () => setState(() {
                _reportMonth = DateTime(
                  _reportMonth.year,
                  _reportMonth.month + 1,
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeatmapCard extends StatelessWidget {
  final Map<String, int> heatmapCounts;

  const _HeatmapCard({required this.heatmapCounts});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = heatmapCounts.entries.toList();
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Last 12 weeks', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: entries.map((entry) {
                final count = entry.value;
                final alpha = switch (count) {
                  0 => 0.08,
                  1 => 0.35,
                  2 => 0.62,
                  _ => 0.92,
                };
                return Semantics(
                  label: '${entry.key}: $count entries',
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: alpha),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyTrendCard extends StatelessWidget {
  final List<WeeklyMoodBucket> weeks;

  const _WeeklyTrendCard({required this.weeks});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxCount = weeks.fold<int>(
      1,
      (best, w) => w.entryCount > best ? w.entryCount : best,
    );
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('8-week trend', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: weeks.map((week) {
                final barHeight = 6.0 + (week.entryCount / maxCount) * 44.0;
                return Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        week.topMood ?? '·',
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 14,
                        height: barHeight,
                        decoration: BoxDecoration(
                          color: week.entryCount == 0
                              ? theme.colorScheme.outlineVariant.withValues(
                                  alpha: 0.35,
                                )
                              : theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('M/d').format(week.weekStart),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoodProductivityCard extends StatelessWidget {
  final List<MoodProductivityStat> stats;
  final int overlappingDays;

  const _MoodProductivityCard({
    required this.stats,
    required this.overlappingDays,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mood & activity summary',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            if (stats.isEmpty)
              Text(
                'Appears once at least 3 days include both a mood log and recorded tasks or focus sessions.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                'Based on $overlappingDays logged days. Observational summary only.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              for (final item in stats.take(5))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(item.mood, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${item.averageTasksCompleted.toStringAsFixed(1)} tasks · ${item.averageFocusMinutes.round()}m focus',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Text(
                        '${item.daysCount}d',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MonthlyReportCard extends StatelessWidget {
  final MonthlyReflectionReport report;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const _MonthlyReportCard({
    required this.report,
    required this.onPrev,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = DateFormat('MMMM yyyy').format(
      DateTime(report.year, report.month),
    );
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: onPrev,
                ),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: onNext,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${report.entryCount} entries · ${report.daysJournaled} days · ${report.reflectionCount} reflections',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              '${report.totalWords} total words (avg ${report.averageWords} per entry)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (report.topMoods.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: report.topMoods.take(4).map((m) {
                  return Text('${m.mood} ${m.count}', style: theme.textTheme.bodySmall);
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

