import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/app/app.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/schedule/data/training_repository.dart';
import 'package:tr_workspace/features/schedule/presentation/new_training_screen.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/appearance_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_editor_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_screens.dart';
import 'package:tr_workspace/features/workspace/presentation/subject_screens.dart';

import '../../support/local_store.dart';

Future<void> tap(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> input(WidgetTester tester, String field, String value) async {
  final target = find.byKey(ValueKey(field));
  await tester.ensureVisible(target);
  await tester.enterText(target, value);
  await tester.pump();
}

class _PendingRepository extends WorkspaceRepository {
  _PendingRepository(super.auth);
  Completer<void>? pending;
  ApiError? failure;
  int calls = 0;
  @override
  Future<Map<String, dynamic>> save(
    String resource,
    Map<String, dynamic> body, {
    int? id,
  }) async {
    calls++;
    await pending?.future;
    if (failure != null) throw failure!;
    return super.save(resource, body, id: id);
  }
}

void main() {
  late AuthRepository auth;
  late _PendingRepository repository;
  late TestLocalStore local;
  setUp(() {
    local = TestLocalStore()..install();
    auth = AuthRepository()..openDemo();
    repository = _PendingRepository(auth);
  });
  tearDown(() {
    local.dispose();
    repository.dispose();
    auth.dispose();
  });
  testWidgets(
    'tabs swipe and preserve selected date, query, type and archive on Back',
    (tester) async {
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Следующий день'));
      await tester.pumpAndSettle();
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final date =
          '${tomorrow.day.toString().padLeft(2, '0')}.${tomorrow.month.toString().padLeft(2, '0')}.${tomorrow.year}';
      await tester.drag(find.byType(TabBarView), const Offset(-650, 0));
      await tester.pumpAndSettle();
      expect(find.text('Добавить клиента'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Анна');
      await tester.pumpAndSettle();
      await tap(tester, 'Анна Примерова');
      expect(find.text('Карточка клиента'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'Анна',
      );
      await tester.tap(find.text('Расписание').first);
      await tester.pumpAndSettle();
      expect(find.text(date), findsOneWidget);
      await tester.tap(find.text('Клиенты').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'Анна',
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tap(tester, 'Группы');
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Планы').first);
      await tester.pumpAndSettle();
      expect(find.text('Общая подготовка'), findsOneWidget);
      await tester.tap(find.text('Клиенты').first);
      await tester.pumpAndSettle();
      expect(find.text('Добавить группу'), findsOneWidget);
      expect(find.text('Архив'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('archive confirmation preserves detail and restore', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SubjectDetailScreen(
          repository: repository,
          resource: 'trainees',
          id: 2,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'В архив');
    await tap(tester, 'Отмена');
    expect((await repository.record('trainees', 2))['archived_at'], isNull);
    await tap(tester, 'В архив');
    await tap(tester, 'В архив');
    expect(find.text('В архиве. История сохранена.'), findsOneWidget);
    expect(
      (await repository.record('trainees', 2))['training_history'],
      hasLength(1),
    );
    await tap(tester, 'Восстановить');
    expect((await repository.record('trainees', 2))['archived_at'], isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'plan edit retains nested draft on Back, rotation and 422 and guards duplicate save',
    (tester) async {
      final initial = await repository.record('training-plans', 1);
      repository.failure = const ApiError(
        'Ошибка блока',
        statusCode: 422,
        errors: {'blocks.0.exercises.0.sets': 'Не больше 100 подходов'},
      );
      repository.pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: PlanEditorScreen(repository: repository, initial: initial),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Открыть блок');
      await tap(tester, 'Редактировать упражнение');
      await input(tester, 'repetitions', '10–15');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Сохранить план');
      await tester.ensureVisible(save);
      final queued = tester.widget<FilledButton>(save).onPressed!;
      await tester.tap(save);
      queued();
      await tester.pump();
      expect(repository.calls, 1);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(640, 320);
      addTearDown(tester.view.reset);
      await tester.pump();
      repository.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Не больше 100 подходов'), findsOneWidget);
      await tap(tester, 'Открыть блок');
      await tap(tester, 'Редактировать упражнение');
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey('repetitions')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        '10–15',
      );
      expect(find.text('Не больше 100 подходов'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('unknown save result blocks repeated client creation', (
    tester,
  ) async {
    repository.failure = const ApiError('Соединение потеряно');
    await tester.pumpWidget(
      MaterialApp(
        home: SubjectEditorScreen(repository: repository, resource: 'trainees'),
      ),
    );
    await input(tester, 'name', 'Новый');
    await input(tester, 'level', 'Начальный');
    await input(tester, 'goal', 'Сила');
    await tap(tester, 'Сохранить');
    expect(repository.calls, 1);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Сохранить'))
          .onPressed,
      isNull,
    );
    expect(find.text('Вернуться и обновить'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(const ValueKey('name'))).enabled,
      isFalse,
    );
  });
  testWidgets(
    'complete updates schedule after confirmation and edits a single note',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: PlanDetailScreen(repository: repository, id: 1)),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Завершить план');
      await tap(tester, 'Отмена');
      expect(
        (await repository.record('scheduled-trainings', 1))['status'],
        'planned',
      );
      await tap(tester, 'Завершить план');
      await tap(tester, 'Завершить план');
      expect(
        (await repository.record('scheduled-trainings', 1))['status'],
        'completed',
      );
      await tap(tester, 'Добавить заметку');
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tap(tester, 'Средняя');
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tap(tester, 'Хороший');
      await input(tester, 'note', 'Первый итог');
      final tagField = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Новая метка',
      );
      await tester.enterText(tagField, 'пульс, дыхание');
      await tap(tester, 'Добавить метку');
      await tap(tester, 'Сохранить заметку');
      final original = (await repository.record(
        'training-plans',
        1,
      ))['training_note'];
      expect(original['tags'], ['пульс, дыхание']);
      await tap(tester, 'Редактировать заметку');
      await input(tester, 'note', 'Уточнённый итог');
      await tap(tester, 'Сохранить заметку');
      final edited = (await repository.record(
        'training-plans',
        1,
      ))['training_note'];
      expect(edited['id'], original['id']);
      expect(edited['note'], 'Уточнённый итог');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'existing archived receiver with plan is fixed while editing schedule',
    (tester) async {
      await repository.archive('trainees', 1);
      final training = await repository.record('scheduled-trainings', 1);
      await tester.pumpWidget(
        MaterialApp(
          home: NewTrainingScreen(
            repository: TrainingRepository(auth, workspace: repository),
            initial: training,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Анна Примерова'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      expect(find.byType(DropdownButtonFormField<SubjectKind>), findsNothing);
      repository.failure = const ApiError(
        'Получатель недоступен',
        statusCode: 422,
        errors: {'trainee_id': 'Обновите карточку занятия'},
      );
      await tap(tester, 'Сохранить');
      expect(find.text('Обновите карточку занятия'), findsOneWidget);
      await tap(tester, 'Сохранить');
      expect(repository.calls, 2);
      expect(find.textContaining('Анна Примерова'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'appearance applies only confirmed preview and calls native Toast',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('trainer_workspace/toast');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: AppearanceScreen()));
      await tap(tester, 'Выбрать фон');
      await tap(tester, 'Зелёный');
      await tap(tester, 'Отмена');
      expect(calls, isEmpty);
      expect(find.text('Предпросмотр'), findsOneWidget);
      await tap(tester, 'Выбрать фон');
      await tap(tester, 'Жёлтый');
      await tap(tester, 'Применить');
      expect(calls.single.method, 'show');
      expect(calls.single.arguments, 'Жёлтый');
      final preview = tester.widget<Container>(
        find.byKey(const ValueKey('background-preview')),
      );
      expect(preview.color, const Color(0xFFFFF59D));
      await tap(tester, 'Выбрать фон');
      await tap(tester, 'Красный');
      await tap(tester, 'Отмена');
      expect(
        tester
            .widget<Container>(find.byKey(const ValueKey('background-preview')))
            .color,
        preview.color,
      );
      expect(calls, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
