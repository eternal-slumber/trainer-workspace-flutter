import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/drafts/data/note_draft_repository.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_screens.dart';

import '../../support/local_store.dart';

class _SendingRepository extends WorkspaceRepository {
  _SendingRepository(super.auth);
  ApiError? failure;
  Completer<void>? pending;
  int posts = 0, reads = 0;
  @override
  Future<Map<String, dynamic>> record(String resource, int id) async {
    reads++;
    return super.record(resource, id);
  }

  @override
  Future<Map<String, dynamic>> createNote(
    int planId,
    Map<String, dynamic> body,
  ) async {
    posts++;
    await pending?.future;
    if (failure != null) throw failure!;
    return super.createNote(planId, body);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AuthRepository auth;
  late _SendingRepository workspace;
  late NoteDraftRepository drafts;
  late TestLocalStore local;
  late int planId;
  Map<String, dynamic> draft({String note = 'Локальная заметка'}) => {
    'training_plan_id': planId,
    'training_note_id': null,
    'base_note_json': null,
    'intensity': 'medium',
    'result': 'good',
    'note': note,
    'tags_json': jsonEncode(['Нагрузка', "тренер's"]),
    'state': 'draft',
    'last_error': null,
  };
  setUp(() async {
    local = TestLocalStore()..install();
    auth = AuthRepository()..openDemo();
    workspace = _SendingRepository(auth);
    drafts = NoteDraftRepository(workspace);
    planId =
        (await workspace.all('training-plans')).firstWhere(
              (plan) =>
                  plan['training_note'] == null &&
                  plan['status'] != 'completed',
            )['id']
            as int;
    await workspace.completePlan(planId);
  });
  tearDown(() {
    workspace.dispose();
    auth.dispose();
    local.dispose();
  });

  test('unfinished local draft round-trips fields, blocks invalid send and isolates account', () async {
    final unfinished = {...draft(note: ''), 'intensity': '', 'result': ''};
    await drafts.save(unfinished);
    expect((await drafts.read(planId))!['tags_json'], unfinished['tags_json']);
    await expectLater(drafts.send(unfinished), throwsA(isA<ApiError>()));
    expect(workspace.posts, 0);
    final other = AuthRepository()..openDemo();
    other.isDemo = false;
    other.baseUrl = 'https://another.example/api/mobile/v1/';
    final otherWorkspace = WorkspaceRepository(other);
    addTearDown(other.dispose);
    addTearDown(otherWorkspace.dispose);
    expect(await NoteDraftRepository(otherWorkspace).list(), isEmpty);
    await auth.signOut();
    auth.openDemo();
    await expectLater(drafts.read(planId), throwsA(isA<ApiError>()));
    expect(local.rows, hasLength(1));
  });

  test('confirmed success deletes draft after durable sending state', () async {
    final value = draft();
    await drafts.save(value);
    workspace.pending = Completer<void>();
    final sending = drafts.send(value);
    await Future<void>.delayed(Duration.zero);
    expect(local.writes.last['state'], 'sending');
    workspace.pending!.complete();
    await sending;
    expect(await drafts.read(planId), isNull);
    expect(workspace.posts, 1);
  });

  test('422, 401, network and 5xx keep the draft; uncertain POST rereads before retry', () async {
    for (final failure in [
      const ApiError('Validation', statusCode: 422),
      const ApiError('Sign in', statusCode: 401),
      const ApiError('Timeout'),
      const ApiError('Unavailable', statusCode: 503),
    ]) {
      final value = draft();
      await drafts.save(value);
      workspace.failure = failure;
      await expectLater(drafts.send(value), throwsA(isA<ApiError>()));
      expect((await drafts.read(planId))!['note'], value['note']);
      expect(
        local.writes.last['state'],
        failure.statusCode == 422 || failure.statusCode == 401
            ? 'error'
            : 'uncertain',
      );
    }
    final value = draft();
    workspace.failure = null;
    await workspace.createNote(planId, {
      'intensity': 'medium',
      'result': 'good',
      'note': 'Серверная версия',
      'tags': <String>[],
    });
    final posts = workspace.posts, reads = workspace.reads;
    await expectLater(
      drafts.send({...value, 'state': 'uncertain'}),
      throwsA(isA<NoteDraftConflict>()),
    );
    expect(workspace.reads, reads + 1);
    expect(workspace.posts, posts);
    expect((await drafts.read(planId))!['note'], value['note']);
  });

  test('editing checks content as well as matching server note ID', () async {
    workspace.failure = null;
    final original = await workspace.createNote(planId, {
      'intensity': 'medium',
      'result': 'good',
      'note': 'Оригинал',
      'tags': <String>[],
    });
    final value = {
      ...draft(),
      'training_note_id': original['id'],
      'base_note_json': jsonEncode(original),
    };
    await workspace.save('training-notes', {
      'intensity': 'medium',
      'result': 'good',
      'note': 'Изменено другим клиентом',
      'tags': <String>[],
    }, id: original['id'] as int);
    await expectLater(drafts.send(value), throwsA(isA<NoteDraftConflict>()));
    expect(
      (await workspace.record(
        'training-plans',
        planId,
      ))['training_note']['note'],
      'Изменено другим клиентом',
    );
  });

  testWidgets(
    'incomplete note can be saved locally and restored without a POST',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoteEditorScreen(repository: workspace, planId: planId),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('note')),
        'Незавершённая заметка',
      );
      final save = find.text('Сохранить черновик на устройстве');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(workspace.posts, 0);
      expect(local.writes.last['intensity'], '');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: NoteEditorScreen(repository: workspace, planId: planId),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('note')))
            .controller!
            .text,
        'Незавершённая заметка',
      );
    },
  );
}
