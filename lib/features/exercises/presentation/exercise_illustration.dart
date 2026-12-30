import 'package:flutter/material.dart';

class ExerciseIllustration extends StatelessWidget {
  const ExerciseIllustration({super.key, this.loadType, this.movementPattern});
  final String? loadType, movementPattern;

  @override
  Widget build(BuildContext context) {
    final category = switch (movementPattern) {
      'run' => 'cardio',
      'stretch' => 'mobility',
      _ => loadType,
    };
    final (icon, label) = switch (category) {
      'strength' => (Icons.fitness_center_outlined, 'Силовая нагрузка'),
      'cardio' => (Icons.directions_run_outlined, 'Бег и кардио'),
      'warmup' => (Icons.accessibility_new_outlined, 'Разминка'),
      'mobility' || 'recovery' => (
        Icons.self_improvement_outlined,
        'Подвижность и восстановление',
      ),
      _ => (Icons.image_not_supported_outlined, 'Иллюстрация недоступна'),
    };
    final theme = Theme.of(context);
    return Semantics(
      image: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, constraints) => Container(
          height: (constraints.maxWidth * 0.6).clamp(180.0, 220.0),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.contain,
              child: Icon(icon, size: 128, color: theme.colorScheme.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}
