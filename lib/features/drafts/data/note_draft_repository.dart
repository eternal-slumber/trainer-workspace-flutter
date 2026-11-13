import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../local/data/local_store.dart';
import '../../workspace/data/workspace_repository.dart';
import '../../workspace/data/workspace_validation.dart';

class NoteDraftConflict extends ApiError {
  const NoteDraftConflict(this.serverNote)
    : super(
        'Серверная заметка изменилась. Локальный черновик сохранён. Сравните обе версии.',
        statusCode: 409,
      );
  final Map<String, dynamic>? serverNote;
}

class NoteDraftRepository {
  NoteDraftRepository(this.workspace) : store = LocalStore(workspace.auth);
  final WorkspaceRepository workspace;
  final LocalStore store;
  Future<Map<String, dynamic>?> read(int planId) async {
    final value = await store.call('draft.get', {'training_plan_id': planId});
    return value == null ? null : Map<String, dynamic>.from(value as Map);
  }

  Future<List<Map<String, dynamic>>> list() async => [
    for (final row in await store.call('draft.list') as List)
      Map<String, dynamic>.from(row as Map),
  ];
  Future<Map<String, dynamic>> save(Map<String, dynamic> draft) async =>
      Map<String, dynamic>.from(await store.call('draft.save', draft) as Map);

  Future<void> send(Map<String, dynamic> draft) async {
    final tags = List<String>.from(
      jsonDecode(draft['tags_json'] as String) as List,
    );
    final body = noteBody({
      for (final key in ['intensity', 'result', 'note'])
        key: draft[key] as String,
    }, tags: tags);
    final planId = draft['training_plan_id'] as int;
    if (store.available) await save(draft);
    var sending = false;
    try {
      final current = await workspace.record('training-plans', planId);
      if (current['status'] != 'completed') {
        throw const ApiError(
          'Заметка доступна только после завершения плана.',
          statusCode: 409,
        );
      }
      final note = current['training_note'] as Map<String, dynamic>?;
      final baseJson = draft['base_note_json'] as String?;
      final base = baseJson == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(baseJson) as Map);
      // shortcut: conflicts use a preflight read; add atomic version checks when the API supports them.
      bool same(Map<String, dynamic>? a, Map<String, dynamic>? b) {
        if (a == null || b == null) return a == b;
        return a['id'] != null &&
            a['id'] == b['id'] &&
            [
              'intensity',
              'result',
              'note',
              'updated_at',
            ].every((key) => a[key] == b[key]) &&
            listEquals(a['tags'] as List?, b['tags'] as List?);
      }

      if (!same(base, note) ||
          note != null && note['id'] != draft['training_note_id']) {
        throw NoteDraftConflict(note);
      }
      if (store.available) {
        await save({...draft, 'state': 'sending', 'last_error': null});
      }
      sending = true;
      if (note == null) {
        await workspace.createNote(planId, body);
      } else {
        await workspace.save('training-notes', body, id: note['id'] as int);
      }
      if (store.available) {
        await store.call('draft.delete', {'training_plan_id': planId});
      }
    } on ApiError catch (error) {
      if (store.available) {
        try {
          await save({
            ...draft,
            'state':
                sending &&
                    (error.statusCode == null || error.statusCode! >= 500)
                ? 'uncertain'
                : 'error',
            'last_error': error.message,
          });
        } on ApiError {
          /* The pre-send copy remains owned by the expired session. */
        }
      }
      rethrow;
    }
  }
}
