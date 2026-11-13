import 'package:flutter/material.dart';

import '../../media/presentation/materials_button.dart';
import '../../local/presentation/local_tool_button.dart';

import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'plan_editor_screen.dart';
import 'plan_screens.dart';
import 'workspace_widgets.dart';

class TrainingDetailScreen extends StatelessWidget {
  const TrainingDetailScreen({
    super.key,
    required this.repository,
    required this.id,
  });
  final WorkspaceRepository repository;
  final int id;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Занятие')),
    body: RecordView(
      repository: repository,
      resource: 'scheduled-trainings',
      id: id,
      builder: (context, training) {
        final plan = training['training_plan'] as Map<String, dynamic>?;
        final known = trainingStatuses.containsKey(training['status']);
        return editorBody(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                training['subject_name'] as String,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              if (training['subject_archived_at'] != null)
                const Text('Получатель в архиве. История сохранена.'),
              recordField('Начало', localDate(training['starts_at'])),
              recordField('Окончание', localDate(training['ends_at'])),
              recordField('Место', training['location']),
              OutlinedButton(
                onPressed: () => openLocalTool(
                  context,
                  repository.auth,
                  'location',
                  {'training_id': id, 'location': training['location']},
                ),
                child: const Text('Координаты места'),
              ),
              recordField(
                'Статус',
                trainingStatuses[training['status']] ?? training['status'],
              ),
              recordField(
                'Цвет',
                trainingColors[training['color']] ?? training['color'],
              ),
              recordField('Заметки', training['notes']),
              MaterialsButton(
                auth: repository.auth,
                ownerType: 'scheduled_training',
                ownerId: id,
              ),
              if (canEditTraining(training))
                OutlinedButton(
                  onPressed: () async {
                    await openWorkspace(
                      context,
                      NewTrainingScreen(
                        repository: TrainingRepository(
                          repository.auth,
                          workspace: repository,
                        ),
                        initial: training,
                      ),
                    );
                    if (context.mounted) repository.refresh();
                  },
                  child: const Text('Редактировать занятие'),
                ),
              if (plan != null)
                OutlinedButton(
                  onPressed: () => openWorkspace(
                    context,
                    PlanDetailScreen(
                      repository: repository,
                      id: plan['id'] as int,
                    ),
                  ),
                  child: Text('Открыть план: ${plan['title']}'),
                ),
              if (training['status'] == 'planned' && plan == null) ...[
                OutlinedButton(
                  onPressed: () async {
                    final planId = await openWorkspace<int>(
                      context,
                      PlanEditorScreen(repository: repository, trainingId: id),
                    );
                    if (context.mounted) {
                      repository.refresh();
                      if (planId != null) {
                        await openWorkspace(
                          context,
                          PlanDetailScreen(repository: repository, id: planId),
                        );
                      }
                    }
                  },
                  child: const Text('Создать план'),
                ),
                OperationButton(
                  label: 'Завершить занятие',
                  confirm: 'Завершить занятие без плана? Отменить завершение нельзя.',
                  run: () async {
                    await repository.save('scheduled-trainings', {
                      'status': 'completed',
                    }, id: id);
                  },
                ),
              ],
              if (known && training['status'] == 'planned')
                OperationButton(
                  label: 'Отменить занятие',
                  confirm:
                      'Занятие останется в расписании со статусом «Отменено».',
                  run: () async {
                    await repository.save('scheduled-trainings', {
                      'status': 'cancelled',
                    }, id: id);
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
}
