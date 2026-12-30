import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/app/app.dart';
import 'package:tr_workspace/features/workspace/presentation/month_calendar.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/schedule/presentation/new_training_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_list_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_screens.dart';
import 'package:tr_workspace/features/workspace/presentation/subject_screens.dart';

import '../../support/local_store.dart';
import '../../support/workspace_navigation.dart';

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  late AuthRepository auth;
  late TestLocalStore local;
  setUp(() {
    local = TestLocalStore()..install();
    auth = AuthRepository()..openDemo();
  });
  tearDown(() {
    local.dispose();
    auth.dispose();
  });

  testWidgets(
    'root tabs preserve calendar, query and archive; Android Back returns to overview',
    (tester) async {
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(tester.getSize(find.byType(NavigationBar)).height, 64);
      expect(find.byTooltip('Меню'), findsNothing);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await openWorkspaceSection(tester, 'Календарь');
      await tester.ensureVisible(find.byTooltip('Следующий день'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Следующий день'));
      await tester.pumpAndSettle();
      final day = tester
          .widget<MonthCalendar>(find.byType(MonthCalendar))
          .selectedDate;
      await openWorkspaceSection(tester, 'Клиенты');
      await tester.enterText(find.byType(TextField), 'Анна');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SegmentedButton<bool>, 'Архив'));
      await tester.pumpAndSettle();
      await openWorkspaceSection(tester, 'Ещё');
      await openWorkspaceSection(tester, 'Календарь');
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        day,
      );
      await openWorkspaceSection(tester, 'Клиенты');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Анна',
      );
      expect(
        tester
            .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
            .selected,
        {true},
      );
      expect(navigator.canPop(), isFalse);
      await back(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expect(navigator.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'client → training form uses one stack, hides the bar and returns to the same query',
    (tester) async {
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      await openWorkspaceSection(tester, 'Клиенты');
      await tester.enterText(find.byType(TextField), 'Анна');
      await tester.pumpAndSettle();
      await tapText(tester, 'Анна Примерова');
      expect(find.byType(SubjectDetailScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tapText(tester, 'Назначить занятие');
      expect(find.byType(NewTrainingScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(Navigator), findsOneWidget);
      await back(tester);
      expect(find.byType(SubjectDetailScreen), findsOneWidget);
      await back(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Анна',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'plans keep status and scroll after detail, Back to More and reopening',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      await openWorkspaceSection(tester, 'Планы тренировок');
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tapText(tester, 'Черновик');
      final row = find.text('Общая подготовка');
      await tester.scrollUntilVisible(
        row,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final offset = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(PlanDetailScreen), findsOneWidget);
      await back(tester);
      expect(find.byType(PlanListScreen), findsOneWidget);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        offset,
      );
      await back(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      await openWorkspaceSection(tester, 'Обзор');
      await openWorkspaceSection(tester, 'Планы тренировок');
      expect(find.text('Все планы'), findsNothing);
      expect(find.text('Завершённый учебный план'), findsNothing);
      expect(find.text('Общая подготовка'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('groups keep search and archive on reopening from More', (
    tester,
  ) async {
    await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
    await tester.pumpAndSettle();
    await openWorkspaceSection(tester, 'Группы');
    await tester.enterText(find.byType(TextField), 'Утренняя');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SegmentedButton<bool>, 'Архив'));
    await tester.pumpAndSettle();
    await back(tester);
    await openWorkspaceSection(tester, 'Календарь');
    await openWorkspaceSection(tester, 'Группы');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'Утренняя',
    );
    expect(
      tester
          .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
          .selected,
      {true},
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('More retains tools, labs and settings, each returns to More', (
    tester,
  ) async {
    await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
    await tester.pumpAndSettle();
    for (final title in [
      'Статистика',
      'Черновики',
      'Лабораторные примеры',
      'Оформление',
      'Подключение',
      'О приложении',
    ]) {
      await openWorkspaceSection(tester, title);
      expect(find.byType(NavigationBar), findsNothing, reason: title);
      expect(find.byType(BackButton), findsOneWidget, reason: title);
      await back(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expect(find.byType(Navigator), findsOneWidget);
      expect(tester.takeException(), isNull, reason: title);
    }
  });

  testWidgets(
    'compact bar respects bottom safe area and accessible targets at 320px and text ×2',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.padding = const FakeViewPadding(bottom: 24, top: 24);
      tester.view.viewPadding = const FakeViewPadding(bottom: 24, top: 24);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
        await tester.pumpAndSettle();
        final bar = find.byType(NavigationBar);
        expect(tester.getRect(bar).bottom, 544);
        expect(tester.getSize(bar).height, 88);
        for (final destination in tester.widgetList<NavigationDestination>(
          find.byType(NavigationDestination),
        )) {
          final size = tester.getSize(find.byWidget(destination));
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
          final destinationFinder = find.byWidget(destination);
          final icon = tester.getRect(
            find
                .descendant(of: destinationFinder, matching: find.byType(Icon))
                .first,
          );
          final label = tester.getRect(
            find.descendant(
              of: destinationFinder,
              matching: find.text(destination.label),
            ),
          );
          expect(icon.top, greaterThanOrEqualTo(tester.getRect(bar).top));
          expect(label.bottom, lessThanOrEqualTo(tester.getRect(bar).bottom));
        }
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await openWorkspaceSection(tester, 'Клиенты');
        await tester.showKeyboard(find.byType(TextField));
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
