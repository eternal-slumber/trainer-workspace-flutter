import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/calendar_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/month_calendar.dart';

void main() {
  testWidgets('calendar fits four, five and six weeks and leap February', (
    tester,
  ) async {
    for (final (month, days, weeks) in [
      (DateTime(2021, 2), 28, 4),
      (DateTime(2024, 2), 29, 5),
      (DateTime(2026, 11), 30, 6),
      (DateTime(2025, 1), 31, 5),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ru')],
          home: Scaffold(
            body: MonthCalendar(
              month: month,
              selectedDate: month,
              markedDays: {month},
              onDateChanged: (_) {},
              onMonthChanged: (_) {},
              onChooseDate: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = find.byKey(ValueKey(month));
      final last = find.byKey(
        ValueKey(DateTime(month.year, month.month, days)),
      );
      expect(first, findsOneWidget);
      expect(last, findsOneWidget);
      expect(
        find.byKey(ValueKey('training-day-${month.toIso8601String()}')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(last).dy - tester.getTopLeft(first).dy,
        (weeks - 1) * 48,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('month markers follow a training moved between days and months', (
    tester,
  ) async {
    final auth = AuthRepository()..openDemo();
    final repository = WorkspaceRepository(auth);
    addTearDown(() {
      repository.dispose();
      auth.dispose();
    });
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 12);
    final to = DateTime(now.year, now.month, 13);
    final training = await repository.save('scheduled-trainings', {
      'trainee_id': 1,
      'training_group_id': null,
      'starts_at': DateTime(
        from.year,
        from.month,
        from.day,
        16,
      ).toUtc().toIso8601String(),
      'ends_at': DateTime(
        from.year,
        from.month,
        from.day,
        17,
      ).toUtc().toIso8601String(),
      'location': 'Зал',
      'color': 'blue',
      'status': 'planned',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CalendarScreen(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    Set<DateTime> marks() =>
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).markedDays;
    expect(marks(), contains(from));
    await repository.save('scheduled-trainings', {
      'starts_at': DateTime(
        to.year,
        to.month,
        to.day,
        16,
      ).toUtc().toIso8601String(),
      'ends_at': DateTime(
        to.year,
        to.month,
        to.day,
        17,
      ).toUtc().toIso8601String(),
    }, id: training['id'] as int);
    await tester.pumpAndSettle();
    expect(marks(), contains(to));
    final other = await repository.all(
      'scheduled-trainings',
      query: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
      },
    );
    expect(marks().contains(from), other.isNotEmpty);
    final nextMonth = DateTime(now.year, now.month + 1, 13);
    await repository.save('scheduled-trainings', {
      'starts_at': DateTime(
        nextMonth.year,
        nextMonth.month,
        nextMonth.day,
        16,
      ).toUtc().toIso8601String(),
      'ends_at': DateTime(
        nextMonth.year,
        nextMonth.month,
        nextMonth.day,
        17,
      ).toUtc().toIso8601String(),
    }, id: training['id'] as int);
    await tester.pumpAndSettle();
    expect(marks(), isNot(contains(nextMonth)));
    tester
        .widget<MonthCalendar>(find.byType(MonthCalendar))
        .onMonthChanged(DateTime(nextMonth.year, nextMonth.month));
    await tester.pumpAndSettle();
    expect(marks(), contains(nextMonth));
    expect(tester.takeException(), isNull);
  });
}
