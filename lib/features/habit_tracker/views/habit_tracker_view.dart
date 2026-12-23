import 'package:flutter/material.dart';
import '../../../shared/widgets/item_actions.dart';
import '../../../shared/widgets/module_bottom_action.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../shared/widgets/module_state_view.dart';
import '../providers/habit_provider.dart';
import '../widgets/add_habit_dialog.dart';
import '../widgets/edit_habit_sheet.dart';
import '../widgets/power_grid.dart';
import '../models/habit.dart';

class HabitTrackerView extends ConsumerWidget {
  const HabitTrackerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitState = ref.watch(habitListProvider);
    ref.watch(proAccessProvider);
    final proNotifier = ref.read(proAccessProvider.notifier);
    final habitCount = habitState.hasValue ? habitState.value!.length : 0;
    final habitGateDecision = proNotifier.habitCreationDecision(habitCount);
    final canCreateHabit = habitGateDecision.allowed;

    return Scaffold(
      bottomNavigationBar: ModuleBottomAction(
        onPressed: canCreateHabit
            ? () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => const AddHabitDialog(),
                );
              }
            : () => context.push('/upgrade'),
        label: 'New habit',
        icon: canCreateHabit ? Icons.add : Icons.workspace_premium_outlined,
      ),
      body: habitState.when(
        data: (habits) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSummaryHeader(context, habits),
              const SizedBox(height: 32),
              Text(
                'Your habits',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              if (habits.isEmpty)
                ModuleEmptyState(
                  icon: Icons.track_changes_outlined,
                  title: 'No habits tracked yet',
                  subtitle: 'Use New habit below to start your first streak.',
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: habits.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, index) =>
                      _HabitCard(habit: habits[index]),
                ),
            ],
          ),
        ),
        loading: () => const ModuleCardListSkeleton(
          itemCount: 4,
          horizontalPadding: 24,
          topPadding: 24,
          bottomPadding: 104,
        ),
        error: (_, __) => ModuleErrorState(
          title: 'Could not load habits',
          subtitle: 'Please try refreshing your habits.',
          onRetry: () => ref.invalidate(habitListProvider),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(BuildContext context, List<Habit> habits) {
    final today = DateTime.now();
    final tYear = today.year;
    final tMonth = today.month;
    final tDay = today.day;
    int completedToday = habits.where((h) {
      return h.completionDates.any(
        (d) => d.year == tYear && d.month == tMonth && d.day == tDay,
      );
    }).length;

    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Completed today',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$completedToday/${habits.length}',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCard extends ConsumerStatefulWidget {
  final Habit habit;
  const _HabitCard({required this.habit});

  @override
  ConsumerState<_HabitCard> createState() => _HabitCardState();
}

class _HabitCardState extends ConsumerState<_HabitCard> {
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final tYear = today.year;
    final tMonth = today.month;
    final tDay = today.day;
    final isCompletedToday = widget.habit.completionDates.any(
      (d) => d.year == tYear && d.month == tMonth && d.day == tDay,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ItemActionSurface(
        key: ValueKey(widget.habit.id),
        title: widget.habit.title,
        itemName: 'habit',
        onEdit: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => EditHabitSheet(habit: widget.habit),
        ),
        onDelete: () =>
            ref.read(habitListProvider.notifier).deleteHabit(widget.habit.id!),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.habit.title,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.habit.category,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Checkbox(
                    value: isCompletedToday,
                    onChanged: (v) {
                      ref
                          .read(habitListProvider.notifier)
                          .toggleHabitCompletion(widget.habit, DateTime.now());
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (widget.habit.description.isNotEmpty) ...[
                Text(
                  widget.habit.description,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              PowerGrid(completionDates: widget.habit.completionDates),
              const SizedBox(height: 12),
              Text(
                widget.habit.recurrence.label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
