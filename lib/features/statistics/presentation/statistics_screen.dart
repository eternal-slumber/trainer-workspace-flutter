import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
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
      if (mounted) setState(() => _error = error.message);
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
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
            const SizedBox(height: 8),
            Text(
              '${date(_first)} — ${date(_last)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!_busy && _error != null)
              OutlinedButton(onPressed: _load, child: const Text('Повторить')),
            if (counts != null) ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _metric('Всего занятий', total)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _metric('Завершено', counts['completed'] ?? 0),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _statuses(counts, total),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, int value) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text('$value', style: Theme.of(context).textTheme.headlineMedium),
        ],
      ),
    ),
  );

  Widget _statuses(Map<String, int> counts, int total) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = [
      theme.colorScheme.onSurface,
      theme.colorScheme.onSurfaceVariant,
      Color(dark ? 0xFF595959 : 0xFFB0B0B0),
      Color(dark ? 0xFF7A7A7A : 0xFF8C8C8C),
    ];
    final entries = counts.entries
        .where((entry) => entry.key != 'other' || entry.value > 0)
        .toList();
    final chart = Semantics(
      key: const Key('statistics_donut'),
      label: 'Всего занятий: $total',
      child: SizedBox.square(
        dimension: 160,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(160),
              painter: _StatusDonutPainter(
                values: entries.map((entry) => entry.value).toList(),
                colors: colors,
                total: total,
                separator: theme.colorScheme.surface,
              ),
            ),
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$total', style: theme.textTheme.headlineMedium),
                      Text('Всего', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final legend = Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: MergeSemantics(
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colors[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      statisticLabels[entries[i].key]!,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${entries[i].value}',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Статусы занятий', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            if (total == 0)
              const Text('Нет занятий за период')
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 340 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 18) {
                    return Row(
                      children: [
                        chart,
                        const SizedBox(width: 24),
                        Expanded(child: legend),
                      ],
                    );
                  }
                  return Column(
                    children: [chart, const SizedBox(height: 16), legend],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusDonutPainter extends CustomPainter {
  const _StatusDonutPainter({
    required this.values,
    required this.colors,
    required this.total,
    required this.separator,
  });
  final List<int> values;
  final List<Color> colors;
  final int total;
  final Color separator;

  @override
  void paint(Canvas canvas, Size size) {
    if (total == 0) return;
    final rect = (Offset.zero & size).deflate(10);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(rect, start, sweep, false, paint..color = colors[i]);
      start += sweep;
    }
    if (values.where((value) => value > 0).length > 1) {
      start = -math.pi / 2;
      for (final value in values) {
        if (value == 0) continue;
        canvas.drawArc(
          rect,
          start - 0.012,
          0.024,
          false,
          paint..color = separator,
        );
        start += value / total * math.pi * 2;
      }
    }
  }

  @override
  bool shouldRepaint(_StatusDonutPainter oldDelegate) => true;
}
