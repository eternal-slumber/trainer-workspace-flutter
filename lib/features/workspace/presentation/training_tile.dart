import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_validation.dart';
import 'training_screens.dart';
import 'workspace_widgets.dart';

const scheduleSwatches = {
  'blue': Color(0xFF2563EB),
  'green': Color(0xFF16A34A),
  'orange': Color(0xFFEA580C),
  'purple': Color(0xFF9333EA),
  'red': Color(0xFFDC2626),
  'gray': Color(0xFF6B7280),
};
String clockTime(Object? raw) {
  final time = DateTime.parse('$raw').toLocal();
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

bool trainingTimeHasPassed(Map<String, dynamic> item, DateTime now) =>
    item['status'] == 'planned' &&
    DateTime.parse(item['ends_at']).toUtc().isBefore(now.toUtc());

class TrainingTile extends StatefulWidget {
  const TrainingTile({super.key, required this.repository, required this.item});
  final WorkspaceRepository repository;
  final Map<String, dynamic> item;
  @override
  State<TrainingTile> createState() => _TrainingTileState();
}

class _TrainingTileState extends State<TrainingTile> {
  final _menu = GlobalKey<PopupMenuButtonState<String>>();
  bool _busy = false;
  String? _error;
  Future<void> _action(String action) async {
    if (_busy || action == 'cancel') return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = widget.item['id'] as int;
      if (action == 'open') {
        await openWorkspace(
          context,
          TrainingDetailScreen(repository: widget.repository, id: id),
        );
      } else if (action == 'edit') {
        final current = await widget.repository.record(
          'scheduled-trainings',
          id,
        );
        if (!canEditTraining(current)) {
          throw const ApiError(
            'Занятие больше нельзя редактировать. Обновите расписание.',
            statusCode: 409,
          );
        }
        if (!mounted) return;
        await openWorkspace(
          context,
          NewTrainingScreen(
            repository: TrainingRepository(
              widget.repository.auth,
              workspace: widget.repository,
            ),
            initial: current,
          ),
        );
        if (mounted) widget.repository.refresh();
      }
    } on ApiError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final timeHasPassed = trainingTimeHasPassed(item, DateTime.now());
    return Card(
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.only(
              left: 12,
              right: 4,
              top: 4,
              bottom: 4,
            ),
            minLeadingWidth: 4,
            horizontalTitleGap: 8,
            leading: Icon(
              Icons.circle,
              size: 8,
              color: scheduleSwatches[item['color']] ?? Colors.grey,
              semanticLabel: trainingColors[item['color']] ?? 'Цвет неизвестен',
            ),
            title: Text('${item['subject_name']}'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${clockTime(item['starts_at'])}–${clockTime(item['ends_at'])}${'${item['location'] ?? ''}'.isEmpty ? '' : ' · ${item['location']}'}',
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (timeHasPassed)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.history,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          const StatusBadge('Не завершено'),
                        ],
                      )
                    else
                      StatusBadge(
                        trainingStatuses[item['status']] ?? '${item['status']}',
                      ),
                    StatusBadge(
                      item['training_plan'] == null
                          ? 'Нет плана'
                          : planStatuses[item['training_plan']['status']] ??
                                'План',
                    ),
                  ],
                ),
              ],
            ),
            trailing: PopupMenuButton<String>(
              key: _menu,
              tooltip: 'Меню занятия: ${item['subject_name']}',
              enabled: !_busy,
              onSelected: _action,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Открыть')),
                PopupMenuItem(
                  value: 'edit',
                  enabled: canEditTraining(item),
                  child: const Text('Редактировать'),
                ),
                const PopupMenuItem(value: 'cancel', child: Text('Отмена')),
              ],
            ),
            onTap: _busy ? null : () => _action('open'),
            onLongPress: _busy
                ? null
                : () => _menu.currentState?.showButtonMenu(),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: errorMessage(_error!),
            ),
        ],
      ),
    );
  }
}
