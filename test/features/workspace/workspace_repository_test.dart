import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/schedule/data/training_repository.dart';
import 'package:tr_workspace/features/workspace/data/plan_draft.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/data/workspace_validation.dart';

import '../../support/mobile_api_server.dart';

Map<String, dynamic> client({String name = 'Новый клиент'}) => subjectBody(
  'trainees',
  {'name': name, 'age': '25', 'level': 'Начальный', 'goal': 'Выносливость'},
);
PlanDraft planDraft() => PlanDraft(
  values: {
    'title': 'Ручной план',
    'goal': 'Выносливость',
    'total_duration_minutes': '60',
    'status': 'approved',
  },
  blocks: [
    PlanBlockDraft(
      values: {'name': 'Разминка', 'duration_minutes': '10'},
      exercises: [
        PlanExerciseDraft(
          values: {
            'name': 'Приседание',
            'repetitions': '8–12',
            'rest_seconds': '0',
          },
        ),
      ],
    ),
    PlanBlockDraft(values: {'name': 'Заминка', 'duration_minutes': '5'}),
  ],
);
const note = {
  'intensity': 'medium',
  'result': 'good',
  'tags': ['пульс, дыхание', 'техника'],
  'note': 'Занятие прошло хорошо',
};

void main() {
  group('validation and plan payload', () {
    test('client and group use real limits and string age range', () {
      expect(client()['age'], 25);
      final group = subjectBody('training-groups', {
        'name': 'Группа',
        'sport_type': 'Бег',
        'age_range': 'взрослые 18+',
        'level': 'Любители',
        'goal': 'Старт',
      });
      expect(group['age_range'], 'взрослые 18+');
      expect(group.containsKey('age'), isFalse);
      for (final entry in {
        'name': 'x' * 256,
        'age': '121',
        'goal': '',
        'level': 'x' * 101,
        'notes': 'x' * 10001,
      }.entries) {
        expect(
          () => subjectBody('trainees', {
            'name': 'Имя',
            'age': '',
            'goal': 'Цель',
            'level': 'Уровень',
            entry.key: entry.value,
          }),
          throwsA(
            isA<ApiError>().having(
              (e) => e.errors.containsKey(entry.key),
              'field',
              isTrue,
            ),
          ),
        );
      }
    });
    test('whole document omits managed fields and keeps text, null, zero and order', () {
      final draft = planDraft();
      final original = draft.toJson(scheduledTrainingId: 34);
      expect(draft.blockMinutes, 15);
      expect(original['total_duration_minutes'], 60);
      final exercise = original['blocks'][0]['exercises'][0] as Map;
      expect(exercise['exercise_id'], isNull);
      expect(exercise['repetitions'], '8–12');
      expect(exercise['rest_seconds'], 0);
      expect(exercise['sets'], isNull);
      final fromServer = {
        ...original,
        'source': 'ai',
        'user_id': 7,
        'warnings': ['Предупреждение'],
      };
      fromServer['blocks'][0].addAll({'id': 19, 'position': 2});
      fromServer['blocks'][1].addAll({'id': 20, 'position': 1});
      final reread = PlanDraft.fromJson(fromServer).toJson();
      expect(reread['blocks'][0]['name'], 'Заминка');
      expect(reread['blocks'][0]['exercises'], isEmpty);
      final encoded = jsonEncode(reread);
      for (final forbidden in [
        '"id":',
        '"position":',
        '"source":',
        '"warnings":',
        '"user_id":',
        '"scheduled_training_id":',
      ]) {
        expect(encoded, isNot(contains(forbidden)));
      }
    });
    test('nested bounds include exact paths without destroying draft', () {
      final draft = planDraft();
      final exercise = draft.blocks.first.exercises.first;
      for (final entry in {
        'duration_minutes': '1441',
        'sets': '101',
        'rest_seconds': '-1',
        'repetitions': 'x' * 101,
        'name': '',
      }.entries) {
        final previous = exercise.values[entry.key];
        exercise.values[entry.key] = entry.value;
        expect(
          () => draft.toJson(),
          throwsA(
            isA<ApiError>().having(
              (e) => e.errors.containsKey('blocks.0.exercises.0.${entry.key}'),
              'nested path',
              isTrue,
            ),
          ),
        );
        expect(exercise.values[entry.key], entry.value);
        if (previous == null) {
          exercise.values.remove(entry.key);
        } else {
          exercise.values[entry.key] = previous;
        }
      }
      exercise.values.addAll({
        'duration_minutes': '1',
        'sets': '100',
        'rest_seconds': '3600',
      });
      expect(draft.toJson()['blocks'][0]['exercises'][0]['rest_seconds'], 3600);
      draft.blocks.clear();
      expect(() => draft.toJson(), throwsA(isA<ApiError>()));
      draft.blocks.addAll(
        List.generate(
          21,
          (_) =>
              PlanBlockDraft(values: {'name': 'Блок', 'duration_minutes': '1'}),
        ),
      );
      expect(() => draft.toJson(), throwsA(isA<ApiError>()));
      draft.blocks.removeRange(1, 21);
      draft.blocks.first.exercises.addAll(
        List.generate(
          51,
          (_) => PlanExerciseDraft(values: {'name': 'Упражнение'}),
        ),
      );
      expect(
        () => draft.toJson(),
        throwsA(
          isA<ApiError>().having(
            (e) => e.errors,
            'errors',
            contains('blocks.0.exercises'),
          ),
        ),
      );
    });
    test('tags remain strings, are deduplicated and obey limits', () {
      final values = {'intensity': 'low', 'result': 'normal', 'note': ' Итог '};
      expect(
        noteBody(values, tags: [' пульс, дыхание ', 'пульс, дыхание'])['tags'],
        ['пульс, дыхание'],
      );
      expect(
        () => noteBody(values, tags: List.generate(21, (i) => '$i')),
        throwsA(isA<ApiError>()),
      );
      expect(() => noteBody({...values, 'note': ''}), throwsA(isA<ApiError>()));
    });
    test('minimal server embeds and unknown statuses remain readable', () {
      final data = {
        'id': 1,
        'title': 'План',
        'status': 'generating',
        'total_duration_minutes': 60,
        'scheduled_training': {
          'id': 5,
          'starts_at': '2026-11-12T09:00:00Z',
          'ends_at': '2026-11-12T10:00:00Z',
          'location': 'Зал',
          'status': 'planned',
        },
        'training_note': note,
      };
      expect(validateRecord('training-plans', data), data);
      expect(
        () => validateRecord('training-plans', data, full: true),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => validateRecord('training-plans', {
          ...data,
          'blocks': [
            {
              'name': 'Блок',
              'duration_minutes': 1,
              'position': 'one',
              'exercises': [],
            },
          ],
        }),
        throwsA(isA<ApiError>()),
      );
    });
  });

  group('shared demo workflow', () {
    late AuthRepository auth;
    late WorkspaceRepository repository;
    late TrainingRepository trainings;
    setUp(() {
      auth = AuthRepository()..openDemo();
      repository = WorkspaceRepository(auth);
      trainings = TrainingRepository(auth, workspace: repository);
    });
    tearDown(() {
      repository.dispose();
      auth.dispose();
    });
    test('client → training → whole plan → complete → single editable note → archive history', () async {
      final person = await repository.save('trainees', client());
      expect(
        (await trainings.subjects(SubjectKind.trainee))
            .any((s) => s.id == person['id']),
        isTrue,
      );
      final training = await trainings.create(
        TrainingDraft(
          subject: TrainingSubject(
            person['id'],
            person['name'],
            SubjectKind.trainee,
          ),
          startsAt: DateTime(2030, 1, 2, 9),
          duration: '60',
          location: 'Зал',
          color: 'green',
        ),
      );
      final plan = await repository.save(
        'training-plans',
        planDraft().toJson(scheduledTrainingId: training.id),
      );
      final planId = plan['id'] as int;
      expect(
        (await repository.record(
          'scheduled-trainings',
          training.id,
        ))['training_plan']['id'],
        planId,
      );
      await expectLater(
        repository.createNote(planId, note),
        throwsA(isA<ApiError>()),
      );
      await expectLater(
        repository.save('scheduled-trainings', {
          'status': 'completed',
        }, id: training.id),
        throwsA(isA<ApiError>()),
      );
      await expectLater(
        repository.save('scheduled-trainings', {
          'trainee_id': 1,
          'training_group_id': null,
        }, id: training.id),
        throwsA(isA<ApiError>()),
      );
      final edited = PlanDraft.fromJson(plan);
      edited.blocks.insert(0, edited.blocks.removeLast());
      final saved = await repository.save(
        'training-plans',
        edited.toJson(),
        id: planId,
      );
      expect(saved['blocks'][0]['name'], 'Заминка');
      expect(saved['blocks'][1]['exercises'][0]['repetitions'], '8–12');
      expect(saved['blocks'][1]['id'], isNot(plan['blocks'][0]['id']));
      await repository.completePlan(planId);
      await repository.completePlan(planId);
      expect(
        (await repository.record('scheduled-trainings', training.id))['status'],
        'completed',
      );
      final added = await repository.createNote(planId, note);
      await expectLater(
        repository.createNote(planId, note),
        throwsA(isA<ApiError>()),
      );
      await repository.save('training-notes', {
        ...note,
        'note': 'Уточнённый итог',
      }, id: added['id']);
      expect(
        (await repository.record(
          'training-plans',
          planId,
        ))['training_note']['note'],
        'Уточнённый итог',
      );
      await expectLater(
        repository.save('scheduled-trainings', {
          'status': 'planned',
        }, id: training.id),
        throwsA(isA<ApiError>()),
      );
      await expectLater(
        repository.save('training-plans', edited.toJson(), id: planId),
        throwsA(isA<ApiError>()),
      );
      await repository.archive('trainees', person['id']);
      final archived = await repository.record('trainees', person['id']);
      expect(archived['training_history'], hasLength(1));
      expect(
        (await repository.record(
          'scheduled-trainings',
          training.id,
        ))['subject_name'],
        'Новый клиент',
      );
      expect(
        (await repository.page(
          'trainees',
          query: {'archived': '1', 'q': 'новый'},
        )).items,
        hasLength(1),
      );
      await repository.archive('trainees', person['id'], restore: true);
      expect(
        (await repository.record('trainees', person['id']))['archived_at'],
        isNull,
      );
    });
    test(
      'archived receiver cannot get new training but stays on old edit',
      () async {
        await repository.archive('training-groups', 1);
        final training = await repository.record('scheduled-trainings', 2);
        await repository.save('scheduled-trainings', {
          'location': 'Другой зал',
        }, id: 2);
        expect(
          (await repository.record(
            'scheduled-trainings',
            2,
          ))['training_group_id'],
          1,
        );
        await expectLater(
          repository.save('scheduled-trainings', {
            ...training,
            'status': 'planned',
          }),
          throwsA(isA<ApiError>()),
        );
        await repository.save('scheduled-trainings', {
          'status': 'cancelled',
        }, id: 2);
        expect(
          (await repository.record('scheduled-trainings', 2))['status'],
          'cancelled',
        );
      },
    );
    test(
      'session change invalidates repository and resets demo changes',
      () async {
        await repository.save('trainees', client());
        await auth.signOut();
        auth.openDemo();
        await expectLater(
          repository.record('trainees', 1),
          throwsA(isA<ApiError>()),
        );
        final next = WorkspaceRepository(auth);
        addTearDown(next.dispose);
        expect((await next.all('trainees')), hasLength(3));
      },
    );
  });

  group('HTTP workspace contract', () {
    late MobileApiServer server;
    late AuthRepository auth;
    late WorkspaceRepository repository;
    setUp(() async {
      server = MobileApiServer();
      await server.start();
      auth = AuthRepository(isDemo: false, baseUrl: server.baseUrl);
      await auth.signIn(email: 'trainer@example.test', password: 'x');
      repository = WorkspaceRepository(auth);
    });
    tearDown(() async {
      repository.dispose();
      auth.dispose();
      await server.close();
    });
    test(
      'POST/PATCH/DELETE/restore statuses and no managed ownership payload',
      () async {
        final paths = <String>[];
        final bodies = <Map>[];
        server.handle = (r) async {
          expect(
            r.headers.value('authorization'),
            'Bearer ${testToken['token']}',
          );
          paths.add('${r.method} ${r.uri.path}');
          if (r.method == 'DELETE') {
            r.response.statusCode = 204;
            await r.response.close();
            return;
          }
          final text = await utf8.decoder.bind(r).join();
          final body = text.isEmpty
              ? client()
              : jsonDecode(text) as Map<String, dynamic>;
          bodies.add(body);
          await sendJson(
            r,
            {
              'data': {'id': 8, ...body, 'archived_at': null},
            },
            status: r.method == 'POST' && !r.uri.path.endsWith('restore')
                ? 201
                : 200,
          );
        };
        await repository.save('trainees', {
          ...client(),
          'user_id': 999,
          'id': 999,
        });
        await repository.save('trainees', client(name: 'Изменено'), id: 8);
        await repository.archive('trainees', 8);
        await repository.archive('trainees', 8, restore: true);
        expect(paths.map((s) => s.replaceAll('/api/mobile/v1/', '')), [
          'POST trainees',
          'PATCH trainees/8',
          'DELETE trainees/8',
          'POST trainees/8/restore',
        ]);
        expect(bodies.first.containsKey('user_id'), isFalse);
        expect(bodies.first.containsKey('id'), isFalse);
      },
    );
    test(
      'PUT document, complete action and note POST/PATCH use expected routes',
      () async {
        final demoAuth = AuthRepository()..openDemo();
        final demo = WorkspaceRepository(demoAuth);
        addTearDown(() {
          demo.dispose();
          demoAuth.dispose();
        });
        var plan = await demo.record('training-plans', 1);
        final routes = <String>[];
        server.handle = (r) async {
          routes.add('${r.method} ${r.uri.path.split('/v1/').last}');
          final body = await utf8.decoder.bind(r).join();
          if (r.method == 'PUT') {
            final parsed = jsonDecode(body) as Map<String, dynamic>;
            expect(parsed.containsKey('scheduled_training_id'), isFalse);
            expect(parsed['blocks'][0].containsKey('id'), isFalse);
          }
          if (r.uri.path.endsWith('complete')) {
            plan = await demo.completePlan(1);
          }
          final isNote =
              r.uri.path.endsWith('/note') ||
              r.uri.path.contains('training-notes');
          await sendJson(r, {
            'data': isNote ? {'id': 3, ...note} : plan,
          }, status: r.uri.path.endsWith('/note') ? 201 : 200);
        };
        await repository.save(
          'training-plans',
          PlanDraft.fromJson(plan).toJson(),
          id: 1,
        );
        await repository.completePlan(1);
        await repository.createNote(1, note);
        await repository.save('training-notes', note, id: 3);
        expect(routes, [
          'PUT training-plans/1',
          'POST training-plans/1/complete',
          'POST training-plans/1/note',
          'PATCH training-notes/3',
        ]);
      },
    );
    test(
      'all day pages deduplicate, send UTC bounds and reject partial failures',
      () async {
        final demoAuth = AuthRepository()..openDemo();
        final demo = WorkspaceRepository(demoAuth);
        addTearDown(() {
          demo.dispose();
          demoAuth.dispose();
        });
        final training = await demo.record('scheduled-trainings', 1);
        final query = {
          'from': '2026-11-11T21:00:00Z',
          'to': '2026-11-12T21:00:00Z',
        };
        var fail = false;
        server.handle = (r) async {
          expect(r.uri.queryParameters['from'], query['from']);
          expect(r.uri.queryParameters['to'], query['to']);
          final page = int.parse(r.uri.queryParameters['page']!);
          if (page == 2 && fail) {
            await sendJson(r, {'message': 'Недоступно'}, status: 503);
            return;
          }
          await sendJson(r, {
            'data': [
              training,
              if (page == 2) {...training, 'id': 2},
            ],
            'meta': {'current_page': page, 'last_page': 2},
          });
        };
        expect(
          await repository.all('scheduled-trainings', query: query),
          hasLength(2),
        );
        fail = true;
        await expectLater(
          repository.all('scheduled-trainings', query: query),
          throwsA(isA<ApiError>()),
        );
      },
    );
    test(
      'nested 422, foreign 403 and 401 surface without demo fallback',
      () async {
        server.handle = (r) => sendJson(r, {
          'message': 'Проверьте блок',
          'errors': {
            'blocks.0.exercises.0.sets': ['Не более 100'],
          },
        }, status: 422);
        await expectLater(
          repository.save(
            'training-plans',
            planDraft().toJson(scheduledTrainingId: 1),
          ),
          throwsA(
            isA<ApiError>().having(
              (e) => e.errors['blocks.0.exercises.0.sets'],
              'nested error',
              'Не более 100',
            ),
          ),
        );
        server.handle = (r) =>
            sendJson(r, {'message': 'Нет доступа'}, status: 403);
        await expectLater(
          repository.record('trainees', 99),
          throwsA(isA<ApiError>().having((e) => e.statusCode, 'status', 403)),
        );
        expect(auth.user, isNotNull);
        server.handle = (r) =>
            sendJson(r, {'message': 'Unauthenticated'}, status: 401);
        await expectLater(
          repository.record('trainees', 1),
          throwsA(isA<ApiError>()),
        );
        expect(auth.user, isNull);
      },
    );
  });
}
