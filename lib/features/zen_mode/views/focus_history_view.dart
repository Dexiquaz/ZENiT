import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../shared/utils/date_utils.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../models/focus_session.dart';
import '../providers/focus_history_provider.dart';

class FocusHistoryView extends ConsumerWidget {
  const FocusHistoryView({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const FocusHistoryView()),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sessionsAsync = ref.watch(allFocusSessionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Focus history')),
      body: sessionsAsync.when(
        data: (sessions) {
          if (sessions.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: ModuleEmptyState(
                icon: Icons.history_outlined,
                title: 'No focus sessions yet',
                subtitle:
                    'Start a session from Focus to see your history and totals here.',
              ),
            );
          }

          final now = DateTime.now();
          final todayStart = startOfLocalDay(now);
          final tomorrowStart = endOfLocalDayExclusive(now);
          final weekStart = todayStart.subtract(
            Duration(days: todayStart.weekday - DateTime.monday),
          );
          final weekEnd = weekStart.add(const Duration(days: 7));

          var todaySeconds = 0;
          var todayCycles = 0;
          var weekSeconds = 0;
          var weekCycles = 0;
          for (final s in sessions) {
            if (s.status == FocusSessionStatus.cancelled &&
                s.completedFocusSessions == 0) {
              continue;
            }
            final secs = s.focusDuration.inSeconds * s.completedFocusSessions;
            if (!s.startedAt.isBefore(todayStart) &&
                s.startedAt.isBefore(tomorrowStart)) {
              todaySeconds += secs;
              todayCycles += s.completedFocusSessions;
            }
            if (!s.startedAt.isBefore(weekStart) &&
                s.startedAt.isBefore(weekEnd)) {
              weekSeconds += secs;
              weekCycles += s.completedFocusSessions;
            }
          }

          final grouped = _groupByDate(sessions);

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _TotalCard(
                      label: 'Today',
                      durationLabel: _formatMinutes(todaySeconds ~/ 60),
                      detail:
                          '$todayCycles ${todayCycles == 1 ? 'cycle' : 'cycles'}',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TotalCard(
                      label: 'This week',
                      durationLabel: _formatMinutes(weekSeconds ~/ 60),
                      detail:
                          '$weekCycles ${weekCycles == 1 ? 'cycle' : 'cycles'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final group in grouped) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            _dayLabel(group.date, todayStart),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        _formatMinutes(group.totalMinutes),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < group.sessions.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _SessionRow(session: group.sessions[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
        loading: () => const ModuleCardListSkeleton(
          itemCount: 4,
          horizontalPadding: 20,
          topPadding: 16,
          bottomPadding: 24,
        ),
        error: (_, __) => Padding(
          padding: const EdgeInsets.all(24),
          child: ModuleErrorState(
            title: 'Could not load focus history',
            subtitle: 'Please try again.',
            onRetry: () => ref.invalidate(allFocusSessionsProvider),
          ),
        ),
      ),
    );
  }

  List<({DateTime date, int totalMinutes, List<FocusSession> sessions})>
  _groupByDate(List<FocusSession> sessions) {
    final map = <String, List<FocusSession>>{};
    for (final session in sessions) {
      final key = localDateKey(session.startedAt);
      map.putIfAbsent(key, () => []).add(session);
    }
    final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final key in keys)
        (
          date: parseLocalDateKey(key) ?? DateTime.now(),
          totalMinutes:
              map[key]!
                  .where(
                    (s) =>
                        !(s.status == FocusSessionStatus.cancelled &&
                            s.completedFocusSessions == 0),
                  )
                  .fold<int>(
                    0,
                    (sum, s) =>
                        sum +
                        s.focusDuration.inSeconds * s.completedFocusSessions,
                  ) ~/
              60,
          sessions: map[key]!
            ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
        ),
    ];
  }

  String _dayLabel(DateTime date, DateTime todayStart) {
    if (isSameDay(date, todayStart)) {
      return 'Today · ${DateFormat('MMM d').format(date)}';
    }
    if (isSameDay(date, todayStart.subtract(const Duration(days: 1)))) {
      return 'Yesterday · ${DateFormat('MMM d').format(date)}';
    }
    return DateFormat('EEEE, MMM d, y').format(date);
  }

  String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }
}

class _TotalCard extends StatelessWidget {
  final String label;
  final String durationLabel;
  final String detail;

  const _TotalCard({
    required this.label,
    required this.durationLabel,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              durationLabel,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final FocusSession session;

  const _SessionRow({required this.session});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final minutes =
        (session.focusDuration.inSeconds * session.completedFocusSessions) ~/
        60;
    final title = session.taskTitleSnapshot?.trim().isNotEmpty == true
        ? session.taskTitleSnapshot!.trim()
        : 'Quick focus';
    final statusInfo = switch (session.status) {
      FocusSessionStatus.completed => ('Completed', theme.colorScheme.primary),
      FocusSessionStatus.running => ('Running', theme.colorScheme.primary),
      FocusSessionStatus.paused => ('Paused', theme.colorScheme.secondary),
      FocusSessionStatus.cancelled => (
        'Ended early',
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return ListTile(
      leading: Icon(
        session.status == FocusSessionStatus.completed
            ? Icons.check_circle_outline
            : (session.status == FocusSessionStatus.cancelled
                  ? Icons.stop_circle_outlined
                  : Icons.timelapse),
        color: statusInfo.$2,
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        '${DateFormat('HH:mm').format(session.startedAt)} · ${minutes}m · ${session.completedFocusSessions} ${session.completedFocusSessions == 1 ? 'cycle' : 'cycles'}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Text(
        statusInfo.$1,
        style: theme.textTheme.labelSmall?.copyWith(
          color: statusInfo.$2,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
