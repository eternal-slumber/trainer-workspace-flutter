import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../gestures/presentation/horizontal_fling_region.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'plan_screens.dart';
import 'subject_screens.dart';
import 'training_screens.dart';
import 'workspace_widgets.dart';

const scheduleSwatches = {
  'blue': Colors.blue,
  'green': Colors.green,
  'orange': Colors.orange,
  'purple': Colors.purple,
  'red': Colors.red,
  'gray': Colors.grey,
};
String clockTime(Object? raw) {
  final time = DateTime.parse('$raw').toLocal();
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

class ScheduleTab extends StatefulWidget {
  const ScheduleTab({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<ScheduleTab> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  void _shift(int offset) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + offset));
  void nextDay() => _shift(1);
  void previousDay() => _shift(-1);
  @override
  Widget build(BuildContext context) => RecordListPane(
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
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Предыдущий день',
              onPressed: previousDay,
              icon: const Icon(Icons.chevron_left),
            ),
            TextButton(
              onPressed: () async {
                final chosen = await showDatePicker(
                  context: context,
                  initialDate: _day,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (chosen != null && mounted) setState(() => _day = chosen);
              },
              child: Text(
                '${_day.day.toString().padLeft(2, '0')}.${_day.month.toString().padLeft(2, '0')}.${_day.year}',
              ),
            ),
            IconButton(
              tooltip: 'Следующий день',
              onPressed: nextDay,
              icon: const Icon(Icons.chevron_right),
            ),
            TextButton(
              onPressed: () =>
                  setState(() => _day = DateUtils.dateOnly(DateTime.now())),
              child: const Text('Сегодня'),
            ),
          ],
        ),
        HorizontalFlingRegion(
          key: const Key('day_gesture_region'),
          next: nextDay,
          previous: previousDay,
          child: Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Смена дня: быстрый жест здесь влево — следующий, вправо — предыдущий. Прокрутка списка — вверх/вниз.',
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: () async {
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
            if (context.mounted) widget.repository.refresh();
          },
          icon: const Icon(Icons.add),
          label: const Text('Новое занятие'),
        ),
        const SizedBox(height: 12),
      ],
    ),
    itemBuilder: (context, item) => _TrainingTile(
      key: ValueKey(item['id']),
      repository: widget.repository,
      item: item,
    ),
  );
}

class _TrainingTile extends StatefulWidget {
  const _TrainingTile({
    super.key,
    required this.repository,
    required this.item,
  });
  final WorkspaceRepository repository;
  final Map<String, dynamic> item;
  @override
  State<_TrainingTile> createState() => _TrainingTileState();
}

class _TrainingTileState extends State<_TrainingTile> {
  final _menu = GlobalKey<PopupMenuButtonState<String>>();
  bool _busy = false;
  String? _error;
  Future<void> _action(String action) async {
    if (_busy || action == 'cancel') return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = widget.item['id'] as int;
      if (action == 'open') {
        await openWorkspace(
          context,
          TrainingDetailScreen(repository: widget.repository, id: id),
        );
      } else if (action == 'edit') {
        final current = await widget.repository.record(
          'scheduled-trainings',
          id,
        );
        if (!canEditTraining(current)) {
          throw const ApiError(
            'Занятие больше нельзя редактировать. Обновите расписание.',
            statusCode: 409,
          );
        }
        if (!mounted) return;
        await openWorkspace(
          context,
          NewTrainingScreen(
            repository: TrainingRepository(
              widget.repository.auth,
              workspace: widget.repository,
            ),
            initial: current,
          ),
        );
        if (mounted) widget.repository.refresh();
      }
    } on ApiError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              Icons.circle,
              color: scheduleSwatches[item['color']] ?? Colors.grey,
              semanticLabel: trainingColors[item['color']] ?? 'Цвет неизвестен',
            ),
            title: Text(
              '${clockTime(item['starts_at'])}–${clockTime(item['ends_at'])} · ${item['subject_name']}',
            ),
            subtitle: Text(
              '${item['location']}\n${trainingStatuses[item['status']] ?? item['status']}',
            ),
            trailing: PopupMenuButton<String>(
              key: _menu,
              tooltip: 'Меню занятия: ${item['subject_name']}',
              enabled: !_busy,
              onSelected: _action,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Открыть')),
                PopupMenuItem(
                  value: 'edit',
                  enabled: canEditTraining(item),
                  child: const Text('Редактировать'),
                ),
                const PopupMenuItem(value: 'cancel', child: Text('Отмена')),
              ],
            ),
            onTap: _busy ? null : () => _action('open'),
            onLongPress: _busy
                ? null
                : () => _menu.currentState?.showButtonMenu(),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: errorMessage(_error!),
            ),
        ],
      ),
    );
  }
}

class SubjectsTab extends StatefulWidget {
  const SubjectsTab({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<SubjectsTab> createState() => _SubjectsTabState();
}

class _SubjectsTabState extends State<SubjectsTab> {
  String _resource = 'trainees', _query = '';
  bool _archived = false;
  @override
  Widget build(BuildContext context) => RecordListPane(
    repository: widget.repository,
    resource: _resource,
    query: {'q': _query, 'archived': _archived ? '1' : '0'},
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            labelText: 'Поиск по имени',
            prefixIcon: Icon(Icons.search),
          ),
          maxLength: 100,
          onChanged: (value) => setState(() => _query = value.trim()),
        ),
        DropdownButtonFormField<String>(
          initialValue: _resource,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Тип получателя'),
          items: const [
            DropdownMenuItem(value: 'trainees', child: Text('Клиенты')),
            DropdownMenuItem(value: 'training-groups', child: Text('Группы')),
          ],
          onChanged: (value) => setState(() => _resource = value!),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_archived ? 'Архив' : 'Активные'),
          value: _archived,
          onChanged: (value) => setState(() => _archived = value),
        ),
        FilledButton.icon(
          onPressed: () async {
            final resource = _resource;
            final id = await openWorkspace<int>(
              context,
              SubjectEditorScreen(
                repository: widget.repository,
                resource: resource,
              ),
            );
            if (context.mounted) {
              widget.repository.refresh();
              if (id != null) {
                await openWorkspace(
                  context,
                  SubjectDetailScreen(
                    repository: widget.repository,
                    resource: resource,
                    id: id,
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.add),
          label: Text(
            _resource == 'trainees' ? 'Добавить клиента' : 'Добавить группу',
          ),
        ),
        const SizedBox(height: 12),
      ],
    ),
    itemBuilder: (context, item) => Card(
      child: ListTile(
        title: Text(item['name'] as String),
        subtitle: Text(
          '${_resource == 'trainees' ? 'Возраст: ${item['age'] ?? 'не указан'}' : '${item['sport_type']} · ${item['age_range']}'}\n${item['level']} · ${item['goal']}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openWorkspace(
          context,
          SubjectDetailScreen(
            repository: widget.repository,
            resource: _resource,
            id: item['id'] as int,
          ),
        ),
      ),
    ),
  );
}

class PlansTab extends StatefulWidget {
  const PlansTab({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<PlansTab> createState() => _PlansTabState();
}

class _PlansTabState extends State<PlansTab> {
  String _status = '';
  @override
  Widget build(BuildContext context) => RecordListPane(
    repository: widget.repository,
    resource: 'training-plans',
    query: {if (_status.isNotEmpty) 'status': _status},
    header: Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Статус плана'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Все планы')),
              for (final entry in planStatuses.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _status = value!),
          ),
          const SizedBox(height: 12),
          const Text(
            'Новый план создаётся из карточки запланированного занятия без плана.',
          ),
        ],
      ),
    ),
    itemBuilder: (context, item) => Card(
      child: ListTile(
        title: Text(item['title'] as String),
        subtitle: Text(
          '${item['subject_name'] ?? item['scheduled_training']?['subject_name'] ?? 'Получатель не указан'}\n${localDate(item['starts_at'] ?? item['scheduled_training']?['starts_at'])}\n${planStatuses[item['status']] ?? item['status']} · ${item['source'] == 'manual'
              ? 'Вручную'
              : item['source'] == 'ai'
              ? 'ИИ'
              : item['source'] ?? 'Источник не указан'} · ${item['total_duration_minutes']} мин',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openWorkspace(
          context,
          PlanDetailScreen(
            repository: widget.repository,
            id: item['id'] as int,
          ),
        ),
      ),
    ),
  );
}
