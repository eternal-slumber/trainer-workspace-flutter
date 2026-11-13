import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../workspace/data/workspace_repository.dart';
import '../../workspace/presentation/plan_screens.dart';
import '../../workspace/presentation/workspace_widgets.dart';
import '../data/note_draft_repository.dart';

class NoteDraftsScreen extends StatefulWidget {
  const NoteDraftsScreen({super.key, required this.workspace});
  final WorkspaceRepository workspace;
  @override
  State<NoteDraftsScreen> createState() => _NoteDraftsScreenState();
}

class _NoteDraftsScreenState extends State<NoteDraftsScreen> {
  late final _drafts = NoteDraftRepository(widget.workspace);
  late Future<List<Map<String, dynamic>>> _load = _drafts.list();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Черновики')),
    body: SafeArea(
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _load,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    snapshot.error is ApiError
                        ? (snapshot.error as ApiError).message
                        : 'Не удалось открыть черновики.',
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() => _load = _drafts.list()),
                    child: const Text('Повторить'),
                  ),
                ],
              ),
            );
          }
          final rows = snapshot.requireData;
          if (rows.isEmpty) {
            return const Center(child: Text('Черновиков пока нет'));
          }
          const states = {
            'draft': 'Черновик',
            'sending': 'Отправляется',
            'error': 'Ошибка',
            'uncertain': 'Результат отправки неизвестен',
          };
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Хранится на этом устройстве. Отправка только вручную.',
                ),
              ),
              for (final row in rows)
                ListTile(
                  title: Text('План №${row['training_plan_id']}'),
                  subtitle: Text(
                    '${localDate(row['updated_at'])}\n${states[row['state']] ?? row['state']}${row['last_error'] == null ? '' : '\n${row['last_error']}'}',
                  ),
                  onTap: () async {
                    await openWorkspace(
                      context,
                      NoteEditorScreen(
                        repository: widget.workspace,
                        planId: row['training_plan_id'] as int,
                      ),
                    );
                    if (mounted) setState(() => _load = _drafts.list());
                  },
                ),
            ],
          );
        },
      ),
    ),
  );
}
