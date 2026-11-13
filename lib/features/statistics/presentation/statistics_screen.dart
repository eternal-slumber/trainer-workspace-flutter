import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../local/presentation/local_tool_button.dart';
import '../../workspace/data/workspace_repository.dart';
import '../domain/training_statistics.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late var _last = DateUtils.dateOnly(DateTime.now());
  late var _first = DateTime(_last.year, _last.month, _last.day - 6);
  Map<String, int>? _counts;
  String? _error;
  bool _busy = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
      _counts = null;
    });
    try {
      final counts = await loadTrainingStatistics(
        widget.repository,
        _first,
        _last,
      );
      if (mounted) setState(() => _counts = counts);
    } on ApiError catch (error) {
      if (mounted) {
        setState(
          () => _error = '${error.message} Данные за период не рассчитаны.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _days(int days) {
    _last = DateUtils.dateOnly(DateTime.now());
    _first = DateTime(_last.year, _last.month, _last.day - days + 1);
    _load();
  }

  Future<void> _custom() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(start: _first, end: _last),
    );
    if (!mounted || range == null) return;
    _first = range.start;
    _last = range.end;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts;
    final total = counts?.values.fold(0, (a, b) => a + b) ?? 0;
    String date(DateTime value) =>
        '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year}';
    return Scaffold(
      appBar: AppBar(title: const Text('Статистика')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _busy ? null : () => _days(7),
                  child: const Text('7 дней'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _days(30),
                  child: const Text('30 дней'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _custom,
                  child: const Text('Выбрать даты'),
                ),
              ],
            ),
            Text('${date(_first)} — ${date(_last)}'),
            const Text(
              'Учитывается начало занятия. Включены все страницы периода.',
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (!_busy && _error != null)
              OutlinedButton(onPressed: _load, child: const Text('Повторить')),
            if (counts != null) ...[
              Text(
                'Всего занятий: $total',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (total == 0) const Text('Нет занятий за период'),
              for (final entry in counts.entries)
                Text(
                  '${statisticLabels[entry.key]}: ${entry.value}${total == 0 ? '' : ' (${(entry.value / total * 100).toStringAsFixed(1)}%)'}',
                ),
              if (total > 0)
                FilledButton(
                  onPressed: () =>
                      openLocalTool(context, widget.repository.auth, 'pie', {
                        'title': 'Занятия ${date(_first)} — ${date(_last)}',
                        'categories': [
                          for (final entry in counts.entries)
                            {
                              'label': statisticLabels[entry.key],
                              'value': entry.value,
                              'color': statisticColors[entry.key],
                            },
                        ],
                      }),
                  child: const Text('Круговая диаграмма'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
