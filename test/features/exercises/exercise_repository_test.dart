import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/examples/domain/exercise_deck.dart';
import 'package:tr_workspace/features/exercises/data/exercise_repository.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_search_controller.dart';

import '../../support/mobile_api_server.dart';

const exerciseJson = {
  'id': 41,
  'user_id': null,
  'name': 'Присед & бег',
  'description': 'Полное описание.',
  'goal': 'Общая подготовка',
  'difficulty': 'Лёгкая',
  'is_system': true,
  'can_manage': true,
  'equipment': null,
  'duration_minutes': null,
  'muscle_groups': ['Ноги'],
  'load_type': 'future_load',
  'movement_pattern': 'future_movement',
  'contraindications': null,
  'age_min': null,
  'age_max': 70,
  'tags': ['Учебное'],
};

class _PendingRepository extends ExerciseRepository {
  _PendingRepository(super.auth);
  final pending = <String, Completer<ExercisePage>>{};
  @override
  Future<ExercisePage> search({String query = '', int page = 1}) =>
      (pending['$query:$page'] = Completer<ExercisePage>()).future;
}

void main() {
  test(
    'DTO preserves nullable and future codes, denies managing system exercise',
    () {
      final exercise = Exercise.fromJson(exerciseJson);
      expect(exercise.description, 'Полное описание.');
      expect(exercise.loadType, 'future_load');
      expect(exercise.movementPattern, 'future_movement');
      expect(exercise.equipment, isNull);
      expect(exercise.durationMinutes, isNull);
      expect(exercise.ageMin, isNull);
      expect(exercise.ageMax, 70);
      expect(exercise.canManage, isFalse);
      expect(
        Exercise.fromJson({...exerciseJson, 'is_system': false}).canManage,
        isTrue,
      );
      expect(Exercise.fromJson({...exerciseJson, 'tags': null}).tags, isEmpty);
      expect(
        () => Exercise.fromJson({
          ...exerciseJson,
          'tags': [1],
        }),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => Exercise.fromJson({...exerciseJson, 'id': 0}),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => Exercise.fromJson({...exerciseJson, 'age_min': 80}),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => Exercise.fromJson({...exerciseJson, 'duration_minutes': '5'}),
        throwsA(isA<ApiError>()),
      );
      expect(
        Exercise.fromJson({...exerciseJson, 'difficulty': 'Новая сложность'})
            .difficulty,
        'Новая сложность',
      );
    },
  );

  test('demo search and detail keep full schema; changed session rejects old repository', () async {
    final auth = AuthRepository()..openDemo();
    addTearDown(auth.dispose);
    final repository = ExerciseRepository(auth);
    final all = await repository.search();
    expect(all.items, hasLength(4));
    expect(all.items.last.isSystem, isFalse);
    expect((await repository.search(query: ' присед ')).items.single.id, 1);
    expect(
      (await repository.search(query: 'нет такого упражнения')).items,
      isEmpty,
    );
    expect((await repository.find(1)).muscleGroups, contains('Ноги'));
    await expectLater(
      repository.find(999),
      throwsA(isA<ApiError>().having((e) => e.statusCode, 'status', 404)),
    );
    await expectLater(
      repository.search(query: 'я' * 101),
      throwsA(isA<ApiError>()),
    );
    await auth.signOut();
    auth.openDemo();
    await expectLater(repository.search(), throwsA(isA<ApiError>()));
  });

  test(
    'slow old search and old next page cannot overwrite a new search',
    () async {
      final auth = AuthRepository()..openDemo();
      addTearDown(auth.dispose);
      final repository = _PendingRepository(auth);
      final controller = ExerciseSearchController(repository);
      final old = controller.search('old');
      final newer = controller.search('new');
      repository.pending['new:1']!.complete(
        ExercisePage(
          [
            Exercise.fromJson({...exerciseJson, 'id': 2}),
          ],
          1,
          2,
        ),
      );
      await newer;
      repository.pending['old:1']!.completeError(const ApiError('Old error'));
      await old;
      expect(controller.query, 'new');
      expect(controller.items.single.id, 2);
      expect(controller.error, isNull);
      final next = controller.nextPage();
      final latest = controller.search('latest');
      repository.pending['latest:1']!.complete(
        ExercisePage(
          [
            Exercise.fromJson({...exerciseJson, 'id': 3}),
          ],
          1,
          1,
        ),
      );
      await latest;
      repository.pending['new:2']!.complete(
        ExercisePage(
          [
            Exercise.fromJson({...exerciseJson, 'id': 4}),
          ],
          2,
          2,
        ),
      );
      await next;
      expect(controller.items.single.id, 3);
      expect(controller.hasMore, isFalse);
      final disposed = controller.search('disposed');
      controller.dispose();
      repository.pending['disposed:1']!.complete(const ExercisePage([], 1, 1));
      await disposed;
    },
  );

  test('local ratings advance once per displayed ID and survive search until restart', () {
    final deck = ExerciseDeck();
    expect(deck.cards, hasLength(4));
    final first = deck.current!.id;
    deck.rate(first, true);
    deck.rate(first, false);
    expect(deck.index, 1);
    expect(deck.ratings[first], isTrue);
    while (deck.current != null) {
      deck.rate(deck.current!.id, false);
    }
    expect(deck.ratings, hasLength(4));
    expect(deck.current, isNull);
    deck.rate(99, true);
    expect(deck.index, 4);
    deck.search('  ПРИСЕД ');
    expect(deck.current!.id, first);
    expect(deck.ratings[first], isTrue);
    deck.search('нет такого');
    expect(deck.cards, isEmpty);
    expect(deck.current, isNull);
    expect(() => deck.search('a' * 101), throwsArgumentError);
    deck.restart();
    expect(deck.current!.id, first);
    expect(deck.ratings, isEmpty);
    expect(deck.query, isEmpty);
  });

  group('HTTP contract', () {
    late MobileApiServer server;
    late AuthRepository auth;
    late ExerciseRepository repository;
    setUp(() async {
      server = MobileApiServer();
      await server.start();
      auth = AuthRepository(isDemo: false, baseUrl: server.baseUrl);
      await auth.signIn(email: 'trainer@example.test', password: 'x');
      repository = ExerciseRepository(auth);
    });
    tearDown(() async {
      auth.dispose();
      await server.close();
    });

    test('UTF-8 query encoding, two pages, deduplication, full detail; no rating endpoint', () async {
      server.handle = (request) async {
        expect(request.method, 'GET');
        expect(
          request.headers.value('authorization'),
          'Bearer ${testToken['token']}',
        );
        if (request.uri.path.endsWith('/41')) {
          await sendJson(request, {'data': exerciseJson});
          return;
        }
        expect(request.uri.queryParameters['q'], 'Присед & бег');
        expect(request.uri.queryParameters['per_page'], '20');
        final page = int.parse(request.uri.queryParameters['page']!);
        await sendJson(request, {
          'data': [
            exerciseJson,
            if (page == 2) {...exerciseJson, 'id': 42},
          ],
          'meta': {'current_page': page, 'last_page': 2},
        });
      };
      final controller = ExerciseSearchController(repository);
      addTearDown(controller.dispose);
      await controller.search(' Присед & бег ');
      await controller.nextPage();
      expect(controller.items.map((e) => e.id), [41, 42]);
      expect(controller.hasMore, isFalse);
      expect((await repository.find(41)).description, 'Полное описание.');
      final count = server.requests.length;
      final deck = ExerciseDeck();
      for (final card in exerciseCards) {
        deck.rate(card.id, true);
      }
      expect(server.requests.length, count);
    });

    test(
      'next page failure retains records and retries the same page',
      () async {
        var fail = true;
        final requested = <int>[];
        server.handle = (r) async {
          final page = int.parse(r.uri.queryParameters['page']!);
          requested.add(page);
          if (page == 2 && fail) {
            await sendJson(r, {}, status: 503);
            return;
          }
          await sendJson(r, {
            'data': [
              {...exerciseJson, 'id': page},
            ],
            'meta': {'current_page': page, 'last_page': 2},
          });
        };
        final controller = ExerciseSearchController(repository);
        addTearDown(controller.dispose);
        await controller.search('');
        await controller.nextPage();
        expect(controller.items.single.id, 1);
        expect(controller.error, isNotNull);
        expect(controller.hasMore, isTrue);
        fail = false;
        await controller.nextPage();
        expect(controller.items.map((e) => e.id), [1, 2]);
        expect(requested, [1, 2, 2]);
      },
    );

    test(
      'empty library, invalid pagination, 404 and 401 are distinct',
      () async {
        server.handle = (r) => sendJson(r, {
          'data': [],
          'meta': {'current_page': 1, 'last_page': 1},
        });
        expect((await repository.search()).items, isEmpty);
        server.handle = (r) => sendJson(r, {
          'data': [],
          'meta': {'current_page': 2, 'last_page': 2},
        });
        await expectLater(repository.search(), throwsA(isA<ApiError>()));
        server.handle = (r) => sendJson(r, {}, status: 404);
        await expectLater(
          repository.find(41),
          throwsA(
            isA<ApiError>().having(
              (e) => e.message,
              'message',
              contains('Упражнение недоступно'),
            ),
          ),
        );
        expect(auth.user, isNotNull);
        server.handle = (r) => sendJson(r, {}, status: 401);
        await expectLater(repository.search(), throwsA(isA<ApiError>()));
        expect(auth.user, isNull);
        expect(auth.isDemo, isFalse);
      },
    );
  });
}
