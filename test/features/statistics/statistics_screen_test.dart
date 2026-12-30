import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/statistics/domain/training_statistics.dart';
import 'package:tr_workspace/features/statistics/presentation/statistics_screen.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';

class _PeriodRepository extends WorkspaceRepository {
  _PeriodRepository(super.auth);
  final now = DateTime.now();
  Map<String, String> lastQuery = {};

  @override
  Future<List<Map<String, dynamic>>> all(
    String resource, {
    Map<String, String> query = const {},
  }) async {
    lastQuery = query;
    final from = DateTime.parse(query['from']!);
    final to = DateTime.parse(query['to']!);
    return [
      for (final (offset, status) in [
        (0, 'planned'),
        (10, 'completed'),
        (20, 'cancelled'),
        (2, 'new_server_status'),
      ])
        if (!DateTime(
              now.year,
              now.month,
              now.day - offset,
              12,
            ).toUtc().isBefore(from) &&
            DateTime(
              now.year,
              now.month,
              now.day - offset,
              12,
            ).toUtc().isBefore(to))
          {'status': status},
    ];
  }
}

Widget _app(WorkspaceRepository repository, Brightness brightness) =>
    MaterialApp(
      theme: ThemeData(useMaterial3: true, brightness: brightness),
      locale: const Locale('ru'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ru')],
      home: StatisticsScreen(repository: repository),
    );

void _metric(String label, int value) {
  final card = find
      .ancestor(of: find.text(label), matching: find.byType(Card))
      .first;
  expect(
    find.descendant(of: card, matching: find.text('$value')),
    findsOneWidget,
  );
}

void main() {
  testWidgets(
    'period updates metrics, inline chart, statuses and empty state together',
    (tester) async {
      final auth = AuthRepository()..openDemo();
      final repository = _PeriodRepository(auth);
      addTearDown(() {
        repository.dispose();
        auth.dispose();
      });
      await tester.pumpWidget(_app(repository, Brightness.light));
      await tester.pumpAndSettle();
      final today = DateUtils.dateOnly(repository.now);
      expect(
        repository.lastQuery,
        statisticsRange(
          DateTime(today.year, today.month, today.day - 6),
          today,
        ),
      );
      _metric('Всего занятий', 2);
      _metric('Завершено', 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('statistics_donut')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.text('Другие'), findsOneWidget);
      expect(find.text('Круговая диаграмма'), findsNothing);
      await tester.tap(find.text('30 дней'));
      await tester.pumpAndSettle();
      expect(
        repository.lastQuery,
        statisticsRange(
          DateTime(today.year, today.month, today.day - 29),
          today,
        ),
      );
      _metric('Всего занятий', 4);
      _metric('Завершено', 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('statistics_donut')),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
      expect(find.text('Запланировано'), findsOneWidget);
      expect(find.text('Отменено'), findsOneWidget);

      Future<void> choose(DateTime first, DateTime last) async {
        await tester.tap(find.text('Выбрать даты'));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(DateRangePickerDialog)))
            .pop(DateTimeRange(start: first, end: last));
        await tester.pumpAndSettle();
        expect(repository.lastQuery, statisticsRange(first, last));
      }

      final cancelledDay = DateTime(today.year, today.month, today.day - 20);
      await choose(cancelledDay, cancelledDay);
      _metric('Всего занятий', 1);
      _metric('Завершено', 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('statistics_donut')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Другие'), findsNothing);
      final emptyDay = DateTime(today.year, today.month, today.day - 50);
      await choose(emptyDay, emptyDay);
      _metric('Всего занятий', 0);
      _metric('Завершено', 0);
      expect(find.text('Нет занятий за период'), findsOneWidget);
      expect(find.byKey(const Key('statistics_donut')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inline chart and full legend fit 320dp with large text in both themes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final auth = AuthRepository()..openDemo();
      final repository = _PeriodRepository(auth);
      addTearDown(() {
        repository.dispose();
        auth.dispose();
      });
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(_app(repository, brightness));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('30 дней'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('30 дней'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Другие'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Запланировано'), findsOneWidget);
        expect(find.text('Отменено'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
