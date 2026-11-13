import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../examples/domain/exercise_deck.dart';
import '../../exercises/data/exercise_repository.dart';
import '../../exercises/presentation/exercise_library_screen.dart';
import '../data/plan_draft.dart';
import '../data/workspace_repository.dart';
import 'workspace_widgets.dart';

class PlanEditorScreen extends StatefulWidget {
  const PlanEditorScreen({
    super.key,
    required this.repository,
    this.trainingId,
    this.initial,
  });
  final WorkspaceRepository repository;
  final int? trainingId;
  final Map<String, dynamic>? initial;
  @override
  State<PlanEditorScreen> createState() => _PlanEditorScreenState();
}

class _PlanEditorScreenState extends State<PlanEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _draft = widget.initial == null
      ? PlanDraft()
      : PlanDraft.fromJson(widget.initial!);
  Map<String, String> _errors = {};
  bool _busy = false, _uncertain = false;
  String? _message;
  Future<void> _save() async {
    if (_busy || _uncertain || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _errors = {};
      _message = null;
    });
    try {
      final body = _draft.toJson(
        scheduledTrainingId: widget.initial == null ? widget.trainingId : null,
      );
      final result = await widget.repository.save(
        'training-plans',
        body,
        id: widget.initial?['id'] as int?,
      );
      if (mounted) Navigator.pop(context, result['id']);
    } on ApiError catch (error) {
      if (mounted) {
        setState(() {
          _message = error.message;
          _errors = Map.of(error.errors);
          _uncertain = error.statusCode == null || error.statusCode! >= 500;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _move(int i, int direction) => setState(() {
    final block = _draft.blocks.removeAt(i);
    _draft.blocks.insert(i + direction, block);
    _errors = {};
  });
  Widget _input(
    String key,
    String label,
    int limit, {
    bool required = false,
    int? min,
    int? max,
  }) => DraftInput(
    key: ValueKey((_draft, key)),
    gestureInput: min != null,
    field: key,
    label: label,
    values: _draft.values,
    limit: limit,
    required: required,
    min: min,
    max: max,
    enabled: !_busy && !_uncertain,
    errors: _errors,
    onChanged: () => setState(() => _errors.remove(key)),
  );
  @override
  Widget build(BuildContext context) {
    final locked = _busy || _uncertain;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.initial == null ? 'Новый план' : 'Редактировать план',
          ),
        ),
        body: editorBody(
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _input('title', 'Название плана', 255, required: true),
                _input('goal', 'Цель плана', 5000, required: true),
                _input(
                  'total_duration_minutes',
                  'Общая длительность, минут',
                  4,
                  required: true,
                  min: 1,
                  max: 1440,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _draft.values['status'],
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Статус',
                    errorText: _errors['status'],
                  ),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('Черновик')),
                    DropdownMenuItem(
                      value: 'approved',
                      child: Text('Утверждён'),
                    ),
                  ],
                  onChanged: locked
                      ? null
                      : (value) => setState(() {
                          _draft.values['status'] = value!;
                          _errors.remove('status');
                        }),
                ),
                const SizedBox(height: 16),
                _input('notes', 'Заметки к плану', 10000),
                Text(
                  'Сумма длительностей блоков: ${_draft.blockMinutes} мин (справочно).',
                ),
                const Text(
                  'Порядок блоков и упражнений задаётся кнопками вверх/вниз. Изменения отправляются одним сохранением плана.',
                ),
                if (_errors['blocks'] != null) errorMessage(_errors['blocks']!),
                for (var i = 0; i < _draft.blocks.length; i++)
                  Card(
                    key: ObjectKey(_draft.blocks[i]),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Блок ${i + 1}: ${_draft.blocks[i].values['name'] ?? 'Без названия'}',
                          ),
                          Text(
                            '${_draft.blocks[i].values['duration_minutes'] ?? ''} мин; упражнений: ${_draft.blocks[i].exercises.length}',
                          ),
                          for (final entry in _errors.entries.where(
                            (e) => e.key.startsWith('blocks.$i.'),
                          ))
                            errorMessage(entry.value),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed: locked
                                    ? null
                                    : () async {
                                        await openWorkspace(
                                          context,
                                          _BlockEditor(
                                            repository: widget.repository,
                                            block: _draft.blocks[i],
                                            errors: {
                                              for (final entry
                                                  in _errors.entries.where(
                                                    (e) => e.key.startsWith(
                                                      'blocks.$i.',
                                                    ),
                                                  ))
                                                entry.key.substring(
                                                  'blocks.$i.'.length,
                                                ): entry.value,
                                            },
                                          ),
                                        );
                                        if (mounted) {
                                          setState(
                                            () => _errors.removeWhere(
                                              (key, _) =>
                                                  key.startsWith('blocks.$i.'),
                                            ),
                                          );
                                        }
                                      },
                                child: const Text('Открыть блок'),
                              ),
                              IconButton(
                                tooltip: 'Поднять блок ${i + 1}',
                                onPressed: locked || i == 0
                                    ? null
                                    : () => _move(i, -1),
                                icon: const Icon(Icons.arrow_upward),
                              ),
                              IconButton(
                                tooltip: 'Опустить блок ${i + 1}',
                                onPressed:
                                    locked || i == _draft.blocks.length - 1
                                    ? null
                                    : () => _move(i, 1),
                                icon: const Icon(Icons.arrow_downward),
                              ),
                              IconButton(
                                tooltip: 'Удалить блок ${i + 1}',
                                onPressed: locked
                                    ? null
                                    : () => setState(() {
                                        _draft.blocks.removeAt(i);
                                        _errors = {};
                                      }),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: locked || _draft.blocks.length >= 20
                      ? null
                      : () =>
                            setState(() => _draft.blocks.add(PlanBlockDraft())),
                  child: const Text('Добавить блок'),
                ),
                if (_message != null) errorMessage(_message!),
                if (_uncertain) uncertainMessage(context),
                FilledButton(
                  onPressed: locked ? null : _save,
                  child: Text(_busy ? 'Сохраняем…' : 'Сохранить план'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockEditor extends StatefulWidget {
  const _BlockEditor({
    required this.repository,
    required this.block,
    required this.errors,
  });
  final WorkspaceRepository repository;
  final PlanBlockDraft block;
  final Map<String, String> errors;
  @override
  State<_BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<_BlockEditor> {
  final _form = GlobalKey<FormState>();
  late final _errors = Map<String, String>.of(widget.errors);
  void _move(int i, int direction) => setState(() {
    final exercise = widget.block.exercises.removeAt(i);
    widget.block.exercises.insert(i + direction, exercise);
    _errors.clear();
  });
  Widget _input(
    String field,
    String label,
    int limit, {
    bool required = false,
    int? min,
    int? max,
  }) => DraftInput(
    key: ValueKey((widget.block, field)),
    gestureInput: min != null,
    field: field,
    label: label,
    values: widget.block.values,
    limit: limit,
    required: required,
    min: min,
    max: max,
    errors: _errors,
    onChanged: () => setState(() => _errors.remove(field)),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Блок плана')),
    body: editorBody(
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Изменения остаются в черновике. На сервер отправляются кнопкой «Сохранить план».',
            ),
            const SizedBox(height: 16),
            _input('name', 'Название блока', 255, required: true),
            _input(
              'duration_minutes',
              'Длительность блока, минут',
              4,
              required: true,
              min: 1,
              max: 1440,
            ),
            _input('notes', 'Заметки к блоку', 5000),
            for (var i = 0; i < widget.block.exercises.length; i++)
              Card(
                key: ObjectKey(widget.block.exercises[i]),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Упражнение ${i + 1}: ${widget.block.exercises[i].values['name'] ?? 'Без названия'}',
                      ),
                      for (final entry in _errors.entries.where(
                        (e) => e.key.startsWith('exercises.$i.'),
                      ))
                        errorMessage(entry.value),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () async {
                              await openWorkspace(
                                context,
                                _ExerciseEditor(
                                  draft: widget.block.exercises[i],
                                  errors: {
                                    for (final entry in _errors.entries.where(
                                      (e) => e.key.startsWith('exercises.$i.'),
                                    ))
                                      entry.key.substring(
                                        'exercises.$i.'.length,
                                      ): entry.value,
                                  },
                                ),
                              );
                              if (mounted) {
                                setState(
                                  () => _errors.removeWhere(
                                    (key, _) => key.startsWith('exercises.$i.'),
                                  ),
                                );
                              }
                            },
                            child: const Text('Редактировать упражнение'),
                          ),
                          IconButton(
                            tooltip: 'Поднять упражнение ${i + 1}',
                            onPressed: i == 0 ? null : () => _move(i, -1),
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'Опустить упражнение ${i + 1}',
                            onPressed: i == widget.block.exercises.length - 1
                                ? null
                                : () => _move(i, 1),
                            icon: const Icon(Icons.arrow_downward),
                          ),
                          IconButton(
                            tooltip: 'Удалить упражнение ${i + 1}',
                            onPressed: () => setState(() {
                              widget.block.exercises.removeAt(i);
                              _errors.clear();
                            }),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (widget.block.exercises.length < 50) ...[
              OutlinedButton(
                onPressed: () async {
                  final draft = PlanExerciseDraft();
                  widget.block.exercises.add(draft);
                  await openWorkspace(
                    context,
                    _ExerciseEditor(draft: draft, errors: const {}),
                  );
                  if (mounted) setState(() {});
                },
                child: const Text('Добавить вручную'),
              ),
              OperationButton(
                label: 'Добавить из библиотеки',
                run: () async {
                  final library = ExerciseRepository(widget.repository.auth);
                  final selected = await openWorkspace<Exercise>(
                    context,
                    ExerciseLibraryScreen(
                      repository: library,
                      deck: ExerciseDeck(),
                      select: true,
                    ),
                  );
                  if (selected == null) return;
                  final full = await library.find(selected.id);
                  if (mounted) {
                    setState(
                      () => widget.block.exercises.add(
                        PlanExerciseDraft.fromExercise(full),
                      ),
                    );
                  }
                },
              ),
            ] else
              const Text('В блоке уже 50 упражнений.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) Navigator.pop(context);
              },
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ExerciseEditor extends StatefulWidget {
  const _ExerciseEditor({required this.draft, required this.errors});
  final PlanExerciseDraft draft;
  final Map<String, String> errors;
  @override
  State<_ExerciseEditor> createState() => _ExerciseEditorState();
}

class _ExerciseEditorState extends State<_ExerciseEditor> {
  final _form = GlobalKey<FormState>();
  late final _errors = Map<String, String>.of(widget.errors);
  Widget _input(
    String field,
    String label,
    int limit, {
    bool required = false,
    int? min,
    int? max,
  }) => DraftInput(
    key: ValueKey((widget.draft, field)),
    gestureInput: min != null,
    field: field,
    label: label,
    values: widget.draft.values,
    limit: limit,
    required: required,
    min: min,
    max: max,
    errors: _errors,
    onChanged: () => setState(() => _errors.remove(field)),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Упражнение в плане')),
    body: editorBody(
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.draft.exerciseId == null
                  ? 'Ручное упражнение'
                  : 'Упражнение из библиотеки',
            ),
            const Text('Изменения остаются в черновике плана.'),
            const SizedBox(height: 16),
            _input('name', 'Название упражнения', 255, required: true),
            _input('description', 'Описание', 10000),
            _input(
              'duration_minutes',
              'Длительность, минут (необязательно)',
              4,
              min: 1,
              max: 1440,
            ),
            _input('sets', 'Подходы (необязательно)', 3, min: 1, max: 100),
            _input('repetitions', 'Повторения, например 8–12', 100),
            _input(
              'rest_seconds',
              'Отдых, секунд (необязательно)',
              4,
              min: 0,
              max: 3600,
            ),
            _input('notes', 'Заметки к упражнению', 5000),
            if (_errors['exercise_id'] != null)
              errorMessage(_errors['exercise_id']!),
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) Navigator.pop(context);
              },
              child: const Text('Готово'),
            ),
          ],
        ),
      ),
    ),
  );
}
