import 'package:flutter/material.dart';

class PowerGrid extends StatelessWidget {
  final List<DateTime> completionDates;
  final int daysToShow;

  const PowerGrid({
    super.key,
    required this.completionDates,
    this.daysToShow = 14,
  });

  @override
  Widget build(BuildContext context) {
    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final dates = List.generate(daysToShow, (index) {
      return today.subtract(Duration(days: daysToShow - 1 - index));
    });

    final completionSet = completionDates
        .map((d) => '${d.year}-${d.month}-${d.day}')
        .toSet();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: dates.map((date) {
        final dateString = '${date.year}-${date.month}-${date.day}';
        final isCompleted = completionSet.contains(dateString);

        return Expanded(
          child: Container(
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: isCompleted
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.3),
              border: Border.all(
                color: date == today || isCompleted
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(
                        context,
                      ).colorScheme.outlineVariant.withValues(alpha: 0.2),
                width: date == today ? 2 : 1,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
