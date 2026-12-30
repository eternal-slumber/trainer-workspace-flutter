import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../exercises/data/exercise_repository.dart';
import 'plan_draft.dart';
import 'workspace_validation.dart';

class WorkspacePage {
  const WorkspacePage(this.items, this.page, this.lastPage);
  final List<Map<String, dynamic>> items;
  final int page, lastPage;
}

class WorkspaceRepository extends ChangeNotifier {
  WorkspaceRepository(this.auth)
    : _epoch = auth.navigationEpoch,
      exercises = ExerciseRepository(auth) {
    _seed();
  }
  final AuthRepository auth;
  final ExerciseRepository exercises;
  final int _epoch;
  bool _disposed = false;
  int _nestedId = 100;
  final _data = <String, Map<int, Map<String, dynamic>>>{
    'trainees': {},
    'training-groups': {},
    'scheduled-trainings': {},
    'training-plans': {},
    'training-notes': {},
  };
  bool get isDemo => auth.isDemo;
  void refresh() {
    _check();
    notifyListeners();
  }

  void _check() {
    if (_disposed || auth.user == null || auth.navigationEpoch != _epoch) {
      throw const ApiError('Сеанс изменился. Откройте экран заново.');
    }
  }

  Map<String, dynamic> _get(String resource, int id) {
    final value = _data[resource]?[id];
    if (value == null) {
      throw const ApiError(
        'Запись недоступна. Обновите список.',
        statusCode: 404,
      );
    }
    return value;
  }

  Map<String, dynamic> _insert(String resource, Map<String, dynamic> body) {
    final records = _data[resource]!;
    final id = records.isEmpty
        ? 1
        : records.keys.reduce((a, b) => a > b ? a : b) + 1;
    return records[id] = {...body, 'id': id};
  }

  Map<String, dynamic> _schedule(Map<String, dynamic> record) {
    final resource = record['trainee_id'] != null
        ? 'trainees'
        : 'training-groups';
    final subject = _get(
      resource,
      (record['trainee_id'] ?? record['training_group_id']) as int,
    );
    final plans = _data['training-plans']!.values.where(
      (p) => p['scheduled_training_id'] == record['id'],
    );
    final plan = plans.isEmpty ? null : plans.first;
    return {
      ...record,
      'subject_name': subject['name'],
      'subject_type': resource == 'trainees' ? 'trainee' : 'training_group',
      'subject_archived_at': subject['archived_at'],
      'training_plan': plan == null
          ? null
          : {
              for (final key in ['id', 'title', 'status']) key: plan[key],
            },
    };
  }

  Map<String, dynamic> _plan(Map<String, dynamic> record) {
    final training = _schedule(
      _get('scheduled-trainings', record['scheduled_training_id'] as int),
    );
    final notes = _data['training-notes']!.values.where(
      (n) => n['training_plan_id'] == record['id'],
    );
    return {
      ...record,
      'subject_name': training['subject_name'],
      'starts_at': training['starts_at'],
      'trainee_id': training['trainee_id'],
      'training_group_id': training['training_group_id'],
      'scheduled_training': training,
      'training_note': notes.isEmpty ? null : notes.first,
    };
  }

  Map<String, dynamic> _view(String resource, Map<String, dynamic> record) {
    Map<String, dynamic> value = record;
    if (resource == 'scheduled-trainings') value = _schedule(record);
    if (resource == 'training-plans') value = _plan(record);
    if (subjectResources.contains(resource)) {
      final field = resource == 'trainees' ? 'trainee_id' : 'training_group_id';
      final history =
          _data['training-plans']!.values
              .where((p) {
                final training = _get(
                  'scheduled-trainings',
                  p['scheduled_training_id'] as int,
                );
                return p['status'] == 'completed' &&
                    training[field] == record['id'];
              })
              .map(_plan)
              .toList()
            ..sort(
              (a, b) => (b['starts_at'] as String).compareTo(
                a['starts_at'] as String,
              ),
            );
      value = {...record, 'training_history': history.take(10).toList()};
    }
    return validateRecord(
      resource,
      jsonDecode(jsonEncode(value)) as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> record(String resource, int id) async {
    _check();
    if (isDemo) return _view(resource, _get(resource, id));
    final value = await auth.workspaceRequest('GET', resource, id: id);
    _check();
    final result = validateRecord(resource, value, full: true);
    if (result['id'] != id) throw const ApiError('API вернул другую запись.');
    return result;
  }

  Future<WorkspacePage> page(
    String resource, {
    Map<String, String> query = const {},
    int page = 1,
  }) async {
    _check();
    if (!_data.containsKey(resource) ||
        resource == 'training-notes' ||
        page < 1) {
      throw ArgumentError('Неверная коллекция или страница.');
    }
    if ((query['q']?.trim().length ?? 0) > 100) {
      throw const ApiError('Поиск — не более 100 символов.');
    }
    if (!isDemo) {
      final response = await auth.workspaceRequest(
        'GET',
        resource,
        query: {...query, 'page': '$page', 'per_page': '20'},
      );
      _check();
      if (response
          case {
            'data': final List data,
            'meta': {
              'current_page': final int current,
              'last_page': final int last,
            },
          }
          when current == page && last >= page) {
        if (data.isEmpty && current < last) {
          throw const ApiError('API вернул неполный список.');
        }
        final ids = <int>{};
        final result = <Map<String, dynamic>>[];
        for (final raw in data) {
          if (raw is! Map<String, dynamic>) {
            throw const ApiError('Некорректная запись списка.');
          }
          final item = validateRecord(resource, raw);
          if (ids.add(item['id'] as int)) result.add(item);
        }
        return WorkspacePage(result, current, last);
      }
      throw const ApiError('Некорректная пагинация API.');
    }
    var values = _data[resource]!.values.map((v) => _view(resource, v)).where((
      v,
    ) {
      if (subjectResources.contains(resource)) {
        final archived = query['archived'] == '1';
        if ((v['archived_at'] != null) != archived) return false;
        if (!(v['name'] as String).toLowerCase().contains(
          (query['q'] ?? '').trim().toLowerCase(),
        )) {
          return false;
        }
      }
      if (resource == 'scheduled-trainings') {
        final start = DateTime.parse(v['starts_at']);
        if (query['from'] != null &&
            start.isBefore(DateTime.parse(query['from']!))) {
          return false;
        }
        if (query['to'] != null &&
            !start.isBefore(DateTime.parse(query['to']!))) {
          return false;
        }
        for (final key in ['trainee_id', 'training_group_id']) {
          if (query[key] != null && '${v[key]}' != query[key]) return false;
        }
      }
      return query['status'] == null || query['status'] == v['status'];
    }).toList();
    values.sort((a, b) {
      final key = resource == 'scheduled-trainings'
          ? 'starts_at'
          : subjectResources.contains(resource)
          ? 'name'
          : 'title';
      final comparison = '${a[key]}'.compareTo('${b[key]}');
      return comparison != 0
          ? comparison
          : (a['id'] as int).compareTo(b['id'] as int);
    });
    final last = values.isEmpty ? 1 : (values.length / 20).ceil();
    return WorkspacePage(
      values.skip((page - 1) * 20).take(20).toList(),
      page,
      last,
    );
  }

  Future<List<Map<String, dynamic>>> all(
    String resource, {
    Map<String, String> query = const {},
  }) async {
    final result = <Map<String, dynamic>>[];
    final ids = <int>{};
    for (var index = 1; ; index++) {
      final value = await page(resource, query: query, page: index);
      for (final item in value.items) {
        if (ids.add(item['id'] as int)) result.add(item);
      }
      if (value.page == value.lastPage) {
        if (resource == 'scheduled-trainings') {
          result.sort(
            (a, b) =>
                DateTime.parse(a['starts_at'])
                    .compareTo(DateTime.parse(b['starts_at'])),
          );
        }
        return result;
      }
    }
  }

  Map<String, dynamic> _prepare(
    String resource,
    Map<String, dynamic> body, {
    bool creating = false,
  }) {
    if (subjectResources.contains(resource)) {
      return subjectBody(resource, {
        for (final entry in body.entries)
          entry.key: entry.value?.toString() ?? '',
      });
    }
    if (resource == 'training-plans') {
      if (body['blocks'] is! List) {
        throw const ApiError('Добавьте блоки плана.', statusCode: 422);
      }
      for (final block in body['blocks']) {
        if (block is! Map<String, dynamic> || block['exercises'] is! List) {
          throw const ApiError(
            'Некорректная структура блока.',
            statusCode: 422,
          );
        }
        for (final exercise in block['exercises']) {
          if (exercise is! Map<String, dynamic> ||
              exercise['exercise_id'] != null &&
                  exercise['exercise_id'] is! int) {
            throw const ApiError(
              'Некорректная структура упражнения.',
              statusCode: 422,
            );
          }
        }
      }
      if (creating &&
          (body['scheduled_training_id'] is! int ||
              body['scheduled_training_id'] <= 0)) {
        throw const ApiError('Выберите занятие.', statusCode: 422);
      }
      return PlanDraft.fromJson(body).toJson(
        scheduledTrainingId: creating
            ? body['scheduled_training_id'] as int
            : null,
      );
    }
    if (resource == 'training-notes') {
      final tags = body['tags'];
      if (tags is! List || tags.any((v) => v is! String)) {
        throw const ApiError('Некорректные метки.', statusCode: 422);
      }
      return noteBody({
        for (final key in ['intensity', 'result', 'note'])
          key: body[key]?.toString() ?? '',
      }, tags: tags.cast<String>());
    }
    if (resource == 'scheduled-trainings') {
      final result = {
        for (final key in [
          'trainee_id',
          'training_group_id',
          'starts_at',
          'ends_at',
          'location',
          'color',
          'notes',
          'status',
        ])
          if (body.containsKey(key)) key: body[key],
      };
      final errors = <String, String>{};
      if (creating || body.containsKey('location')) {
        final error = textError(
          body['location']?.toString(),
          255,
          required: true,
        );
        if (error != null) errors['location'] = error;
      }
      if (body.containsKey('notes')) {
        final error = textError(body['notes']?.toString(), 10000);
        if (error != null) errors['notes'] = error;
      }
      if (body.containsKey('status') &&
          !trainingStatuses.containsKey(body['status'])) {
        errors['status'] = 'Неизвестный статус.';
      }
      if ((creating || body.containsKey('color')) &&
          !const [
            'blue',
            'green',
            'orange',
            'purple',
            'red',
            'gray',
          ].contains(body['color'])) {
        errors['color'] = 'Неизвестный цвет.';
      }
      if (creating) {
        final trainee = body['trainee_id'], group = body['training_group_id'];
        if (!((trainee is int && trainee > 0 && group == null) ||
            (group is int && group > 0 && trainee == null))) {
          errors['trainee_id'] = 'Выберите одного получателя.';
        }
        if (body['status'] != null && body['status'] != 'planned') {
          errors['status'] = 'Новое занятие создаётся запланированным.';
        }
        result['status'] = 'planned';
      }
      if (body.containsKey('starts_at') ||
          body.containsKey('ends_at') ||
          creating) {
        final start = DateTime.tryParse('${body['starts_at']}'),
            end = DateTime.tryParse('${body['ends_at']}');
        if (start == null ||
            end == null ||
            !start.isUtc ||
            !end.isUtc ||
            !end.isAfter(start)) {
          errors['ends_at'] =
              'Окончание должно быть позже начала, время с часовым поясом.';
        }
      }
      if (errors.isNotEmpty) {
        throw ApiError('Проверьте занятие.', statusCode: 422, errors: errors);
      }
      return result;
    }
    throw ArgumentError.value(resource);
  }

  Future<Map<String, dynamic>> save(
    String resource,
    Map<String, dynamic> body, {
    int? id,
  }) async {
    _check();
    final normalized = _prepare(resource, body, creating: id == null);
    final method = id == null
        ? 'POST'
        : resource == 'training-plans'
        ? 'PUT'
        : 'PATCH';
    if (!isDemo) {
      final response = await auth.workspaceRequest(
        method,
        resource,
        id: id,
        body: normalized,
      );
      _check();
      final value = validateRecord(resource, response, full: true);
      notifyListeners();
      return value;
    }
    Map<String, dynamic> record;
    if (subjectResources.contains(resource)) {
      if (id == null) {
        record = _insert(resource, {...normalized, 'archived_at': null});
      } else {
        record = _get(resource, id)..addAll(normalized);
      }
    } else if (resource == 'scheduled-trainings') {
      final old = id == null ? null : _get(resource, id);
      final merged = {...?old, ...normalized};
      final trainee = merged['trainee_id'], group = merged['training_group_id'];
      if (!((trainee is int && trainee > 0 && group == null) ||
          (group is int && group > 0 && trainee == null))) {
        throw const ApiError('Выберите одного получателя.', statusCode: 422);
      }
      final hasPlan =
          old != null &&
          _data['training-plans']!.values.any(
            (p) => p['scheduled_training_id'] == id,
          );
      final changedSubject =
          old == null ||
          old['trainee_id'] != trainee ||
          old['training_group_id'] != group;
      if (hasPlan && changedSubject) {
        throw const ApiError(
          'Получателя занятия с планом изменить нельзя.',
          statusCode: 422,
        );
      }
      final subject = _get(
        trainee != null ? 'trainees' : 'training-groups',
        (trainee ?? group) as int,
      );
      if (changedSubject && subject['archived_at'] != null) {
        throw ApiError(
          'Получатель в архиве.',
          statusCode: 422,
          errors: {
            trainee != null ? 'trainee_id' : 'training_group_id':
                'Выберите активного получателя.',
          },
        );
      }
      final status = merged['status'] ?? 'planned';
      if (old?['status'] == 'completed' && status != 'completed' ||
          hasPlan && status == 'completed' && old['status'] != 'completed') {
        throw const ApiError(
          'Завершайте занятие через план; завершённое занятие нельзя вернуть назад.',
          statusCode: 422,
        );
      }
      if (id == null) {
        record = _insert(resource, {...merged, 'status': 'planned'});
      } else {
        record = old!..addAll(normalized);
      }
    } else if (resource == 'training-plans') {
      final old = id == null ? null : _get(resource, id);
      final trainingId =
          old?['scheduled_training_id'] ?? normalized['scheduled_training_id'];
      final training = _get('scheduled-trainings', trainingId as int);
      if (training['status'] != 'planned' ||
          old != null && !const ['draft', 'approved'].contains(old['status'])) {
        throw const ApiError(
          'Этот план нельзя редактировать.',
          statusCode: 422,
        );
      }
      if (id == null &&
          _data[resource]!.values.any(
            (p) => p['scheduled_training_id'] == trainingId,
          )) {
        throw const ApiError('У занятия уже есть план.', statusCode: 422);
      }
      final blocks = normalized['blocks'] as List;
      for (var i = 0; i < blocks.length; i++) {
        final block = blocks[i] as Map<String, dynamic>;
        block['id'] = ++_nestedId;
        block['position'] = i;
        final exercises = block['exercises'] as List;
        for (var j = 0; j < exercises.length; j++) {
          exercises[j]['id'] = ++_nestedId;
          exercises[j]['position'] = j;
        }
      }
      if (id == null) {
        record = _insert(resource, {
          ...normalized,
          'source': 'manual',
          'warnings': [],
          'ai_reasoning': null,
        });
      } else {
        record = old!..addAll(normalized);
      }
    } else if (resource == 'training-notes' && id != null) {
      record = _get(resource, id);
      if (_get('training-plans', record['training_plan_id'] as int)['status'] !=
          'completed') {
        throw const ApiError(
          'Заметка доступна после завершения.',
          statusCode: 422,
        );
      }
      record.addAll(normalized);
    } else {
      throw ArgumentError('Неподдерживаемая запись.');
    }
    final value = _view(resource, record);
    notifyListeners();
    return value;
  }

  Future<Map<String, dynamic>> archive(
    String resource,
    int id, {
    bool restore = false,
  }) async {
    _check();
    if (!subjectResources.contains(resource)) {
      throw ArgumentError.value(resource);
    }
    if (!isDemo) {
      final response = await auth.workspaceRequest(
        restore ? 'POST' : 'DELETE',
        resource,
        id: id,
        action: restore ? 'restore' : null,
      );
      _check();
      if (restore) validateRecord(resource, response);
      notifyListeners();
      return response;
    }
    final value = _get(resource, id);
    value['archived_at'] = restore
        ? null
        : value['archived_at'] ?? DateTime.now().toUtc().toIso8601String();
    notifyListeners();
    return _view(resource, value);
  }

  Future<Map<String, dynamic>> completePlan(int id) async {
    _check();
    if (!isDemo) {
      final response = await auth.workspaceRequest(
        'POST',
        'training-plans',
        id: id,
        action: 'complete',
      );
      _check();
      final value = validateRecord('training-plans', response, full: true);
      if (value['status'] != 'completed' ||
          value['scheduled_training']?['status'] != 'completed') {
        throw const ApiError(
          'Сервер не подтвердил согласованное завершение. Обновите данные.',
        );
      }
      notifyListeners();
      return value;
    }
    final plan = _get('training-plans', id);
    final training = _get(
      'scheduled-trainings',
      plan['scheduled_training_id'] as int,
    );
    if (!(plan['status'] == 'completed' && training['status'] == 'completed')) {
      if (training['status'] != 'planned' ||
          !const ['draft', 'approved'].contains(plan['status'])) {
        throw const ApiError(
          'Завершить можно только запланированное занятие с черновым или утверждённым планом.',
          statusCode: 422,
        );
      }
      plan['status'] = 'completed';
      training['status'] = 'completed';
    }
    notifyListeners();
    return _view('training-plans', plan);
  }

  Future<Map<String, dynamic>> createNote(
    int planId,
    Map<String, dynamic> body,
  ) async {
    _check();
    final normalized = _prepare('training-notes', body);
    if (!isDemo) {
      final response = await auth.workspaceRequest(
        'POST',
        'training-plans',
        id: planId,
        action: 'note',
        body: normalized,
      );
      _check();
      final value = validateRecord('training-notes', response);
      notifyListeners();
      return value;
    }
    if (_get('training-plans', planId)['status'] != 'completed') {
      throw const ApiError(
        'Заметка доступна только после завершения плана.',
        statusCode: 422,
      );
    }
    if (_data['training-notes']!.values.any(
      (n) => n['training_plan_id'] == planId,
    )) {
      throw const ApiError(
        'Заметка уже существует. Обновите план.',
        statusCode: 422,
      );
    }
    final value = _insert('training-notes', {
      ...normalized,
      'training_plan_id': planId,
    });
    notifyListeners();
    return _view('training-notes', value);
  }

  void _seed() {
    if (!isDemo) return;
    for (final name in ['Анна Примерова', 'Иван Учебный', 'Мария Тестовая']) {
      _insert('trainees', {
        'name': name,
        'age': 30,
        'level': 'Начальный',
        'goal': 'Общая подготовка',
        'restrictions': null,
        'notes': null,
        'archived_at': null,
        'agent_memories': [
          'Предпочитает утренние занятия · демонстрационная запись',
        ],
      });
    }
    for (final name in ['Утренняя группа', 'Вечерняя группа']) {
      _insert('training-groups', {
        'name': name,
        'sport_type': 'Фитнес',
        'age_range': '18–45',
        'level': 'Общий',
        'goal': 'Выносливость',
        'restrictions': null,
        'notes': null,
        'archived_at': null,
      });
    }
    final now = DateTime.now();
    for (var i = 0; i < 3; i++) {
      final start = DateTime(
        now.year,
        now.month,
        now.day - (i == 2 ? 1 : 0),
        9 + i * 2,
      ).toUtc();
      _insert('scheduled-trainings', {
        'trainee_id': i == 1
            ? null
            : i == 2
            ? 2
            : 1,
        'training_group_id': i == 1 ? 1 : null,
        'starts_at': start.toIso8601String(),
        'ends_at': start.add(const Duration(minutes: 45)).toIso8601String(),
        'location': 'Учебный зал ${i + 1}',
        'status': i == 2 ? 'completed' : 'planned',
        'color': i == 2 ? 'green' : 'blue',
        'notes': null,
      });
    }
    for (final (trainingId, status, source) in [
      (1, 'draft', 'manual'),
      (3, 'completed', 'ai'),
    ]) {
      _insert('training-plans', {
        'scheduled_training_id': trainingId,
        'title': trainingId == 1
            ? 'Общая подготовка'
            : 'Завершённый учебный план',
        'goal': 'Общая подготовка',
        'total_duration_minutes': 45,
        'status': status,
        'source': source,
        'notes': null,
        'warnings': source == 'ai'
            ? ['Учебный пример сохранённого предупреждения']
            : [],
        'ai_reasoning': source == 'ai'
            ? 'Учебное пояснение сохранённого плана.'
            : null,
        'blocks': [
          {
            'id': ++_nestedId,
            'position': 0,
            'name': 'Основная часть',
            'duration_minutes': 30,
            'notes': null,
            'exercises': [
              {
                'id': ++_nestedId,
                'position': 0,
                'exercise_id': 1,
                'name': 'Приседания',
                'description': null,
                'duration_minutes': 10,
                'sets': 3,
                'repetitions': '8–12',
                'rest_seconds': 60,
                'notes': null,
              },
            ],
          },
        ],
      });
    }
    _insert('training-notes', {
      'training_plan_id': 2,
      'intensity': 'medium',
      'result': 'good',
      'tags': ['Учебное'],
      'note': 'Учебная заметка о завершённом занятии.',
    });
    for (final (offset, client, group, color) in [
      (1, 3, null, 'purple'),
      (3, null, 2, 'orange'),
      (5, 1, null, 'gray'),
    ]) {
      final start = DateTime(now.year, now.month, now.day + offset, 10).toUtc();
      _insert('scheduled-trainings', {
        'trainee_id': client,
        'training_group_id': group,
        'starts_at': start.toIso8601String(),
        'ends_at': start.add(const Duration(minutes: 60)).toIso8601String(),
        'location': 'Тренировочный зал',
        'status': offset == 5 ? 'cancelled' : 'planned',
        'color': color,
        'notes': null,
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    exercises.dispose();
    super.dispose();
  }
}
