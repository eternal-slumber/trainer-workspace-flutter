import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/training_repository.dart';

String trainingTime(BuildContext context, DateTime value) {
  final date = value.toLocal();
  final labels = MaterialLocalizations.of(context);
  return '${labels.formatMediumDate(date)} ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
}

class NewTrainingScreen extends StatefulWidget {
  const NewTrainingScreen({super.key, required this.repository});
  final TrainingRepository repository;

  @override
  State<NewTrainingScreen> createState() => _NewTrainingScreenState();
}

class _NewTrainingScreenState extends State<NewTrainingScreen> {
  final _form = GlobalKey<FormState>();
  final _duration = TextEditingController(text: '60');
  final _location = TextEditingController();
  final _notes = TextEditingController();
  var _kind = SubjectKind.trainee;
  TrainingSubject? _subject;
  var _start = DateTime.now();
  var _color = 'blue';
  List<TrainingSubject> _subjects = [];
  bool _loading = true, _saving = false, _uncertain = false, _checking = false;
  int _loadNumber = 0;
  ApiError? _loadError, _error;
  ScheduledTraining? _saved;
  bool get _locked => _saving || _uncertain || _checking;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final number = ++_loadNumber;
    setState(() {
      _loading = true;
      _loadError = null;
      _subject = null;
      _subjects = [];
    });
    try {
      final values = await widget.repository.subjects(_kind);
      if (mounted && number == _loadNumber) setState(() => _subjects = values);
    } on ApiError catch (error) {
      if (mounted && number == _loadNumber) setState(() => _loadError = error);
    } finally {
      if (mounted && number == _loadNumber) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date != null && mounted) {
      setState(() {
        _start = DateTime(
          date.year,
          date.month,
          date.day,
          _start.hour,
          _start.minute,
        );
        _error = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start),
    );
    if (time != null && mounted) {
      setState(() {
        _start = DateTime(
          _start.year,
          _start.month,
          _start.day,
          time.hour,
          time.minute,
        );
        _error = null;
      });
    }
  }

  Future<void> _save() async {
    if (_saving ||
        _uncertain ||
        _saved != null ||
        !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.repository.create(
        TrainingDraft(
          subject: _subject!,
          startsAt: _start,
          duration: _duration.text,
          location: _location.text,
          color: _color,
          notes: _notes.text,
        ),
      );
      if (mounted) setState(() => _saved = saved);
    } on ApiError catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _uncertain = error.statusCode == null || error.statusCode! >= 500;
      });
      if (error.statusCode == 422 &&
          (error.errors.containsKey('trainee_id') ||
              error.errors.containsKey('training_group_id'))) {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _checkList() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final items = await widget.repository.forDay(_start);
      if (!mounted) return;
      final retry = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Занятия за выбранный день'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Если занятие уже появилось, закройте форму. Повторная отправка может создать дубликат.',
                  ),
                  const SizedBox(height: 16),
                  if (items.isEmpty) const Text('Занятий за этот день нет.'),
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        '№${item.id}: ${item.subjectName}\n${trainingTime(context, item.startsAt)} — ${trainingTime(context, item.endsAt)}\n${item.location}',
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Закрыть'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Разрешить повторное сохранение'),
            ),
          ],
        ),
      );
      if (retry == true && mounted) {
        setState(() {
          _uncertain = false;
          _error = null;
        });
      }
    } on ApiError catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  @override
  void dispose() {
    _duration.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    return PopScope(
      canPop: !_saving && !_checking,
      child: Scaffold(
        appBar: AppBar(title: const Text('Новое занятие')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: saved != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.repository.isDemo
                                ? 'Занятие создано на устройстве'
                                : 'Занятие создано',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 16),
                          Text('№${saved.id} — ${saved.subjectName}'),
                          Text(
                            'Начало: ${trainingTime(context, saved.startsAt)}',
                          ),
                          Text(
                            'Окончание: ${trainingTime(context, saved.endsAt)}',
                          ),
                          Text('Место: ${saved.location}'),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: () {
                              _location.clear();
                              _notes.clear();
                              setState(() => _saved = null);
                            },
                            child: const Text('Создать ещё'),
                          ),
                        ],
                      )
                    : Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<SubjectKind>(
                              initialValue: _kind,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Тип получателя',
                              ),
                              items: [
                                for (final kind in SubjectKind.values)
                                  DropdownMenuItem(
                                    value: kind,
                                    child: Text(kind.label),
                                  ),
                              ],
                              onChanged: _locked
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _kind = value!;
                                        _error = null;
                                      });
                                      _load();
                                    },
                            ),
                            const SizedBox(height: 16),
                            if (_loading) const LinearProgressIndicator(),
                            if (_loadError != null) ...[
                              _message(_loadError!.message),
                              OutlinedButton(
                                onPressed: _load,
                                child: const Text('Повторить загрузку'),
                              ),
                            ] else if (!_loading && _subjects.isEmpty)
                              const Text(
                                'Активных получателей нет. Создайте клиента или группу в веб-версии.',
                              ),
                            DropdownButtonFormField<int>(
                              key: ValueKey('$_kind:$_loadNumber'),
                              initialValue: _subject?.id,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Получатель',
                                errorText: _error?.errors[_kind.field],
                              ),
                              items: [
                                for (final value in _subjects)
                                  DropdownMenuItem(
                                    value: value.id,
                                    child: Text(value.name),
                                  ),
                              ],
                              onChanged: _locked || _loading
                                  ? null
                                  : (id) => setState(() {
                                      _subject = _subjects.firstWhere(
                                        (s) => s.id == id,
                                      );
                                      _error = null;
                                    }),
                              validator: (_) => _subject == null
                                  ? 'Выберите активного получателя.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton(
                              onPressed: _locked ? null : _pickDate,
                              child: Text(
                                'Дата: ${MaterialLocalizations.of(context).formatMediumDate(_start)}',
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: _locked ? null : _pickTime,
                              child: Text(
                                'Время: ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(_start), alwaysUse24HourFormat: true)}',
                              ),
                            ),
                            for (final key in ['starts_at', 'ends_at'])
                              if (_error?.errors[key] != null)
                                _message(_error!.errors[key]!),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _duration,
                              enabled: !_locked,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Длительность, минут (1–1440)',
                              ),
                              validator: TrainingDraft.validateDuration,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _location,
                              enabled: !_locked,
                              decoration: InputDecoration(
                                labelText: 'Место',
                                errorText: _error?.errors['location'],
                              ),
                              onChanged: (_) => setState(() => _error = null),
                              validator: (text) =>
                                  text == null || text.trim().isEmpty
                                  ? 'Укажите место.'
                                  : text.trim().length > 255
                                  ? 'Не более 255 символов.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: _color,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Цвет',
                                errorText: _error?.errors['color'],
                              ),
                              items: [
                                for (final entry in trainingColors.entries)
                                  DropdownMenuItem(
                                    value: entry.key,
                                    child: Text(entry.value),
                                  ),
                              ],
                              onChanged: _locked
                                  ? null
                                  : (value) => setState(() {
                                      _color = value!;
                                      _error = null;
                                    }),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _notes,
                              enabled: !_locked,
                              minLines: 2,
                              maxLines: 5,
                              decoration: InputDecoration(
                                labelText: 'Заметка (необязательно)',
                                errorText: _error?.errors['notes'],
                              ),
                              onChanged: (_) => setState(() => _error = null),
                              validator: (text) =>
                                  (text?.trim().length ?? 0) > 10000
                                  ? 'Не более 10000 символов.'
                                  : null,
                            ),
                            if (_error != null) _message(_error!.message),
                            if (_uncertain) ...[
                              _message(
                                'Результат отправки неизвестен: сервер мог сохранить занятие. Сначала проверьте список.',
                              ),
                              OutlinedButton(
                                onPressed: _checking ? null : _checkList,
                                child: Text(
                                  _checking
                                      ? 'Проверяем список…'
                                      : 'Проверить список за выбранный день',
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            FilledButton(
                              onPressed:
                                  _saving ||
                                      _uncertain ||
                                      _loading ||
                                      _loadError != null ||
                                      _subjects.isEmpty
                                  ? null
                                  : _save,
                              child: Text(_saving ? 'Сохраняем…' : 'Сохранить'),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
