import 'package:flutter/material.dart';

import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'plan_screens.dart';
import 'plan_editor_screen.dart';
import 'workspace_widgets.dart';

class PlanListScreen extends StatefulWidget {
  const PlanListScreen({super.key, required this.repository});
  final WorkspaceRepository repository;
  @override
  State<PlanListScreen> createState() => _PlanListScreenState();
}

class _PlanListScreenState extends State<PlanListScreen> {
  String _status = '';
  @override
  void initState() {
    super.initState();
    _status =
        PageStorage.maybeOf(context)
                ?.readState(context, identifier: 'plan-status')
            as String? ??
        '';
  }

  Future<void> _create() async {
    final trainings = (await widget.repository.all(
      'scheduled-trainings',
      query: {'status': 'planned'},
    )).where((item) => item['training_plan'] == null).toList();
    if (!mounted) return;
    if (trainings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Сначала добавьте запланированное занятие без плана.'),
        ),
      );
      return;
    }
    final id = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .7,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionHeading(
              title: 'Выберите занятие',
              description: 'План будет связан с этим занятием',
            ),
            for (final training in trainings)
              ListTile(
                title: Text(training['subject_name'] as String),
                subtitle: Text(localDate(training['starts_at'])),
                onTap: () => Navigator.pop(context, training['id'] as int),
              ),
          ],
        ),
      ),
    );
    if (!mounted || id == null) return;
    final planId = await openWorkspace<int>(
      context,
      PlanEditorScreen(repository: widget.repository, trainingId: id),
      routeName: '/training-plans/new',
    );
    if (!mounted) return;
    widget.repository.refresh();
    if (planId != null) {
      await openWorkspace(
        context,
        PlanDetailScreen(repository: widget.repository, id: planId),
        routeName: '/training-plans/$planId',
      );
    }
  }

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
          const SectionHeading(
            description: 'Структура занятия, нагрузка и результаты',
          ),
          OperationButton(label: 'Создать план', run: _create),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Статус плана'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Все планы')),
              for (final entry in planStatuses.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) {
              PageStorage.maybeOf(context)
                  ?.writeState(context, value, identifier: 'plan-status');
              setState(() => _status = value!);
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
    itemBuilder: (context, item) => Card(
      child: ListTile(
        title: Text(item['title'] as String),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item['subject_name'] ?? item['scheduled_training']?['subject_name'] ?? 'Получатель не указан'}',
            ),
            Text(
              localDate(
                item['starts_at'] ?? item['scheduled_training']?['starts_at'],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  planStatuses[item['status']] ?? '${item['status']}',
                ),
                StatusBadge(
                  item['source'] == 'manual'
                      ? 'Вручную'
                      : item['source'] == 'ai'
                      ? 'ИИ'
                      : '${item['source']}',
                ),
                StatusBadge('${item['total_duration_minutes']} мин'),
              ],
            ),
          ],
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
