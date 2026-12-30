import 'package:flutter/material.dart';

import '../../gestures/presentation/horizontal_fling_region.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import 'month_calendar.dart';
import 'training_tile.dart';
import 'workspace_widgets.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late DateTime _month = DateTime(_day.year, _day.month);
  late Future<List<Map<String, dynamic>>> _markers;

  @override
  void initState() {
    super.initState();
    _loadMarkers();
    widget.repository.addListener(_reloadMarkers);
  }

  void _loadMarkers() {
    _markers = widget.repository.all(
      'scheduled-trainings',
      query: {
        'from': _month.toUtc().toIso8601String(),
        'to': DateTime(_month.year, _month.month + 1).toUtc().toIso8601String(),
      },
    );
  }

  void _reloadMarkers() => setState(_loadMarkers);

  @override
  void dispose() {
    widget.repository.removeListener(_reloadMarkers);
    super.dispose();
  }

  void _select(DateTime value) {
    if (value.isBefore(DateTime(2000)) ||
        value.isAfter(DateTime(2100, 12, 31))) {
      return;
    }
    setState(() {
      _day = DateUtils.dateOnly(value);
      final month = DateTime(value.year, value.month);
      if (month != _month) {
        _month = month;
        _loadMarkers();
      }
    });
  }

  void _shift(int offset) =>
      _select(DateTime(_day.year, _day.month, _day.day + offset));

  Future<void> _chooseDate() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (chosen != null && mounted) _select(chosen);
  }

  Future<void> _create() async {
    final now = DateTime.now();
    await openWorkspace(
      context,
      NewTrainingScreen(
        repository: TrainingRepository(
          widget.repository.auth,
          workspace: widget.repository,
        ),
        initialStart: DateTime(
          _day.year,
          _day.month,
          _day.day,
          now.hour,
          now.minute,
        ),
      ),
    );
    if (mounted) widget.repository.refresh();
  }

  Widget _header(
    List<Map<String, dynamic>> items,
    bool loading,
    AsyncSnapshot<List<Map<String, dynamic>>> snapshot,
  ) {
    final weekdays = const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    final months = const [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    final dayLabel =
        '${weekdays[_day.weekday - 1]}, ${_day.day} ${months[_day.month - 1]}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                HorizontalFlingRegion(
                  key: const Key('day_gesture_region'),
                  next: () => _shift(1),
                  previous: () => _shift(-1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Предыдущий день',
                            onPressed: () => _shift(-1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: TextButton(
                              onPressed: _chooseDate,
                              child: Text(
                                dayLabel,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Следующий день',
                            onPressed: () => _shift(1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(height: 16),
                MonthCalendar(
                  month: _month,
                  selectedDate: _day,
                  markedDays: snapshot.connectionState == ConnectionState.done
                      ? {
                          for (final item
                              in snapshot.data ?? <Map<String, dynamic>>[])
                            DateUtils.dateOnly(
                              DateTime.parse(item['starts_at']).toLocal(),
                            ),
                        }
                      : {},
                  onDateChanged: _select,
                  onMonthChanged: (value) {
                    final lastDay = DateUtils.getDaysInMonth(
                      value.year,
                      value.month,
                    );
                    _select(
                      DateTime(
                        value.year,
                        value.month,
                        _day.day > lastDay ? lastDay : _day.day,
                      ),
                    );
                  },
                  onChooseDate: _chooseDate,
                ),
                if (snapshot.hasError)
                  TextButton(
                    onPressed: _reloadMarkers,
                    child: const Text('Повторить загрузку отметок'),
                  ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                loading ? 'Занятия…' : 'Занятия · ${items.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: OutlinedButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add),
                label: const Text('Новое занятие'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _markers,
        builder: (context, snapshot) => RecordListPane(
          repository: widget.repository,
          resource: 'scheduled-trainings',
          allPages: true,
          query: {
            'from': _day.toUtc().toIso8601String(),
            'to': DateTime(
              _day.year,
              _day.month,
              _day.day + 1,
            ).toUtc().toIso8601String(),
          },
          header: const SizedBox.shrink(),
          headerBuilder: (items, loading) => _header(items, loading, snapshot),
          emptyMessage: 'На этот день занятий нет',
          itemBuilder: (context, item) => TrainingTile(
            key: ValueKey(item['id']),
            repository: widget.repository,
            item: item,
          ),
        ),
      );
}
