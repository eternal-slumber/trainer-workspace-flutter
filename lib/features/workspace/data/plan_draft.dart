import '../../../core/network/api_client.dart';
import '../../exercises/data/exercise_repository.dart';
import 'workspace_validation.dart';

class PlanExerciseDraft {
  PlanExerciseDraft({this.exerciseId, Map<String, String>? values})
    : values = values ?? {};
  int? exerciseId;
  final Map<String, String> values;
  factory PlanExerciseDraft.fromJson(Map<String, dynamic> data) =>
      PlanExerciseDraft(
        exerciseId: data['exercise_id'] as int?,
        values: {
          for (final key in [
            'name',
            'description',
            'duration_minutes',
            'sets',
            'repetitions',
            'rest_seconds',
            'notes',
          ])
            key: data[key]?.toString() ?? '',
        },
      );
  factory PlanExerciseDraft.fromExercise(Exercise exercise) =>
      PlanExerciseDraft(
        exerciseId: exercise.id,
        values: {
          'name': exercise.name,
          'description': exercise.description ?? '',
          'duration_minutes': exercise.durationMinutes?.toString() ?? '',
        },
      );
}

class PlanBlockDraft {
  PlanBlockDraft({
    Map<String, String>? values,
    List<PlanExerciseDraft>? exercises,
  }) : values = values ?? {'duration_minutes': '10'},
       exercises = exercises ?? [];
  final Map<String, String> values;
  final List<PlanExerciseDraft> exercises;
  factory PlanBlockDraft.fromJson(Map<String, dynamic> data) => PlanBlockDraft(
    values: {
      for (final key in ['name', 'duration_minutes', 'notes'])
        key: data[key]?.toString() ?? '',
    },
    exercises: [
      for (final item in orderedRecords(data['exercises'] as List?))
        PlanExerciseDraft.fromJson(item),
    ],
  );
}

class PlanDraft {
  PlanDraft({Map<String, String>? values, List<PlanBlockDraft>? blocks})
    : values = values ?? {'total_duration_minutes': '45', 'status': 'draft'},
      blocks = blocks ?? [PlanBlockDraft()];
  final Map<String, String> values;
  final List<PlanBlockDraft> blocks;
  factory PlanDraft.fromJson(Map<String, dynamic> data) => PlanDraft(
    values: {
      for (final key in [
        'title',
        'goal',
        'total_duration_minutes',
        'status',
        'notes',
      ])
        key: data[key]?.toString() ?? '',
    },
    blocks: [
      for (final item in orderedRecords(data['blocks'] as List?))
        PlanBlockDraft.fromJson(item),
    ],
  );

  int get blockMinutes => blocks.fold(
    0,
    (sum, b) => sum + (int.tryParse(b.values['duration_minutes'] ?? '') ?? 0),
  );

  Map<String, dynamic> toJson({int? scheduledTrainingId}) {
    final errors = <String, String>{};
    Map<String, dynamic> fields(
      Map<String, String> input,
      String prefix,
      Map<String, int> text,
      Map<String, (int, int, bool)> numbers,
      Set<String> requiredText,
    ) {
      final result = <String, dynamic>{};
      for (final entry in text.entries) {
        final error = textError(
          input[entry.key],
          entry.value,
          required: requiredText.contains(entry.key),
        );
        if (error != null) errors['$prefix${entry.key}'] = error;
        result[entry.key] = nullableText(input[entry.key]);
      }
      for (final entry in numbers.entries) {
        final (min, max, required) = entry.value;
        final error = numberError(
          input[entry.key],
          min,
          max,
          required: required,
        );
        if (error != null) errors['$prefix${entry.key}'] = error;
        result[entry.key] = error == null
            ? nullableNumber(input[entry.key])
            : null;
      }
      return result;
    }

    final body = fields(
      values,
      '',
      {'title': 255, 'goal': 5000, 'notes': 10000},
      {'total_duration_minutes': (1, 1440, true)},
      {'title', 'goal'},
    );
    if (!const ['draft', 'approved'].contains(values['status'])) {
      errors['status'] = 'Выберите черновик или утверждённый план.';
    }
    body['status'] = values['status'];
    if (scheduledTrainingId != null) {
      if (scheduledTrainingId <= 0) {
        throw ArgumentError.value(scheduledTrainingId);
      }
      body['scheduled_training_id'] = scheduledTrainingId;
    }
    if (blocks.isEmpty || blocks.length > 20) {
      errors['blocks'] = 'В плане от 1 до 20 блоков.';
    }
    body['blocks'] = [
      for (var i = 0; i < blocks.length; i++)
        {
          ...fields(
            blocks[i].values,
            'blocks.$i.',
            {'name': 255, 'notes': 5000},
            {'duration_minutes': (1, 1440, true)},
            {'name'},
          ),
          'exercises': [
            for (var j = 0; j < blocks[i].exercises.length; j++)
              {
                ...fields(
                  blocks[i].exercises[j].values,
                  'blocks.$i.exercises.$j.',
                  {
                    'name': 255,
                    'description': 10000,
                    'repetitions': 100,
                    'notes': 5000,
                  },
                  {
                    'duration_minutes': (1, 1440, false),
                    'sets': (1, 100, false),
                    'rest_seconds': (0, 3600, false),
                  },
                  {'name'},
                ),
                'exercise_id': blocks[i].exercises[j].exerciseId,
              },
          ],
        },
    ];
    for (var i = 0; i < blocks.length; i++) {
      if (blocks[i].exercises.length > 50) {
        errors['blocks.$i.exercises'] = 'Не более 50 упражнений в блоке.';
      }
      for (var j = 0; j < blocks[i].exercises.length; j++) {
        final id = blocks[i].exercises[j].exerciseId;
        if (id != null && id <= 0) {
          errors['blocks.$i.exercises.$j.exercise_id'] =
              'Недопустимое упражнение.';
        }
      }
    }
    if (errors.isNotEmpty) {
      throw ApiError('Проверьте поля плана.', statusCode: 422, errors: errors);
    }
    return body;
  }
}
