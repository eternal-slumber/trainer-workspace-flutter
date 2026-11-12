import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/examples/presentation/guess_screen.dart';
import 'package:tr_workspace/features/schedule/data/training_repository.dart';
import 'package:tr_workspace/features/schedule/presentation/new_training_screen.dart';

class _ControlledRepository extends TrainingRepository {
  _ControlledRepository(super.auth);
  ApiError? failure;
  Completer<void>? pending;
  int calls = 0;
  @override
  Future<ScheduledTraining> create(TrainingDraft draft) async {
    calls++;
    if (pending != null) await pending!.future;
    if (failure != null) throw failure!;
    return super.create(draft);
  }
}

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(DropdownButtonFormField<int>));
  await tester.tap(find.byType(DropdownButtonFormField<int>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Анна Примерова').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(1), 'Зал 1');
}

void main() {
  late AuthRepository auth;
  late _ControlledRepository repository;
  setUp(() {
    auth = AuthRepository();
    auth.openDemo();
    repository = _ControlledRepository(auth);
  });
  tearDown(() => auth.dispose());

  testWidgets(
    'form validates and changing subject kind clears incompatible ID',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: NewTrainingScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Сохранить');
      expect(find.text('Выберите активного получателя.'), findsOneWidget);
      expect(find.text('Укажите место.'), findsOneWidget);
      expect(repository.calls, 0);
      await fill(tester);
      await tester.enterText(find.byType(TextFormField).first, '1441');
      await tap(tester, 'Сохранить');
      expect(find.text('Введите целое число от 1 до 1440.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '60');
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<SubjectKind>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<SubjectKind>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Группа').last);
      await tester.pumpAndSettle();
      await tap(tester, 'Сохранить');
      expect(repository.calls, 0);
      expect(find.text('Выберите активного получателя.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'save once, preserve form on rotation and display confirmed result',
    (tester) async {
      repository.pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(home: NewTrainingScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await fill(tester);
      final button = find.widgetWithText(FilledButton, 'Сохранить');
      await tester.ensureVisible(button);
      final queued = tester.widget<FilledButton>(button).onPressed!;
      await tester.tap(button);
      queued();
      await tester.pump();
      expect(repository.calls, 1);
      expect(find.text('Занятие создано на устройстве'), findsNothing);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(640, 320);
      addTearDown(tester.view.reset);
      await tester.pump();
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .elementAt(1)
            .controller
            .text,
        'Зал 1',
      );
      repository.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Занятие создано на устройстве'), findsOneWidget);
      expect(find.text('№1 — Анна Примерова'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '422 preserves fields; uncertain POST locks edits until list review',
    (tester) async {
      repository.failure = const ApiError(
        'Исправьте место.',
        statusCode: 422,
        errors: {'location': 'Место недоступно.'},
      );
      await tester.pumpWidget(
        MaterialApp(home: NewTrainingScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await fill(tester);
      await tap(tester, 'Сохранить');
      expect(find.text('Место недоступно.'), findsOneWidget);
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .elementAt(1)
            .controller
            .text,
        'Зал 1',
      );
      repository.failure = const ApiError('Сервер не ответил вовремя.');
      await tap(tester, 'Сохранить');
      expect(repository.calls, 2);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Сохранить'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).at(1)).enabled,
        isFalse,
      );
      await tap(tester, 'Проверить список за выбранный день');
      expect(find.text('Занятий за этот день нет.'), findsOneWidget);
      await tap(tester, 'Разрешить повторное сохранение');
      repository.failure = null;
      await tap(tester, 'Сохранить');
      expect(repository.calls, 3);
      expect(find.text('Занятие создано на устройстве'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small screen, large text, keyboard and game state across rotation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(home: NewTrainingScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await fill(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pump();
      await tester.ensureVisible(find.text('Сохранить'));
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpWidget(const MaterialApp(home: GuessScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tap(tester, 'Проверить');
      expect(find.text('Попыток: 0'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '50');
      await tap(tester, 'Проверить');
      expect(find.text('Попыток: 1'), findsOneWidget);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      expect(find.text('Попыток: 1'), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '50',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
