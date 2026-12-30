import 'package:flutter/material.dart';

class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.selectedDate,
    required this.markedDays,
    required this.onDateChanged,
    required this.onMonthChanged,
    required this.onChooseDate,
  });

  final DateTime month, selectedDate;
  final Set<DateTime> markedDays;
  final ValueChanged<DateTime> onDateChanged, onMonthChanged;
  final VoidCallback onChooseDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final firstWeekday = localizations.firstDayOfWeekIndex;
    final leading = (month.weekday % 7 - firstWeekday + 7) % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final rows = (leading + days + 6) ~/ 7;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: onChooseDate,
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                child: Text(
                  localizations.formatMonthYear(month),
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ),
            IconButton(
              tooltip: localizations.previousMonthTooltip,
              onPressed: month.isAfter(DateTime(2000))
                  ? () => onMonthChanged(DateTime(month.year, month.month - 1))
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: localizations.nextMonthTooltip,
              onPressed: month.isBefore(DateTime(2100, 12))
                  ? () => onMonthChanged(DateTime(month.year, month.month + 1))
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      localizations.narrowWeekdays[(firstWeekday + i) % 7],
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var row = 0; row < rows; row++)
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(
                  child: _cell(context, row * 7 + column - leading + 1, days),
                ),
            ],
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, int number, int days) {
    if (number < 1 || number > days) return const SizedBox(height: 48);
    final date = DateTime(month.year, month.month, number);
    final selected = DateUtils.isSameDay(date, selectedDate);
    final today = DateUtils.isSameDay(date, DateTime.now());
    final marked = markedDays.contains(date);
    final theme = Theme.of(context);
    final foreground = selected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;
    return Semantics(
      selected: selected,
      label:
          '${MaterialLocalizations.of(context).formatFullDate(date)}${marked ? ', есть занятия' : ''}',
      child: TextButton(
        key: ValueKey(date),
        onPressed: () => onDateChanged(date),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(vertical: 4),
          foregroundColor: foreground,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: selected ? theme.colorScheme.primary : null,
              border: today && !selected
                  ? Border.all(color: theme.colorScheme.outline)
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$number',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  key: marked
                      ? ValueKey('training-day-${date.toIso8601String()}')
                      : null,
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: marked ? foreground : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
