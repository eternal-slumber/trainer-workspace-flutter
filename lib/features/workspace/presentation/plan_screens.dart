import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'plan_editor_screen.dart';
import 'workspace_widgets.dart';

String localDate(Object? value) {
  final date = DateTime.tryParse('$value')?.toLocal();
  if (date == null) return 'Дата не указана';
  String two(int number) => '$number'.padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year} ${two(date.hour)}:${two(date.minute)}';
}

class PlanDetailScreen extends StatelessWidget {
  const PlanDetailScreen({
    super.key,
    required this.repository,
    required this.id,
  });
  final WorkspaceRepository repository;
  final int id;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('План тренировки')),
    body: RecordView(
      repository: repository,
      resource: 'training-plans',
      id: id,
      builder: (context, plan) {
        final training = plan['scheduled_training'] as Map<String, dynamic>?;
        final editable =
            const ['draft', 'approved'].contains(plan['status']) &&
            training?['status'] == 'planned';
        final note = plan['training_note'] as Map<String, dynamic>?;
        return editorBody(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                plan['title'] as String,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              recordField(
                'Статус',
                planStatuses[plan['status']] ?? plan['status'],
              ),
              recordField(
                'Получатель',
                plan['subject_name'] ?? training?['subject_name'],
              ),
              recordField(
                'Дата',
                localDate(training?['starts_at'] ?? plan['starts_at']),
              ),
              recordField(
                'Длительность',
                '${plan['total_duration_minutes']} мин',
              ),
              recordField(
                'Источник',
                plan['source'] == 'manual'
                    ? 'Вручную'
                    : plan['source'] == 'ai'
                    ? 'ИИ'
                    : plan['source'],
              ),
              recordField('Цель', plan['goal']),
              recordField('Заметки к плану', plan['notes']),
              if (plan['warnings'] is List &&
                  (plan['warnings'] as List).isNotEmpty)
                recordField('Предупреждения', plan['warnings']),
              if (plan['ai_reasoning'] != null)
                recordField('Обоснование ИИ', plan['ai_reasoning']),
              for (final block in orderedRecords(plan['blocks'] as List?))
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          block['name'] as String,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text('${block['duration_minutes']} мин'),
                        if (block['notes'] != null)
                          recordField('Заметки к блоку', block['notes']),
                        if ((block['exercises'] as List).isEmpty)
                          const Text('Упражнений нет.'),
                        for (final exercise in orderedRecords(
                          block['exercises'] as List,
                        ))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exercise['name'] as String,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                if (exercise['description'] != null)
                                  recordField(
                                    'Описание',
                                    exercise['description'],
                                  ),
                                recordField(
                                  'Длительность, минут',
                                  exercise['duration_minutes'],
                                ),
                                recordField('Подходы', exercise['sets']),
                                recordField(
                                  'Повторения',
                                  exercise['repetitions'],
                                ),
                                recordField(
                                  'Отдых, секунд',
                                  exercise['rest_seconds'],
                                ),
                                if (exercise['notes'] != null)
                                  recordField('Заметки', exercise['notes']),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (editable) ...[
                OutlinedButton(
                  onPressed: () async {
                    await openWorkspace(
                      context,
                      PlanEditorScreen(repository: repository, initial: plan),
                    );
                    if (context.mounted) repository.refresh();
                  },
                  child: const Text('Редактировать план'),
                ),
                OperationButton(
                  label: 'Завершить план',
                  confirm: 'План и занятие будут завершены. Вернуть их в запланированные нельзя.',
                  run: () async {
                    await repository.completePlan(id);
                  },
                ),
              ] else if (plan['status'] != 'completed')
                const Text(
                  'План доступен только для просмотра в текущем статусе.',
                ),
              if (plan['status'] == 'completed') ...[
                const SizedBox(height: 24),
                Text(
                  'Заметка по результатам',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (note != null) ...[
                  recordField(
                    'Интенсивность',
                    intensityLabels[note['intensity']] ?? note['intensity'],
                  ),
                  recordField(
                    'Результат',
                    resultLabels[note['result']] ?? note['result'],
                  ),
                  recordField('Метки', note['tags']),
                  recordField('Заметка', note['note']),
                ] else
                  const Text('Заметка пока не добавлена.'),
                if (note == null || note['id'] is int)
                  OutlinedButton(
                    onPressed: () async {
                      await openWorkspace(
                        context,
                        NoteEditorScreen(
                          repository: repository,
                          planId: id,
                          initial: note,
                        ),
                      );
                      if (context.mounted) repository.refresh();
                    },
                    child: Text(
                      note == null
                          ? 'Добавить заметку'
                          : 'Редактировать заметку',
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.repository,
    required this.planId,
    this.initial,
  });
  final WorkspaceRepository repository;
  final int planId;
  final Map<String, dynamic>? initial;
  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _form = GlobalKey<FormState>();
  final _tag = TextEditingController();
  late final _values = {
    for (final key in ['intensity', 'result', 'note'])
      key: widget.initial?[key]?.toString() ?? '',
  };
  late final _tags = List<String>.from(widget.initial?['tags'] as List? ?? []);
  Map<String, String> _errors = {};
  String? _message;
  bool _busy = false, _uncertain = false;
  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _addTag() {
    final text = _tag.text.trim();
    setState(() {
      if (text.isEmpty || text.length > 100 || _tags.length >= 20) {
        _errors['tags'] = 'До 20 меток по 1–100 символов.';
        return;
      }
      if (!_tags.contains(text)) _tags.add(text);
      _tag.clear();
      _errors.remove('tags');
    });
  }

  Future<void> _save() async {
    if (_busy || _uncertain || !_form.currentState!.validate()) return;
    if (_tag.text.trim().isNotEmpty) {
      setState(() => _message = 'Добавьте введённую метку или очистите поле.');
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
      _message = null;
    });
    bool sending = false;
    try {
      final body = noteBody(_values, tags: _tags);
      final current = await widget.repository.record(
        'training-plans',
        widget.planId,
      );
      final existing = current['training_note'] as Map<String, dynamic>?;
      if (current['status'] != 'completed' ||
          widget.initial == null && existing != null ||
          widget.initial != null && existing?['id'] != widget.initial!['id']) {
        throw const ApiError(
          'Состояние плана изменилось. Вернитесь в карточку и обновите данные.',
          statusCode: 409,
        );
      }
      sending = true;
      if (existing == null) {
        await widget.repository.createNote(widget.planId, body);
      } else {
        await widget.repository.save(
          'training-notes',
          body,
          id: existing['id'] as int,
        );
      }
      if (mounted) Navigator.pop(context);
    } on ApiError catch (error) {
      if (mounted) {
        setState(() {
          _errors = Map.of(error.errors);
          _message = error.message;
          _uncertain =
              sending && (error.statusCode == null || error.statusCode! >= 500);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _choice(
    String field,
    String label,
    Map<String, String> options,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DropdownButtonFormField<String>(
      initialValue: options.containsKey(_values[field]) ? _values[field] : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, errorText: _errors[field]),
      items: [
        for (final entry in options.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      validator: (value) => value == null ? 'Выберите значение.' : null,
      onChanged: _busy || _uncertain
          ? null
          : (value) => setState(() {
              _values[field] = value!;
              _errors.remove(field);
            }),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final locked = _busy || _uncertain;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Заметка по результатам')),
        body: editorBody(
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _choice('intensity', 'Интенсивность', intensityLabels),
                _choice('result', 'Результат', resultLabels),
                DraftInput(
                  field: 'note',
                  label: 'Заметка',
                  values: _values,
                  limit: 20000,
                  required: true,
                  enabled: !locked,
                  errors: _errors,
                  onChanged: () => setState(() => _errors.remove('note')),
                ),
                TextField(
                  controller: _tag,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Новая метка'),
                  onSubmitted: (_) => _addTag(),
                ),
                OutlinedButton(
                  onPressed: locked ? null : _addTag,
                  child: const Text('Добавить метку'),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final tag in _tags)
                      InputChip(
                        label: Text(tag),
                        onDeleted: locked
                            ? null
                            : () => setState(() => _tags.remove(tag)),
                      ),
                  ],
                ),
                for (final entry in _errors.entries.where(
                  (e) => e.key == 'tags' || e.key.startsWith('tags.'),
                ))
                  errorMessage(entry.value),
                if (_message != null) errorMessage(_message!),
                if (_uncertain) uncertainMessage(context),
                FilledButton(
                  onPressed: locked ? null : _save,
                  child: Text(_busy ? 'Сохраняем…' : 'Сохранить заметку'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
