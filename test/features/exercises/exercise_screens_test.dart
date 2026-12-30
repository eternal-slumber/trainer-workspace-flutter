import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/core/theme/app_theme.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/examples/domain/exercise_deck.dart';
import 'package:tr_workspace/features/examples/presentation/exercise_cards_screen.dart';
import 'package:tr_workspace/features/exercises/data/exercise_repository.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_detail_screen.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_illustration.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_library_screen.dart';

class _EmptyRepository extends ExerciseRepository {
  _EmptyRepository(super.auth);
  @override
  Future<ExercisePage> search({String query = '', int page = 1}) async =>
      const ExercisePage([], 1, 1);
  @override
  Future<Exercise> find(int id) async =>
      throw const ApiError('Упражнение недоступно.', statusCode: 404);
}

Future<void> tap(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Widget app(Widget screen) => MaterialApp(theme: buildAppTheme(), home: screen);

void main() {
  testWidgets(
    'local illustrations follow movement and load metadata with fallback',
    (tester) async {
      for (final (load, movement, expected) in [
        ('strength', 'squat', Icons.fitness_center_outlined),
        ('cardio', 'run', Icons.directions_run_outlined),
        ('warmup', null, Icons.accessibility_new_outlined),
        ('mobility', 'stretch', Icons.self_improvement_outlined),
        ('strength', 'run', Icons.directions_run_outlined),
        ('unknown', null, Icons.image_not_supported_outlined),
      ]) {
        await tester.pumpWidget(
          app(
            Scaffold(
              body: ExerciseIllustration(
                loadType: load,
                movementPattern: movement,
              ),
            ),
          ),
        );
        expect(find.byIcon(expected), findsOneWidget);
        expect(find.text('Учебная иллюстрация'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  late AuthRepository auth;
  late ExerciseDeck deck;
  setUp(() {
    auth = AuthRepository()..openDemo();
    deck = ExerciseDeck();
  });
  tearDown(() => auth.dispose());

  testWidgets('search, detail, full text and Back preserve query', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        ExerciseLibraryScreen(repository: ExerciseRepository(auth), deck: deck),
      ),
    );
    await tester.pumpAndSettle();
    final query = find.byKey(const Key('search_query'));
    await tester.enterText(query, 'Приседания');
    await tap(tester, 'Найти');
    expect(find.widgetWithText(ListTile, 'Приседания'), findsOneWidget);
    await tap(tester, 'Приседания');
    expect(find.byType(ExerciseIllustration), findsOneWidget);
    expect(find.text('Системное упражнение'), findsOneWidget);
    await tester.ensureVisible(find.text('Противопоказания'));
    expect(
      find.text(
        'Учебные сведения об ограничениях. Учитывайте индивидуальную запись клиента.',
      ),
      findsOneWidget,
    );
    expect(find.text('Редактировать'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(query).controller!.text, 'Приседания');
    await tester.enterText(query, 'не существует');
    await tap(tester, 'Найти');
    expect(find.text('По вашему запросу ничего не найдено.'), findsOneWidget);
    await tester.enterText(query, 'я' * 101);
    await tap(tester, 'Найти');
    expect(find.text('Не более 100 символов.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty library differs from empty search; inaccessible detail has retry',
    (tester) async {
      final repository = _EmptyRepository(auth);
      await tester.pumpWidget(
        app(ExerciseLibraryScreen(repository: repository, deck: deck)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Библиотека пуста.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('search_query')), 'тест');
      await tap(tester, 'Найти');
      expect(find.text('По вашему запросу ничего не найдено.'), findsOneWidget);
      await tester.pumpWidget(
        app(ExerciseDetailScreen(repository: repository, id: 41)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Упражнение недоступно.'), findsOneWidget);
      await tap(tester, 'Повторить');
      expect(find.text('Упражнение недоступно.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'local cards work offline, ignore queued double votes, finish and restart',
    (tester) async {
      var networkAttempts = 0;
      await HttpOverrides.runZoned(
        () async {
          await tester.pumpWidget(app(ExerciseCardsScreen(deck: deck)));
          await tester.pumpAndSettle();
          expect(
            find.text('Оценки сохраняются на этом устройстве'),
            findsOneWidget,
          );
          final first = find.byKey(const Key('like_button'));
          await tester.ensureVisible(first);
          final queued = tester.widget<OutlinedButton>(first).onPressed!;
          await tester.tap(first);
          queued();
          queued();
          await tester.pumpAndSettle();
          expect(deck.index, 1);
          expect(deck.ratings, hasLength(1));
          for (var i = 1; i < 4; i++) {
            final vote = find.byKey(
              Key(i.isEven ? 'like_button' : 'dislike_button'),
            );
            await tester.ensureVisible(vote);
            await tester.tap(vote);
            await tester.pumpAndSettle();
          }
          expect(find.text('Карточки закончились'), findsOneWidget);
          expect(find.text('Оценено карточек: 4'), findsOneWidget);
          await tap(tester, 'Начать заново');
          expect(deck.index, 0);
          expect(deck.ratings, isEmpty);
          await tester.enterText(
            find.byKey(const Key('card_search_query')),
            'Растяжка',
          );
          await tap(tester, 'Найти');
          expect(deck.current!.id, 4);
          expect(find.text('Карточка 1 из 1'), findsOneWidget);
          await tester.enterText(
            find.byKey(const Key('card_search_query')),
            'не существует',
          );
          await tap(tester, 'Найти');
          expect(find.text('Карточки не найдены'), findsOneWidget);
        },
        createHttpClient: (_) {
          networkAttempts++;
          throw const SocketException('Offline');
        },
      );
      expect(networkAttempts, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cards and complete detail support large text, landscape and accessible controls',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(app(ExerciseCardsScreen(deck: deck)));
        await tester.pumpAndSettle();
        await tap(tester, 'Нравится');
        expect(deck.index, 1);
        tester.view.physicalSize = const Size(568, 320);
        await tester.pumpAndSettle();
        expect(deck.index, 1);
        expect(deck.ratings, hasLength(1));
        await tester.ensureVisible(find.text('Не нравится'));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(find.bySemanticsLabel('Бег и кардио'), findsOneWidget);
        await tester.pumpWidget(
          app(
            ExerciseDetailScreen(repository: ExerciseRepository(auth), id: 4),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Метки'));
        expect(find.text('Не указано'), findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
