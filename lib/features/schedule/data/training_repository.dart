import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../workspace/data/workspace_repository.dart';

enum SubjectKind {
  trainee('Клиент', 'trainees', 'trainee_id'),
  group('Группа', 'training-groups', 'training_group_id');

  const SubjectKind(this.label, this.resource, this.field);
  final String label;
  final String resource;
  final String field;
}

const trainingColors = {
  'blue': 'Синий',
  'green': 'Зелёный',
  'orange': 'Оранжевый',
  'purple': 'Фиолетовый',
  'red': 'Красный',
  'gray': 'Серый',
};

bool canEditTraining(Map<String, dynamic> item) =>
    const ['planned', 'cancelled'].contains(item['status']) &&
    trainingColors.containsKey(item['color']);

class TrainingSubject {
  const TrainingSubject(this.id, this.name, this.kind);
  final int id;
  final String name;
  final SubjectKind kind;
}

class TrainingDraft {
  TrainingDraft({
    required this.subject,
    required this.startsAt,
    required this.duration,
    required this.location,
    required this.color,
    this.notes = '',
  });
  final TrainingSubject subject;
  final DateTime startsAt;
  final String duration;
  final String location;
  final String color;
  final String notes;

  static String? validateDuration(String? input) {
    final value = input?.trim() ?? '';
    final number = value.length <= 4 && RegExp(r'^\d+$').hasMatch(value)
        ? int.tryParse(value)
        : null;
    return number == null || number < 1 || number > 1440
        ? 'Введите целое число от 1 до 1440.'
        : null;
  }

  Map<String, dynamic> toJson() {
    if (validateDuration(duration) != null ||
        subject.id <= 0 ||
        location.trim().isEmpty ||
        location.trim().length > 255 ||
        notes.trim().length > 10000 ||
        !trainingColors.containsKey(color)) {
      throw const ApiError('Проверьте заполнение формы занятия.');
    }
    final start = startsAt.toUtc();
    return {
      'trainee_id': subject.kind == SubjectKind.trainee ? subject.id : null,
      'training_group_id': subject.kind == SubjectKind.group
          ? subject.id
          : null,
      'starts_at': start.toIso8601String(),
      'ends_at': start
          .add(Duration(minutes: int.parse(duration.trim())))
          .toIso8601String(),
      'location': location.trim(),
      'status': 'planned',
      'color': color,
      'notes': notes.trim().isEmpty ? null : notes.trim(),
    };
  }
}

class ScheduledTraining {
  ScheduledTraining.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final trainee = json['trainee_id'];
    final group = json['training_group_id'];
    final start = DateTime.tryParse(json['starts_at']?.toString() ?? '');
    final end = DateTime.tryParse(json['ends_at']?.toString() ?? '');
    if (rawId is! int ||
        rawId <= 0 ||
        start == null ||
        !start.isUtc ||
        end == null ||
        !end.isUtc ||
        !end.isAfter(start) ||
        json['subject_name'] is! String ||
        json['location'] is! String ||
        !((trainee is int && trainee > 0 && group == null) ||
            (group is int && group > 0 && trainee == null))) {
      throw const ApiError('Некорректное занятие в ответе API.');
    }
    id = rawId;
    startsAt = start;
    endsAt = end;
    subjectName = json['subject_name'] as String;
    location = json['location'] as String;
  }
  late final int id;
  late final String subjectName;
  late final DateTime startsAt;
  late final DateTime endsAt;
  late final String location;
}

class TrainingRepository {
  TrainingRepository(this.auth, {WorkspaceRepository? workspace})
    : workspace = workspace ?? WorkspaceRepository(auth),
      _epoch = auth.navigationEpoch;
  final AuthRepository auth;
  final WorkspaceRepository workspace;
  final int _epoch;
  bool get isDemo => auth.isDemo;

  void _checkSession() {
    if (auth.user == null || auth.navigationEpoch != _epoch) {
      throw const ApiError('Сеанс изменился. Откройте форму заново.');
    }
  }

  Future<List<Map<String, dynamic>>> _all(
    String resource,
    Map<String, String> query,
  ) async {
    final result = <Map<String, dynamic>>[];
    final ids = <int>{};
    for (var page = 1; ; page++) {
      _checkSession();
      final response = await auth.collection(resource, {
        ...query,
        'page': '$page',
        'per_page': '100',
      });
      _checkSession();
      final data = response['data'];
      final meta = response['meta'];
      if (data is! List ||
          meta is! Map ||
          meta['current_page'] != page ||
          meta['last_page'] is! int ||
          (meta['last_page'] as int) < page) {
        throw const ApiError('Некорректная пагинация API.');
      }
      for (final item in data) {
        if (item is! Map<String, dynamic> ||
            item['id'] is! int ||
            (item['id'] as int) <= 0) {
          throw const ApiError('Некорректные данные списка API.');
        }
        if (ids.add(item['id'] as int)) result.add(item);
      }
      if (page == meta['last_page']) return result;
      if (data.isEmpty) throw const ApiError('API вернул неполный список.');
    }
  }

  Future<List<TrainingSubject>> subjects(SubjectKind kind) async {
    _checkSession();
    if (isDemo) {
      return (await workspace.all(
        kind.resource,
        query: {'archived': '0'},
      )).map((item) => _subject(item, kind)).toList();
    }
    final items = await _all(kind.resource, {'archived': '0'});
    return [
      for (final item in items)
        if (item['archived_at'] == null) _subject(item, kind),
    ];
  }

  TrainingSubject _subject(Map<String, dynamic> item, SubjectKind kind) {
    if (item['name'] is! String || (item['name'] as String).trim().isEmpty) {
      throw const ApiError('В API отсутствует имя получателя.');
    }
    return TrainingSubject(item['id'] as int, item['name'] as String, kind);
  }

  Future<ScheduledTraining> create(TrainingDraft draft) async {
    _checkSession();
    final body = draft.toJson();
    final response = await workspace.save('scheduled-trainings', body);
    _checkSession();
    return ScheduledTraining.fromJson(response);
  }

  Future<ScheduledTraining> update(int id, TrainingDraft draft) async {
    _checkSession();
    final body = draft.toJson()..remove('status');
    final result = await workspace.save('scheduled-trainings', body, id: id);
    _checkSession();
    return ScheduledTraining.fromJson(result);
  }

  Future<List<ScheduledTraining>> forDay(DateTime localDay) async {
    _checkSession();
    final start = DateTime(localDay.year, localDay.month, localDay.day).toUtc();
    final end = DateTime(
      localDay.year,
      localDay.month,
      localDay.day + 1,
    ).toUtc();
    return (await workspace.all(
      'scheduled-trainings',
      query: {'from': start.toIso8601String(), 'to': end.toIso8601String()},
    )).map(ScheduledTraining.fromJson).toList();
  }
}
