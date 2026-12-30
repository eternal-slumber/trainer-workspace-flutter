import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import 'training_tile.dart';
import 'workspace_widgets.dart';

class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late DateTime _today;
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _load();
    widget.repository.addListener(_reload);
  }

  void _load() {
    _today = DateUtils.dateOnly(DateTime.now());
    _future = widget.repository.all(
      'scheduled-trainings',
      query: {
        'from': _today.toUtc().toIso8601String(),
        'to': DateTime(
          _today.year,
          _today.month,
          _today.day + 7,
        ).toUtc().toIso8601String(),
      },
    );
  }

  void _reload() => setState(_load);

  @override
  void dispose() {
    widget.repository.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) => RefreshIndicator(
          onRefresh: () async {
            _reload();
            try {
              await _future;
            } catch (_) {
              // FutureBuilder displays the failed refresh with a retry action.
            }
          },
          child: ListView(
            key: const PageStorageKey('overview'),
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Обзор',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                MaterialLocalizations.of(context).formatFullDate(_today),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (snapshot.connectionState == ConnectionState.done &&
                  !snapshot.hasError)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _metric(
                          context,
                          'Предстоящие занятия',
                          snapshot.requireData.length,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _metric(
                          context,
                          'Без плана',
                          snapshot.requireData
                              .where((item) => item['training_plan'] == null)
                              .length,
                        ),
                      ),
                    ],
                  ),
                ),
              FilledButton.icon(
                onPressed: () async {
                  await openWorkspace(
                    context,
                    NewTrainingScreen(
                      repository: TrainingRepository(
                        widget.repository.auth,
                        workspace: widget.repository,
                      ),
                    ),
                    routeName: '/scheduled-trainings/new',
                  );
                  if (mounted) widget.repository.refresh();
                },
                icon: const Icon(Icons.add),
                label: const Text('Добавить тренировку'),
              ),
              const SizedBox(height: 8),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Загружаем обзор',
                  ),
                )
              else if (snapshot.hasError) ...[
                errorMessage(
                  snapshot.error is ApiError
                      ? (snapshot.error as ApiError).message
                      : 'Не удалось загрузить обзор.',
                ),
                OutlinedButton(
                  onPressed: _reload,
                  child: const Text('Повторить'),
                ),
              ] else ...[
                const SizedBox(height: 8),
                for (var offset = 0; offset < 7; offset++)
                  _day(context, offset, snapshot.requireData),
              ],
            ],
          ),
        ),
      );

  Widget _metric(BuildContext context, String label, int value) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    ),
  );

  Widget _day(
    BuildContext context,
    int offset,
    List<Map<String, dynamic>> all,
  ) {
    final date = DateTime(_today.year, _today.month, _today.day + offset);
    final items = all
        .where(
          (item) => DateUtils.isSameDay(
            DateTime.parse(item['starts_at']).toLocal(),
            date,
          ),
        )
        .toList();
    final title = offset == 0
        ? 'Сегодня'
        : offset == 1
        ? 'Завтра'
        : MaterialLocalizations.of(context).formatMediumDate(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              offset == 0 ? 'Сегодня тренировок нет' : 'Нет тренировок',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final item in items)
            TrainingTile(
              repository: widget.repository,
              item: item,
              key: ValueKey(item['id']),
            ),
      ],
    );
  }
}
