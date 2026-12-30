import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/app/app.dart';
import 'package:tr_workspace/features/workspace/presentation/month_calendar.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_list_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_editor_screen.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_editor_screen.dart';

import '../../support/workspace_navigation.dart';

void main() {
  testWidgets('day arrows keep the visible month after scrolling', (
    tester,
  ) async {
    final auth = AuthRepository()..openDemo();
    addTearDown(auth.dispose);
    await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
    await tester.pumpAndSettle();
    await openWorkspaceSection(tester, 'Календарь');
    final calendar = find.byType(MonthCalendar);
    tester
        .widget<MonthCalendar>(calendar)
        .onDateChanged(DateTime(2024, 12, 31));
    await tester.pumpAndSettle();
    final list = find.byKey(
      const PageStorageKey('records:scheduled-trainings'),
    );
    await tester.dragFrom(
      tester.getTopLeft(list) + const Offset(8, 100),
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    for (final (tooltip, expected) in [
      ('Следующий день', DateTime(2025, 1, 1)),
      ('Предыдущий день', DateTime(2024, 12, 31)),
    ]) {
      await tester.ensureVisible(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
      expect(tester.widget<MonthCalendar>(calendar).selectedDate, expected);
      final month = MaterialLocalizations.of(tester.element(calendar))
          .formatMonthYear(expected);
      expect(
        find.descendant(of: calendar, matching: find.text(month)),
        findsOneWidget,
      );
    }
    tester.widget<MonthCalendar>(calendar).onDateChanged(DateTime(2024, 1, 31));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Следующий месяц'));
    await tester.tap(find.byTooltip('Следующий месяц'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MonthCalendar>(calendar).selectedDate,
      DateTime(2024, 2, 29),
    );
    expect(tester.widget<MonthCalendar>(calendar).month, DateTime(2024, 2));
    tester
        .widget<MonthCalendar>(calendar)
        .onDateChanged(DateTime(2024, 12, 31));
    await tester.pumpAndSettle();
    await tester.ensureVisible(calendar);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: calendar, matching: find.text('15')).hitTestable(),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<MonthCalendar>(calendar).selectedDate,
      DateTime(2024, 12, 15),
    );
    expect(find.textContaining('Смахните здесь'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar month selection filters sessions and the day grid restores today',
    (tester) async {
      final auth = AuthRepository()..openDemo();
      addTearDown(auth.dispose);
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      await openWorkspaceSection(tester, 'Календарь');
      await tester.tap(find.byTooltip('Следующий месяц'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20').hitTestable());
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        DateTime(now.year, now.month + 1, 20),
      );
      // Drag the list gutter so the calendar's own day grid does not receive the gesture.
      final list = find.byKey(
        const PageStorageKey('records:scheduled-trainings'),
      );
      await tester.dragFrom(
        tester.getTopLeft(list) + const Offset(8, 100),
        const Offset(0, -350),
      );
      await tester.pumpAndSettle();
      expect(find.text('На этот день занятий нет'), findsOneWidget);
      expect(find.textContaining('Анна Примерова'), findsNothing);
      expect(find.text('Сегодня'), findsNothing);
      expect(
        find.widgetWithText(OutlinedButton, 'Новое занятие'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byTooltip('Предыдущий месяц'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Предыдущий месяц'));
      await tester.pumpAndSettle();
      final today = find.byKey(ValueKey(DateUtils.dateOnly(now)));
      await tester.ensureVisible(today);
      await tester.pumpAndSettle();
      await tester.tap(today);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        DateUtils.dateOnly(now),
      );
      await tester.scrollUntilVisible(
        find.textContaining('09:00–09:45'),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(
                const PageStorageKey('records:scheduled-trainings'),
              ),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.textContaining('Анна Примерова'), findsOneWidget);
    },
  );

  testWidgets('exercise form saves and edits the same library record', (
    tester,
  ) async {
    final auth = AuthRepository()..openDemo();
    addTearDown(auth.dispose);
    await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
    await tester.pumpAndSettle();
    await openWorkspaceSection(tester, 'Упражнения');
    await tester.tap(find.text('Добавить упражнение'));
    await tester.pumpAndSettle();
    for (final (key, text) in [
      ('name', 'Моё новое упражнение'),
      ('description', 'Описание упражнения'),
      ('goal', 'Развитие силы'),
    ]) {
      final field = find.byKey(ValueKey(key));
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Сохранить упражнение'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить упражнение'));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseEditorScreen), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Моё новое упражнение'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Моё новое упражнение'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name')),
      'Изменённое упражнение',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Сохранить упражнение'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить упражнение'));
    await tester.pumpAndSettle();
    expect(find.text('Изменённое упражнение'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Изменённое упражнение'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Изменённое упражнение'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('six sections at 320px, text $scale, $brightness', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final auth = AuthRepository()..openDemo();
        addTearDown(auth.dispose);
        await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
          brightness,
        );
        for (final title in ['Календарь', 'Клиенты', 'Ещё', 'Обзор']) {
          await openWorkspaceSection(tester, title);
          expect(tester.takeException(), isNull, reason: title);
        }
        for (final title in ['Группы', 'Упражнения', 'Планы тренировок']) {
          await openWorkspaceSection(tester, title);
          expect(tester.takeException(), isNull, reason: title);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        }
        await openWorkspaceSection(tester, 'Упражнения');
        await tester.ensureVisible(find.text('Добавить упражнение'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Добавить упражнение'));
        await tester.pumpAndSettle();
        expect(find.byType(ExerciseEditorScreen), findsOneWidget);
        await tester.showKeyboard(find.byKey(const ValueKey('name')));
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        final save = find.text('Сохранить упражнение');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        expect(tester.getRect(save).bottom, lessThanOrEqualTo(328));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'plan list creates through existing editor and cancellation writes nothing',
    (tester) async {
      final auth = AuthRepository()..openDemo();
      final repository = WorkspaceRepository(auth);
      addTearDown(repository.dispose);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PlanListScreen(repository: repository)),
        ),
      );
      await tester.pumpAndSettle();
      final before = await repository.all('training-plans');
      await tester.tap(find.text('Создать план'));
      await tester.pumpAndSettle();
      expect(find.text('Выберите занятие'), findsOneWidget);
      await tester.tap(find.text('Утренняя группа'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanEditorScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await repository.all('training-plans')).length, before.length);
    },
  );
}
