import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../workspace/data/workspace_validation.dart'
    show textError, numberError, nullableText, nullableNumber;

const loadTypeLabels = {
  'warmup': 'Разминка',
  'strength': 'Силовая нагрузка',
  'mobility': 'Подвижность',
  'coordination': 'Координация',
  'cardio': 'Кардио',
  'recovery': 'Восстановление',
  'game': 'Игра',
};
const movementLabels = {
  'squat': 'Приседание',
  'lunge': 'Выпад',
  'hinge': 'Наклон',
  'push': 'Жим',
  'pull': 'Тяга',
  'core': 'Кор',
  'balance': 'Баланс',
  'run': 'Бег',
  'jump': 'Прыжок',
  'stretch': 'Растяжка',
  'breathing': 'Дыхание',
};

class Exercise {
  Exercise.fromJson(Map<String, dynamic> json) {
    if (json
        case {
          'id': final int value,
          'name': final String title,
          'goal': final String target,
          'difficulty': final String level,
          'is_system': final bool system,
        }
        when value > 0 && title.trim().isNotEmpty) {
      id = value;
      name = title;
      goal = target;
      difficulty = level;
      isSystem = system;
    } else {
      throw const ApiError('Некорректное упражнение в ответе API.');
    }
    description = _text(json, 'description');
    equipment = _text(json, 'equipment');
    loadType = _text(json, 'load_type');
    movementPattern = _text(json, 'movement_pattern');
    contraindications = _text(json, 'contraindications');
    durationMinutes = _number(json, 'duration_minutes', 480);
    ageMin = _number(json, 'age_min', 120);
    ageMax = _number(json, 'age_max', 120);
    if (ageMin != null && ageMax != null && ageMax! < ageMin!) {
      throw const ApiError('Некорректный возрастной диапазон упражнения.');
    }
    muscleGroups = _strings(json, 'muscle_groups');
    tags = _strings(json, 'tags');
    canManage = !isSystem && json['can_manage'] == true;
  }

  late final int id;
  late final String name, goal, difficulty;
  late final bool isSystem, canManage;
  late final String? description,
      equipment,
      loadType,
      movementPattern,
      contraindications;
  late final int? durationMinutes, ageMin, ageMax;
  late final List<String> muscleGroups, tags;

  static String? _text(Map<String, dynamic> json, String key) =>
      switch (json[key]) {
        final String? value => value,
        _ => throw ApiError('Некорректное поле упражнения: $key.'),
      };

  static int? _number(Map<String, dynamic> json, String key, int max) =>
      switch (json[key]) {
        null => null,
        final int value when value >= 1 && value <= max => value,
        _ => throw ApiError('Некорректное число в упражнении: $key.'),
      };

  static List<String> _strings(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return const [];
    if (value is! List || value.any((item) => item is! String)) {
      throw ApiError('Некорректный список упражнения: $key.');
    }
    return List<String>.unmodifiable(value.cast<String>());
  }
}

const demoExerciseData = [
  {
    'id': 1,
    'user_id': null,
    'is_system': true,
    'can_manage': false,
    'name': 'Приседания',
    'description': 'Учебное описание силового упражнения. В рабочей библиотеке здесь будет описание, сохранённое тренером.',
    'goal': 'Общая физическая подготовка',
    'difficulty': 'Средняя',
    'equipment': 'Без оборудования',
    'duration_minutes': 5,
    'muscle_groups': ['Ноги', 'Кор'],
    'load_type': 'strength',
    'movement_pattern': 'squat',
    'contraindications': 'Учебные сведения об ограничениях. Учитывайте индивидуальную запись клиента.',
    'age_min': 16,
    'age_max': 60,
    'tags': ['Общая подготовка', 'Без оборудования'],
  },
  {
    'id': 2,
    'user_id': null,
    'is_system': true,
    'can_manage': false,
    'name': 'Лёгкий бег',
    'description': 'Учебная карточка кардиоупражнения.',
    'goal': 'Развитие выносливости',
    'difficulty': 'Лёгкая',
    'equipment': null,
    'duration_minutes': 10,
    'muscle_groups': ['Ноги'],
    'load_type': 'cardio',
    'movement_pattern': 'run',
    'contraindications': null,
    'age_min': null,
    'age_max': null,
    'tags': ['Кардио'],
  },
  {
    'id': 3,
    'user_id': null,
    'is_system': true,
    'can_manage': false,
    'name': 'Разминка плеч',
    'description': 'Учебный пример разминки перед занятием.',
    'goal': 'Подготовка к нагрузке',
    'difficulty': 'Лёгкая',
    'equipment': null,
    'duration_minutes': 3,
    'muscle_groups': ['Плечи'],
    'load_type': 'warmup',
    'movement_pattern': null,
    'contraindications': null,
    'age_min': null,
    'age_max': null,
    'tags': ['Разминка'],
  },
  {
    'id': 4,
    'user_id': 1,
    'is_system': false,
    'can_manage': true,
    'name': 'Растяжка',
    'description': 'Личный учебный пример упражнения на подвижность.',
    'goal': 'Подвижность',
    'difficulty': 'Средняя',
    'equipment': null,
    'duration_minutes': null,
    'muscle_groups': [],
    'load_type': 'mobility',
    'movement_pattern': 'stretch',
    'contraindications': null,
    'age_min': null,
    'age_max': null,
    'tags': [],
  },
];

class ExercisePage {
  const ExercisePage(this.items, this.page, this.lastPage);
  final List<Exercise> items;
  final int page, lastPage;
  bool get hasMore => page < lastPage;
}

class ExerciseRepository extends ChangeNotifier {
  ExerciseRepository(this.auth) : _epoch = auth.navigationEpoch;
  final AuthRepository auth;
  final int _epoch;
  bool _disposed = false;
  final _demo = [
    for (final item in demoExerciseData) Map<String, dynamic>.of(item),
  ];

  void _checkSession() {
    if (_disposed || auth.user == null || auth.navigationEpoch != _epoch) {
      throw const ApiError('Сеанс изменился. Откройте библиотеку заново.');
    }
  }

  Future<ExercisePage> search({String query = '', int page = 1}) async {
    _checkSession();
    final q = query.trim();
    if (q.length > 100) throw const ApiError('Поиск — не более 100 символов.');
    if (page < 1) throw ArgumentError.value(page, 'page');
    if (auth.isDemo) {
      final values =
          _demo
              .map(Exercise.fromJson)
              .where((e) => e.name.toLowerCase().contains(q.toLowerCase()))
              .toList()
            ..sort((a, b) {
              if (a.isSystem != b.isSystem) return a.isSystem ? -1 : 1;
              final name = a.name.compareTo(b.name);
              return name != 0 ? name : a.id.compareTo(b.id);
            });
      final last = values.isEmpty ? 1 : (values.length / 20).ceil();
      if (page > last) throw const ApiError('Страница недоступна.');
      return ExercisePage(
        values.skip((page - 1) * 20).take(20).toList(),
        page,
        last,
      );
    }
    final response = await auth.collection('exercises', {
      'q': q,
      'page': '$page',
      'per_page': '20',
    });
    _checkSession();
    if (response
        case {
          'data': final List data,
          'meta': {
            'current_page': final int current,
            'last_page': final int last,
          },
        }
        when current == page && last >= current) {
      if (data.isEmpty && current < last) {
        throw const ApiError('API вернул неполную страницу упражнений.');
      }
      final ids = <int>{};
      final items = <Exercise>[];
      for (final item in data) {
        if (item is! Map<String, dynamic>) {
          throw const ApiError('Некорректный список упражнений.');
        }
        final exercise = Exercise.fromJson(item);
        if (ids.add(exercise.id)) items.add(exercise);
      }
      return ExercisePage(items, current, last);
    }
    throw const ApiError('Некорректная пагинация упражнений.');
  }

  Future<Exercise> find(int id) async {
    _checkSession();
    if (id <= 0) throw ArgumentError.value(id, 'id');
    if (auth.isDemo) {
      for (final item in _demo) {
        if (item['id'] == id) return Exercise.fromJson(item);
      }
      throw const ApiError(
        'Упражнение недоступно. Обновите список.',
        statusCode: 404,
      );
    }
    try {
      final response = await auth.exercise(id);
      _checkSession();
      final exercise = Exercise.fromJson(response);
      if (exercise.id != id) {
        throw const ApiError('API вернул другое упражнение.');
      }
      return exercise;
    } on ApiError catch (error) {
      if (error.statusCode == 404) {
        throw const ApiError(
          'Упражнение недоступно. Вернитесь и обновите список.',
          statusCode: 404,
        );
      }
      rethrow;
    }
  }

  Future<Exercise> saveDemo(Map<String, String> values, {int? id}) async {
    _checkSession();
    if (!auth.isDemo) {
      throw const ApiError(
        'Редактирование упражнений доступно только в деморежиме.',
      );
    }
    Map<String, dynamic>? old;
    if (id != null) {
      final current = await find(id);
      _checkSession();
      if (!current.canManage) {
        throw const ApiError(
          'Системное упражнение нельзя изменять.',
          statusCode: 403,
        );
      }
      old = _demo.firstWhere((item) => item['id'] == id);
    }
    final errors = <String, String>{};
    for (final (field, limit, required) in [
      ('name', 255, true),
      ('description', 10000, true),
      ('goal', 255, true),
      ('equipment', 255, false),
      ('contraindications', 5000, false),
      ('muscle_groups', 2000, false),
      ('tags', 2000, false),
    ]) {
      final error = textError(values[field], limit, required: required);
      if (error != null) errors[field] = error;
    }
    for (final (field, max) in [
      ('duration_minutes', 480),
      ('age_min', 120),
      ('age_max', 120),
    ]) {
      final error = numberError(values[field], 1, max);
      if (error != null) errors[field] = error;
    }
    final lists = <String, List<String>>{
      for (final field in ['muscle_groups', 'tags'])
        field: (values[field] ?? '')
            .split(',')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList(),
    };
    for (final entry in lists.entries) {
      if (entry.value.length > 20 ||
          entry.value.any((value) => value.length > 50)) {
        errors[entry.key] = 'Не более 20 значений, до 50 символов каждое.';
      }
    }
    if (!const [
      'Лёгкая',
      'Средняя',
      'Высокая',
    ].contains(values['difficulty'])) {
      errors['difficulty'] = 'Выберите сложность.';
    }
    for (final (field, labels) in [
      ('load_type', loadTypeLabels),
      ('movement_pattern', movementLabels),
    ]) {
      if ((values[field]?.isNotEmpty ?? false) &&
          !labels.containsKey(values[field])) {
        errors[field] = 'Выберите значение из списка.';
      }
    }
    if (errors.isNotEmpty) {
      throw ApiError('Проверьте упражнение.', statusCode: 422, errors: errors);
    }
    final min = nullableNumber(values['age_min']),
        max = nullableNumber(values['age_max']);
    if (min != null && max != null && max < min) {
      throw const ApiError(
        'Проверьте возраст.',
        statusCode: 422,
        errors: {
          'age_max': 'Максимальный возраст должен быть не меньше минимального.',
        },
      );
    }
    final body = <String, dynamic>{
      'id':
          id ??
          _demo
                  .map((item) => item['id'] as int)
                  .fold(0, (a, b) => a > b ? a : b) +
              1,
      'user_id': auth.user!.id,
      'is_system': false,
      'can_manage': true,
      for (final field in [
        'name',
        'description',
        'goal',
        'difficulty',
        'equipment',
        'contraindications',
        'load_type',
        'movement_pattern',
      ])
        field: nullableText(values[field]),
      'duration_minutes': nullableNumber(values['duration_minutes']),
      'age_min': min,
      'age_max': max,
      ...lists,
    };
    final exercise = Exercise.fromJson(body);
    if (old == null) {
      _demo.add(body);
    } else {
      old.addAll(body);
    }
    notifyListeners();
    return exercise;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
