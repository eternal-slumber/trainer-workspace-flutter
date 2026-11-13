import '../../../core/network/api_client.dart';
import '../../workspace/data/workspace_repository.dart';

const statisticLabels = {
  'planned': 'Запланировано',
  'completed': 'Завершено',
  'cancelled': 'Отменено',
  'other': 'Другие',
};
const statisticColors = {
  'planned': 0xff3e70b7,
  'completed': 0xff377b54,
  'cancelled': 0xffb34444,
  'other': 0xff806b9c,
};

Map<String, String> statisticsRange(DateTime first, DateTime last) {
  final from = DateTime(first.year, first.month, first.day);
  final through = DateTime(last.year, last.month, last.day);
  if (through.isBefore(from)) {
    throw const ApiError('Окончание периода раньше начала.');
  }
  return {
    'from': from.toUtc().toIso8601String(),
    'to': DateTime(
      through.year,
      through.month,
      through.day + 1,
    ).toUtc().toIso8601String(),
  };
}

Map<String, int> countTrainingStatuses(Iterable<Map<String, dynamic>> records) {
  final result = {for (final key in statisticLabels.keys) key: 0};
  for (final record in records) {
    final key = statisticLabels.containsKey(record['status'])
        ? record['status'] as String
        : 'other';
    result[key] = result[key]! + 1;
  }
  return result;
}

Future<Map<String, int>> loadTrainingStatistics(
  WorkspaceRepository repository,
  DateTime first,
  DateTime last,
) async => countTrainingStatuses(
  await repository.all(
    'scheduled-trainings',
    query: statisticsRange(first, last),
  ),
);
