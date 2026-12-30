import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/schedule/data/training_repository.dart';

import '../../../support/mobile_api_server.dart';

TrainingDraft draft({
  String duration = '60',
  SubjectKind kind = SubjectKind.trainee,
}) => TrainingDraft(
  subject: TrainingSubject(2, 'Учебный получатель', kind),
  startsAt: DateTime.parse('2026-11-13T23:30:00+03:00'),
  duration: duration,
  location: ' Зал 1 ',
  color: 'blue',
  notes: ' ',
);

void main() {
  test('duration boundaries, midnight and timezone serialization', () {
    for (final invalid in [
      '',
      '0',
      '1441',
      '-1',
      '1.5',
      '999999999999999999999999',
    ]) {
      expect(TrainingDraft.validateDuration(invalid), isNotNull);
    }
    for (final valid in ['1', '60', '1440']) {
      expect(TrainingDraft.validateDuration(valid), isNull);
    }
    final body = draft().toJson();
    expect(body['starts_at'], '2026-11-13T20:30:00.000Z');
    expect(body['ends_at'], '2026-11-13T21:30:00.000Z');
    expect(
      DateTime.parse(body['ends_at'] as String)
          .add(const Duration(hours: 3))
          .day,
      14,
    );
    expect(body['location'], 'Зал 1');
    expect(body['notes'], isNull);
    expect(body['trainee_id'], 2);
    expect(body['training_group_id'], isNull);
    expect(body.containsKey('duration_minutes'), isFalse);
    final group = draft(kind: SubjectKind.group).toJson();
    expect(group['trainee_id'], isNull);
    expect(group['training_group_id'], 2);
    expect(group['status'], 'planned');
  });

  test('demo creates in-memory records isolated from later sessions', () async {
    final auth = AuthRepository();
    addTearDown(auth.dispose);
    auth.openDemo();
    final repository = TrainingRepository(auth);
    expect(await repository.subjects(SubjectKind.trainee), hasLength(3));
    expect(await repository.subjects(SubjectKind.group), hasLength(2));
    final before = await repository.forDay(draft().startsAt.toLocal());
    final saved = await repository.create(draft());
    expect(saved.id, 7);
    expect(
      await repository.forDay(saved.startsAt.toLocal()),
      hasLength(before.length + 1),
    );
    await auth.signOut();
    auth.openDemo();
    await expectLater(
      repository.subjects(SubjectKind.trainee),
      throwsA(isA<ApiError>()),
    );
    expect(
      (await TrainingRepository(auth).forDay(saved.startsAt.toLocal()))
          .map((item) => item.id),
      before.map((item) => item.id),
    );
  });

  group('HTTP integration', () {
    late MobileApiServer server;
    late AuthRepository auth;
    late TrainingRepository repository;
    setUp(() async {
      server = MobileApiServer();
      await server.start();
      auth = AuthRepository(isDemo: false, baseUrl: server.baseUrl);
      await auth.signIn(email: 'trainer@example.test', password: 'x');
      repository = TrainingRepository(auth);
    });
    tearDown(() async {
      auth.dispose();
      await server.close();
    });

    test('all pages, duplicate IDs, archived filtering and POST 201', () async {
      Map<String, dynamic>? posted;
      server.handle = (request) async {
        expect(
          request.headers.value('authorization'),
          'Bearer ${testToken['token']}',
        );
        if (request.method == 'POST') {
          posted = jsonDecode(
            await utf8.decoder.bind(request).join(),
          ) as Map<String, dynamic>;
          await sendJson(request, {
            'data': {
              ...posted!,
              'id': 42,
              'subject_name': 'Учебный получатель',
            },
          }, status: 201);
        } else {
          expect(request.uri.queryParameters['archived'], '0');
          final page = int.parse(request.uri.queryParameters['page']!);
          await sendJson(request, {
            'data': page == 1
                ? [
                    for (var i = 1; i <= 20; i++)
                      {'id': i, 'name': 'Клиент $i', 'archived_at': null},
                  ]
                : [
                    {'id': 20, 'name': 'Клиент 20'},
                    {'id': 21, 'name': 'Клиент 21'},
                    {'id': 22, 'name': 'Архив', 'archived_at': '2026-01-01'},
                  ],
            'meta': {'current_page': page, 'last_page': 2},
          });
        }
      };
      expect(await repository.subjects(SubjectKind.trainee), hasLength(21));
      expect((await repository.create(draft())).id, 42);
      expect(posted, draft().toJson());
    });

    test(
      'empty result, broken pagination, 422, 401 and no demo fallback',
      () async {
        server.handle = (r) => sendJson(r, {
          'data': [],
          'meta': {'current_page': 1, 'last_page': 1},
        });
        expect(await repository.subjects(SubjectKind.group), isEmpty);
        server.handle = (r) => sendJson(r, {
          'data': [],
          'meta': {'current_page': 1, 'last_page': 2},
        });
        await expectLater(
          repository.subjects(SubjectKind.group),
          throwsA(isA<ApiError>()),
        );
        server.handle = (r) => sendJson(r, {
          'message': 'Получатель в архиве',
          'errors': {
            'trainee_id': ['Выберите активного клиента.'],
          },
        }, status: 422);
        await expectLater(
          repository.create(draft()),
          throwsA(
            isA<ApiError>().having(
              (e) => e.errors['trainee_id'],
              'field',
              isNotNull,
            ),
          ),
        );
        server.handle = (r) => sendJson(r, {}, status: 401);
        await expectLater(
          repository.subjects(SubjectKind.trainee),
          throwsA(isA<ApiError>()),
        );
        expect(auth.user, isNull);
        expect(auth.isDemo, isFalse);
      },
    );

    test('day query uses local calendar boundaries converted to UTC', () async {
      final day = DateTime(2026, 11, 13);
      server.handle = (r) async {
        expect(r.uri.queryParameters['from'], day.toUtc().toIso8601String());
        expect(
          r.uri.queryParameters['to'],
          DateTime(2026, 11, 14).toUtc().toIso8601String(),
        );
        await sendJson(r, {
          'data': [],
          'meta': {'current_page': 1, 'last_page': 1},
        });
      };
      expect(await repository.forDay(day), isEmpty);
    });
  });
}
