import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../workspace/presentation/workspace_widgets.dart';
import '../data/exercise_repository.dart';

class ExerciseEditorScreen extends StatefulWidget {
  const ExerciseEditorScreen({
    super.key,
    required this.repository,
    this.initial,
  });
  final ExerciseRepository repository;
  final Exercise? initial;
  @override
  State<ExerciseEditorScreen> createState() => _ExerciseEditorScreenState();
}

class _ExerciseEditorScreenState extends State<ExerciseEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _values = <String, String>{
    'name': widget.initial?.name ?? '',
    'description': widget.initial?.description ?? '',
    'goal': widget.initial?.goal ?? '',
    'difficulty': widget.initial?.difficulty ?? 'Средняя',
    'equipment': widget.initial?.equipment ?? '',
    'duration_minutes': widget.initial?.durationMinutes?.toString() ?? '',
    'muscle_groups': widget.initial?.muscleGroups.join(', ') ?? '',
    'load_type': widget.initial?.loadType ?? '',
    'movement_pattern': widget.initial?.movementPattern ?? '',
    'contraindications': widget.initial?.contraindications ?? '',
    'age_min': widget.initial?.ageMin?.toString() ?? '',
    'age_max': widget.initial?.ageMax?.toString() ?? '',
    'tags': widget.initial?.tags.join(', ') ?? '',
  };
  Map<String, String> _errors = {};
  String? _message;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _errors = {};
      _message = null;
    });
    try {
      final saved = await widget.repository.saveDemo(
        _values,
        id: widget.initial?.id,
      );
      if (mounted) Navigator.pop(context, saved.id);
    } on ApiError catch (error) {
      if (mounted) {
        setState(() {
          _errors = error.errors;
          _message = error.message;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _input(
    String field,
    String label,
    int limit, {
    bool required = false,
    int? max,
  }) => DraftInput(
    field: field,
    label: label,
    values: _values,
    limit: limit,
    required: required,
    min: max == null ? null : 1,
    max: max,
    errors: _errors,
    enabled: !_saving,
    onChanged: () => setState(() => _errors.remove(field)),
  );

  Widget _select(String field, String label, Map<String, String> options) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          initialValue: _values[field],
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            errorText: _errors[field],
          ),
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: _saving
              ? null
              : (value) => setState(() {
                  _values[field] = value!;
                  _errors.remove(field);
                }),
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null
              ? 'Новое упражнение'
              : 'Редактировать упражнение',
        ),
      ),
      body: editorBody(
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Личное упражнение · изменения сохраняются в демосеансе',
              ),
              const SizedBox(height: 20),
              _input('name', 'Название', 255, required: true),
              _input('description', 'Описание', 10000, required: true),
              _input('goal', 'Цель упражнения', 255, required: true),
              _select('difficulty', 'Сложность', {
                for (final value in ['Лёгкая', 'Средняя', 'Высокая'])
                  value: value,
              }),
              _input('equipment', 'Инвентарь', 255),
              _input('duration_minutes', 'Длительность, минут', 3, max: 480),
              _input('muscle_groups', 'Группы мышц через запятую', 2000),
              _select('load_type', 'Тип нагрузки', {
                '': 'Не указан',
                ...loadTypeLabels,
              }),
              _select('movement_pattern', 'Движение', {
                '': 'Не указано',
                ...movementLabels,
              }),
              _input('age_min', 'Минимальный возраст', 3, max: 120),
              _input('age_max', 'Максимальный возраст', 3, max: 120),
              _input('tags', 'Метки через запятую', 2000),
              _input('contraindications', 'Противопоказания', 5000),
              if (_message != null) errorMessage(_message!),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Сохраняем…' : 'Сохранить упражнение'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
