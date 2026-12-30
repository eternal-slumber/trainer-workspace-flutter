import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../media/presentation/materials_button.dart';
import '../data/exercise_repository.dart';
import 'exercise_illustration.dart';
import 'exercise_editor_screen.dart';
import '../../workspace/presentation/workspace_widgets.dart';

class ExerciseDetailScreen extends StatefulWidget {
  const ExerciseDetailScreen({
    super.key,
    required this.repository,
    required this.id,
  });
  final ExerciseRepository repository;
  final int id;
  @override
  State<ExerciseDetailScreen> createState() => _ExerciseDetailScreenState();
}

class _ExerciseDetailScreenState extends State<ExerciseDetailScreen> {
  Future<Exercise>? _exercise;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_reload);
  }

  void _reload() => setState(() => _exercise = null);
  @override
  void dispose() {
    widget.repository.removeListener(_reload);
    super.dispose();
  }

  Widget _field(String label, String? value) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        Text(value == null || value.trim().isEmpty ? 'Не указано' : value),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Карточка упражнения')),
    body: SafeArea(
      child: FutureBuilder<Exercise>(
        future: _exercise ??= widget.repository.find(widget.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Загружаем упражнение',
              ),
            );
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error is ApiError
                          ? error.message
                          : 'Не удалось загрузить упражнение.',
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => setState(() => _exercise = null),
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          final exercise = snapshot.requireData;
          final age = exercise.ageMin == null && exercise.ageMax == null
              ? null
              : exercise.ageMin == null
              ? 'До ${exercise.ageMax} лет'
              : exercise.ageMax == null
              ? 'От ${exercise.ageMin} лет'
              : '${exercise.ageMin}–${exercise.ageMax} лет';
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      exercise.name,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text(
                      exercise.isSystem
                          ? 'Системное упражнение'
                          : 'Личное упражнение',
                    ),
                    if (widget.repository.auth.isDemo &&
                        exercise.canManage) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => openWorkspace(
                          context,
                          ExerciseEditorScreen(
                            repository: widget.repository,
                            initial: exercise,
                          ),
                          routeName: '/exercises/${exercise.id}/edit',
                        ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Редактировать'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ExerciseIllustration(
                      loadType: exercise.loadType,
                      movementPattern: exercise.movementPattern,
                    ),
                    const SizedBox(height: 8),
                    MaterialsButton(
                      auth: widget.repository.auth,
                      ownerType: 'exercise',
                      ownerId: widget.id,
                    ),
                    _field('Описание', exercise.description),
                    _field('Цель', exercise.goal),
                    _field('Сложность', exercise.difficulty),
                    _field('Оборудование', exercise.equipment),
                    _field(
                      'Длительность',
                      exercise.durationMinutes == null
                          ? null
                          : '${exercise.durationMinutes} мин',
                    ),
                    _field('Мышечные группы', exercise.muscleGroups.join(', ')),
                    _field(
                      'Тип нагрузки',
                      loadTypeLabels[exercise.loadType] ?? exercise.loadType,
                    ),
                    _field(
                      'Движение',
                      movementLabels[exercise.movementPattern] ??
                          exercise.movementPattern,
                    ),
                    _field('Противопоказания', exercise.contraindications),
                    _field('Возрастные ограничения (данные упражнения)', age),
                    _field('Метки', exercise.tags.join(', ')),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
