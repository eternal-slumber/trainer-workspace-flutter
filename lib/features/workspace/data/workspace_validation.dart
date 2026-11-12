import '../../../core/network/api_client.dart';

const subjectResources = ['trainees', 'training-groups'];
const trainingStatuses = {
  'planned': 'Запланировано',
  'completed': 'Завершено',
  'cancelled': 'Отменено',
};
const planStatuses = {
  'draft': 'Черновик',
  'approved': 'Утверждён',
  'completed': 'Завершён',
  'generating': 'Генерируется',
  'failed': 'Ошибка генерации',
};
const intensityLabels = {
  'low': 'Низкая',
  'medium': 'Средняя',
  'high': 'Высокая',
};
const resultLabels = {
  'bad': 'Плохой',
  'normal': 'Нормальный',
  'good': 'Хороший',
};

List<Map<String, dynamic>> orderedRecords(List? items) {
  final indexed = (items ?? []).indexed.toList();
  indexed.sort((a, b) {
    final order = ((a.$2['position'] as int?) ?? a.$1).compareTo(
      (b.$2['position'] as int?) ?? b.$1,
    );
    return order == 0 ? a.$1.compareTo(b.$1) : order;
  });
  return [for (final item in indexed) item.$2 as Map<String, dynamic>];
}

String? textError(String? value, int max, {bool required = false}) {
  final text = value?.trim() ?? '';
  if (required && text.isEmpty) return 'Обязательное поле.';
  return text.length > max ? 'Не более $max символов.' : null;
}

String? numberError(String? value, int min, int max, {bool required = false}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty && !required) return null;
  final number = text.length <= 10 && RegExp(r'^\d+$').hasMatch(text)
      ? int.tryParse(text)
      : null;
  return number == null || number < min || number > max
      ? 'Целое число от $min до $max.'
      : null;
}

String? nullableText(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();
int? nullableNumber(String? value) =>
    nullableText(value) == null ? null : int.parse(value!.trim());

Map<String, dynamic> subjectBody(String resource, Map<String, String> values) {
  if (!subjectResources.contains(resource)) throw ArgumentError.value(resource);
  final errors = <String, String>{};
  final limits = {
    'name': 255,
    'level': 100,
    'goal': 5000,
    'restrictions': 5000,
    'notes': 10000,
    if (resource == 'training-groups') ...{'sport_type': 255, 'age_range': 100},
  };
  for (final entry in limits.entries) {
    final error = textError(
      values[entry.key],
      entry.value,
      required: !['restrictions', 'notes'].contains(entry.key),
    );
    if (error != null) errors[entry.key] = error;
  }
  if (resource == 'trainees') {
    final error = numberError(values['age'], 1, 120);
    if (error != null) errors['age'] = error;
  }
  if (errors.isNotEmpty) {
    throw ApiError(
      'Проверьте данные получателя.',
      statusCode: 422,
      errors: errors,
    );
  }
  return {
    for (final key in limits.keys) key: nullableText(values[key]),
    if (resource == 'trainees') 'age': nullableNumber(values['age']),
  };
}

Map<String, dynamic> noteBody(
  Map<String, String> values, {
  List<String> tags = const [],
}) {
  final errors = <String, String>{};
  final error = textError(values['note'], 20000, required: true);
  if (error != null) errors['note'] = error;
  if (!intensityLabels.containsKey(values['intensity'])) {
    errors['intensity'] = 'Выберите интенсивность.';
  }
  if (!resultLabels.containsKey(values['result'])) {
    errors['result'] = 'Выберите результат.';
  }
  final normalized = tags.map((v) => v.trim()).toSet().toList();
  if (normalized.length > 20 ||
      normalized.any((t) => t.isEmpty || t.length > 100)) {
    errors['tags'] = 'До 20 уникальных меток, каждая до 100 символов.';
  }
  if (errors.isNotEmpty) {
    throw ApiError('Проверьте заметку.', statusCode: 422, errors: errors);
  }
  return {
    'intensity': values['intensity'],
    'result': values['result'],
    'tags': normalized,
    'note': values['note']!.trim(),
  };
}

Map<String, dynamic> validateRecord(
  String resource,
  Map<String, dynamic> data, {
  bool full = false,
}) {
  if (data['id'] is! int || (data['id'] as int) <= 0) {
    throw const ApiError('В ответе API отсутствует ID записи.');
  }
  void string(String key, {bool optional = false}) {
    if (data[key] == null && optional) return;
    if (data[key] is! String) throw ApiError('Некорректное поле API: $key.');
  }

  void list(String key) {
    if (data[key] != null && data[key] is! List) {
      throw ApiError('Некорректный список API: $key.');
    }
  }

  if (subjectResources.contains(resource)) {
    for (final key in [
      'name',
      'level',
      'goal',
      if (resource == 'training-groups') ...['sport_type', 'age_range'],
    ]) {
      string(key);
    }
    for (final key in ['restrictions', 'notes', 'archived_at']) {
      string(key, optional: true);
    }
    if (resource == 'trainees' && data['age'] != null && data['age'] is! int) {
      throw const ApiError('Некорректный возраст.');
    }
    list('training_history');
    for (final item in data['training_history'] ?? []) {
      if (item is! Map<String, dynamic>) {
        throw const ApiError('Некорректная история.');
      }
      validateRecord('training-plans', item);
    }
  } else if (resource == 'scheduled-trainings') {
    for (final key in [
      'starts_at',
      'ends_at',
      'subject_name',
      'location',
      'status',
      'color',
    ]) {
      string(key);
    }
    final start = DateTime.tryParse(data['starts_at']);
    final end = DateTime.tryParse(data['ends_at']);
    if (start == null ||
        end == null ||
        !start.isUtc ||
        !end.isUtc ||
        !end.isAfter(start)) {
      throw const ApiError('Некорректное время занятия.');
    }
    final trainee = data['trainee_id'], group = data['training_group_id'];
    if (!((trainee is int && trainee > 0 && group == null) ||
        (group is int && group > 0 && trainee == null))) {
      throw const ApiError('Некорректный получатель занятия.');
    }
    for (final key in ['notes', 'subject_archived_at']) {
      string(key, optional: true);
    }
    final plan = data['training_plan'];
    if (plan != null &&
        (plan is! Map<String, dynamic> ||
            plan['id'] is! int ||
            plan['title'] is! String ||
            plan['status'] is! String)) {
      throw const ApiError('Некорректная ссылка на план.');
    }
  } else if (resource == 'training-plans') {
    if (full &&
        (data['blocks'] is! List ||
            data['scheduled_training'] is! Map<String, dynamic>)) {
      throw const ApiError(
        'API не вернул полную структуру плана. Обновите карточку.',
      );
    }
    string('title');
    string('status');
    for (final key in [
      'goal',
      'source',
      'notes',
      'subject_name',
      'ai_reasoning',
      'starts_at',
    ]) {
      string(key, optional: true);
    }
    if (data['total_duration_minutes'] is! int) {
      throw const ApiError('Некорректная длительность плана.');
    }
    list('warnings');
    list('blocks');
    for (final block in data['blocks'] ?? []) {
      if (block is! Map<String, dynamic> ||
          block['position'] != null && block['position'] is! int ||
          block['name'] is! String ||
          block['duration_minutes'] is! int ||
          block['exercises'] is! List ||
          block['notes'] != null && block['notes'] is! String) {
        throw const ApiError('Некорректный блок плана.');
      }
      for (final exercise in block['exercises']) {
        if (exercise is! Map<String, dynamic> ||
            exercise['position'] != null && exercise['position'] is! int ||
            exercise['name'] is! String ||
            exercise['repetitions'] != null &&
                exercise['repetitions'] is! String) {
          throw const ApiError('Некорректное упражнение плана.');
        }
        for (final key in ['duration_minutes', 'sets', 'rest_seconds']) {
          if (exercise[key] != null && exercise[key] is! int) {
            throw ApiError('Некорректное число: $key.');
          }
        }
        if (exercise['exercise_id'] != null &&
            (exercise['exercise_id'] is! int ||
                (exercise['exercise_id'] as int) <= 0)) {
          throw const ApiError('Некорректная ссылка упражнения.');
        }
        for (final key in ['description', 'notes']) {
          if (exercise[key] != null && exercise[key] is! String) {
            throw ApiError('Некорректный текст: $key.');
          }
        }
      }
    }
    for (final key in ['scheduled_training', 'training_note']) {
      final nested = data[key];
      if (nested != null) {
        if (nested is! Map<String, dynamic>) {
          throw ApiError('Некорректное поле: $key.');
        }
        if (key == 'scheduled_training') {
          if (nested['id'] is! int ||
              nested['id'] <= 0 ||
              nested['status'] is! String ||
              nested['location'] is! String) {
            throw const ApiError('Некорректная ссылка занятия.');
          }
          final start = DateTime.tryParse('${nested['starts_at']}'),
              end = DateTime.tryParse('${nested['ends_at']}');
          if (start == null ||
              end == null ||
              !start.isUtc ||
              !end.isUtc ||
              !end.isAfter(start)) {
            throw const ApiError('Некорректное время связанного занятия.');
          }
        } else {
          if (nested['id'] != null &&
              (nested['id'] is! int || nested['id'] <= 0)) {
            throw const ApiError('Некорректный ID заметки.');
          }
          for (final field in ['intensity', 'result', 'note']) {
            if (nested[field] is! String) {
              throw const ApiError('Некорректная заметка.');
            }
          }
          if (nested['tags'] is! List ||
              (nested['tags'] as List).any((v) => v is! String)) {
            throw const ApiError('Некорректные метки заметки.');
          }
        }
      }
    }
  } else if (resource == 'training-notes') {
    for (final key in ['intensity', 'result', 'note']) {
      string(key);
    }
    list('tags');
    if ((data['tags'] ?? []).any((v) => v is! String)) {
      throw const ApiError('Некорректные метки заметки.');
    }
  } else {
    throw ArgumentError.value(resource);
  }
  return data;
}
