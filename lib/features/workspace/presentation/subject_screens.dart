import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'plan_screens.dart';
import 'workspace_widgets.dart';

class SubjectEditorScreen extends StatefulWidget {
  const SubjectEditorScreen({
    super.key,
    required this.repository,
    required this.resource,
    this.initial,
  });
  final WorkspaceRepository repository;
  final String resource;
  final Map<String, dynamic>? initial;
  @override
  State<SubjectEditorScreen> createState() => _SubjectEditorScreenState();
}

class _SubjectEditorScreenState extends State<SubjectEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _values = {
    for (final key in [
      'name',
      'age',
      'sport_type',
      'age_range',
      'level',
      'goal',
      'restrictions',
      'notes',
    ])
      key: widget.initial?[key]?.toString() ?? '',
  };
  Map<String, String> _errors = {};
  String? _message;
  bool _busy = false, _uncertain = false;
  Future<void> _save() async {
    if (_busy || _uncertain || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errors = {};
      _message = null;
    });
    try {
      final record = await widget.repository.save(
        widget.resource,
        subjectBody(widget.resource, _values),
        id: widget.initial?['id'] as int?,
      );
      if (mounted) Navigator.pop(context, record['id']);
    } on ApiError catch (error) {
      if (mounted) {
        setState(() {
          _errors = Map.of(error.errors);
          _message = error.message;
          _uncertain = error.statusCode == null || error.statusCode! >= 500;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _input(
    String key,
    String label,
    int limit, {
    bool required = false,
    int? min,
    int? max,
  }) => DraftInput(
    field: key,
    label: label,
    values: _values,
    limit: limit,
    required: required,
    min: min,
    max: max,
    enabled: !_busy && !_uncertain,
    errors: _errors,
    onChanged: () => setState(() => _errors.remove(key)),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.initial == null ? 'Добавить' : 'Редактировать'} ${widget.resource == 'trainees' ? 'клиента' : 'группу'}',
        ),
      ),
      body: editorBody(
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _input('name', 'Имя / название', 255, required: true),
              if (widget.resource == 'trainees')
                _input('age', 'Возраст (необязательно)', 3, min: 1, max: 120),
              if (widget.resource == 'training-groups') ...[
                _input('sport_type', 'Вид спорта', 255, required: true),
                _input('age_range', 'Возрастной диапазон', 100, required: true),
              ],
              _input('level', 'Уровень подготовки', 100, required: true),
              _input('goal', 'Цель', 5000, required: true),
              _input('restrictions', 'Ограничения', 5000),
              _input('notes', 'Заметки', 10000),
              if (_message != null) errorMessage(_message!),
              if (_uncertain) uncertainMessage(context),
              FilledButton(
                onPressed: _busy || _uncertain ? null : _save,
                child: Text(_busy ? 'Сохраняем…' : 'Сохранить'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SubjectDetailScreen extends StatelessWidget {
  const SubjectDetailScreen({
    super.key,
    required this.repository,
    required this.resource,
    required this.id,
  });
  final WorkspaceRepository repository;
  final String resource;
  final int id;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        resource == 'trainees' ? 'Карточка клиента' : 'Карточка группы',
      ),
    ),
    body: RecordView(
      repository: repository,
      resource: resource,
      id: id,
      builder: (context, record) {
        final archived = record['archived_at'] != null;
        return editorBody(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                record['name'] as String,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(
                archived ? 'В архиве. История сохранена.' : 'Активная запись',
              ),
              if (resource == 'trainees') recordField('Возраст', record['age']),
              if (resource == 'training-groups') ...[
                recordField('Вид спорта', record['sport_type']),
                recordField('Возрастной диапазон', record['age_range']),
              ],
              recordField('Уровень', record['level']),
              recordField('Цель', record['goal']),
              recordField('Ограничения', record['restrictions']),
              recordField('Заметки', record['notes']),
              if (repository.isDemo) ...[
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Память тренера',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        for (final memory
                            in record['agent_memories'] as List? ?? [])
                          Text('$memory'),
                        if ((record['agent_memories'] as List? ?? []).isEmpty)
                          const Text(
                            'Демонстрационный раздел. Записей пока нет.',
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () async {
                  await openWorkspace(
                    context,
                    SubjectEditorScreen(
                      repository: repository,
                      resource: resource,
                      initial: record,
                    ),
                  );
                  if (context.mounted) repository.refresh();
                },
                child: const Text('Редактировать'),
              ),
              if (!archived)
                OutlinedButton(
                  onPressed: () => openWorkspace(
                    context,
                    NewTrainingScreen(
                      repository: TrainingRepository(
                        repository.auth,
                        workspace: repository,
                      ),
                      initialSubject: TrainingSubject(
                        id,
                        record['name'] as String,
                        resource == 'trainees'
                            ? SubjectKind.trainee
                            : SubjectKind.group,
                      ),
                    ),
                  ),
                  child: const Text('Назначить занятие'),
                ),
              OperationButton(
                label: archived ? 'Восстановить' : 'В архив',
                confirm: archived ? null : 'Запись уйдёт в архив, история и существующие занятия сохранятся. Новые занятия назначать нельзя.',
                run: () async {
                  await repository.archive(resource, id, restore: archived);
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Последние завершённые планы',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if ((record['training_history'] as List? ?? []).isEmpty)
                const Text('Завершённых планов пока нет.'),
              for (final plan in (record['training_history'] as List? ?? []))
                ListTile(
                  title: Text(plan['title'] as String),
                  subtitle: Text('${plan['total_duration_minutes']} мин'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openWorkspace(
                    context,
                    PlanDetailScreen(
                      repository: repository,
                      id: plan['id'] as int,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
