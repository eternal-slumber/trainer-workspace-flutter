import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/app/app.dart';
import 'package:tr_workspace/features/workspace/presentation/month_calendar.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/examples/domain/exercise_deck.dart';
import 'package:tr_workspace/features/examples/presentation/exercise_cards_screen.dart';
import 'package:tr_workspace/features/gestures/domain/gesture_journal.dart';
import 'package:tr_workspace/features/gestures/presentation/gesture_lab_screen.dart';
import 'package:tr_workspace/features/gestures/presentation/horizontal_fling_region.dart';
import 'package:tr_workspace/features/schedule/presentation/new_training_screen.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/calendar_screen.dart';

import '../../support/workspace_navigation.dart';

Map<String, Object> sample(String name, {int time = 1794500000000}) => {
  'name': name,
  'time': time,
  'x': 50.0,
  'y': 60,
  'dx': 100.0,
  'vx': 500.0,
};
Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _DelayedDays extends WorkspaceRepository {
  _DelayedDays(super.auth);
  final pending = <String, Completer<List<Map<String, dynamic>>>>{};
  int writes = 0;
  @override
  Future<List<Map<String, dynamic>>> all(
    String resource, {
    Map<String, String> query = const {},
  }) {
    if (DateTime.parse(query['to']!)
            .difference(DateTime.parse(query['from']!))
            .inDays >
        1) {
      return Future.value([]);
    }
    return (pending[query['from']!] = Completer<List<Map<String, dynamic>>>())
        .future;
  }

  @override
  Future<Map<String, dynamic>> save(
    String resource,
    Map<String, dynamic> body, {
    int? id,
  }) {
    writes++;
    return super.save(resource, body, id: id);
  }
}

void main() {
  testWidgets(
    'mode and clear keep one native view and discard callbacks from old generations',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.reset);
      final modes = <MethodCall>[];
      int? viewId;
      var creations = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          viewId = (call.arguments as Map)['id'] as int;
          creations++;
          messenger.setMockMethodCallHandler(
            MethodChannel('trainer_workspace/gestures/$viewId'),
            (call) async {
              modes.add(call);
              return null;
            },
          );
          return 1;
        }
        if (call.method == 'resize') {
          return {
            'width': (call.arguments as Map)['width'],
            'height': (call.arguments as Map)['height'],
          };
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        if (viewId != null) {
          messenger.setMockMethodCallHandler(
            MethodChannel('trainer_workspace/gestures/$viewId'),
            null,
          );
        }
      });
      Future<void> emit(String name, int generation) async {
        final completed = Completer<void>();
        tester.binding.channelBuffers.push(
          'trainer_workspace/gestures/$viewId',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('event', {...sample(name), 'generation': generation}),
          ),
          (_) => completed.complete(),
        );
        await completed.future;
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(const MaterialApp(home: GestureLabScreen()));
      await tester.pumpAndSettle();
      expect(creations, 1);
      expect(modes.last.arguments, {'mode': 'all', 'generation': 0});
      await emit('onDown', 0);
      expect(find.text('Журнал: 1 / 30'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<bool>));
      await tester.pumpAndSettle();
      await tapText(tester, 'Только fling');
      expect(creations, 1);
      expect(modes.last.arguments, {'mode': 'fling', 'generation': 1});
      await emit('onFling', 0);
      await emit('onDown', 1);
      expect(find.text('Журнал: 0 / 30'), findsOneWidget);
      await emit('onFling', 1);
      expect(find.text('Журнал: 1 / 30'), findsOneWidget);
      await tapText(tester, 'Очистить журнал');
      expect(creations, 1);
      expect(modes.last.arguments, {'mode': 'fling', 'generation': 2});
      await emit('onFling', 1);
      expect(find.text('Журнал: 0 / 30'), findsOneWidget);
      await emit('onFling', 2);
      expect(find.text('Журнал: 1 / 30'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  test('fling needs horizontal distance, speed and consistent direction', () {
    const limits = FlingThresholds(distance: 48, velocity: 100);
    expect(
      limits.direction(const Offset(-48, 10), const Offset(-100, 20)),
      FlingDirection.next,
    );
    expect(
      limits.direction(const Offset(100, -10), const Offset(500, 0)),
      FlingDirection.previous,
    );
    for (final (distance, speed) in [
      (const Offset(47, 0), const Offset(500, 0)),
      (const Offset(100, 0), const Offset(99, 0)),
      (const Offset(100, 100), const Offset(500, 500)),
      (const Offset(10, 200), const Offset(500, 1000)),
      (const Offset(-100, 0), const Offset(500, 0)),
      (Offset.zero, Offset.zero),
      (const Offset(double.nan, 0), const Offset(500, 0)),
      (const Offset(100, 0), const Offset(double.infinity, 0)),
    ]) {
      expect(limits.direction(distance, speed), isNull);
    }
  });
  test('journal caps at 30, snapshots scalars, filters selective mode and rejects invalid events', () {
    final journal = GestureJournal();
    for (var i = 0; i < 40; i++) {
      expect(
        journal.add(
          sample('onScroll', time: 1794500000000 + i),
          flingOnly: false,
        ),
        isTrue,
      );
    }
    expect(journal.events, hasLength(30));
    expect(journal.events.first.time.millisecondsSinceEpoch, 1794500000039);
    expect(journal.events.last.time.millisecondsSinceEpoch, 1794500000010);
    expect(() => journal.events.clear(), throwsUnsupportedError);
    journal.clear();
    for (final name in gestureCallbacks.where((n) => n != 'onFling')) {
      expect(journal.add(sample(name), flingOnly: true), isFalse);
    }
    final raw = sample('onFling');
    journal.add(raw, flingOnly: true);
    raw['x'] = 999;
    expect(journal.events.single.values['x'], 50);
    expect(journal.events.single.description, contains('vx=500.0'));
    for (final invalid in [
      null,
      [],
      {},
      {...raw, 'name': 'unknown'},
      {...raw, 'x': double.nan},
      {...raw, 'time': 'bad'},
      {...raw, 'time': 999999999999999999},
    ]) {
      expect(journal.add(invalid, flingOnly: false), isFalse);
    }
    expect(journal.events, hasLength(1));
  });
  test('card navigation stays inside bounds and does not submit ratings', () {
    final deck = ExerciseDeck();
    deck.previousCard();
    expect(deck.index, 0);
    for (var i = 0; i < 10; i++) {
      deck.nextCard();
    }
    expect(deck.index, 3);
    expect(deck.ratings, isEmpty);
    for (var i = 0; i < 10; i++) {
      deck.previousCard();
    }
    expect(deck.index, 0);
    deck.search('не существует');
    deck.nextCard();
    deck.previousCard();
    expect(deck.current, isNull);
    expect(deck.index, 0);
  });
  testWidgets(
    'fling fires once, slow or vertical drag does nothing, cancel resets sequence',
    (tester) async {
      var next = 0, previous = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: HorizontalFlingRegion(
                next: () => next++,
                previous: () => previous++,
                child: const SizedBox(width: 500, height: 250),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final region = find.byType(HorizontalFlingRegion);
      await tester.fling(region, const Offset(-200, 0), 1200);
      await tester.pumpAndSettle();
      expect(next, 1);
      expect(previous, 0);
      await tester.timedDrag(
        region,
        const Offset(150, 0),
        const Duration(seconds: 5),
      );
      await tester.pumpAndSettle();
      expect(previous, 0);
      await tester.fling(region, const Offset(5, -180), 1200);
      await tester.pumpAndSettle();
      expect(next, 1);
      final gesture = await tester.startGesture(tester.getCenter(region));
      await gesture.moveBy(const Offset(-100, 0));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(next, 1);
      await tester.fling(region, const Offset(200, 0), 1200);
      await tester.pumpAndSettle();
      expect(previous, 1);
      expect(next, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'day gesture changes the date independently of section navigation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 600);
      tester.view.gestureSettings = const ui.GestureSettings(
        physicalTouchSlop: 8,
      );
      addTearDown(tester.view.reset);
      final auth = AuthRepository()..openDemo();
      addTearDown(auth.dispose);
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      await openWorkspaceSection(tester, 'Календарь');
      final today = DateUtils.dateOnly(DateTime.now());
      final region = find.byKey(const Key('day_gesture_region'));
      await tester.ensureVisible(region);
      await tester.pumpAndSettle();
      final swipe = await tester.startGesture(tester.getCenter(region));
      for (var step = 1; step <= 22; step++) {
        await swipe.moveBy(
          const Offset(-10, 0),
          timeStamp: Duration(milliseconds: step * 10),
        );
      }
      await swipe.up(timeStamp: const Duration(milliseconds: 230));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        DateTime(today.year, today.month, today.day + 1),
      );
      expect(find.byType(TabBar), findsNothing);
      await tester.fling(region, const Offset(220, 0), 1400);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        today,
      );
      await tester.fling(region, const Offset(0, -160), 1200);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).selectedDate,
        today,
      );
      await openWorkspaceSection(tester, 'Клиенты');
      expect(find.text('Добавить клиента'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('latest selected day wins when older responses finish late', (
    tester,
  ) async {
    final auth = AuthRepository()..openDemo();
    final repository = _DelayedDays(auth);
    addTearDown(() {
      repository.dispose();
      auth.dispose();
    });
    final today = DateUtils.dateOnly(DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CalendarScreen(repository: repository)),
      ),
    );
    await tester.pump();
    final initial = repository.pending[today.toUtc().toIso8601String()]!;
    await tester.tap(find.byTooltip('Следующий день'));
    await tester.pump();
    final tomorrow =
        repository.pending[DateTime(
          today.year,
          today.month,
          today.day + 1,
        ).toUtc().toIso8601String()]!;
    await tester.tap(find.byTooltip('Следующий день'));
    await tester.pump();
    final latest =
        repository.pending[DateTime(
          today.year,
          today.month,
          today.day + 2,
        ).toUtc().toIso8601String()]!;
    latest.complete([
      {
        'id': 30,
        'subject_name': 'Последний день',
        'starts_at': today.toUtc().toIso8601String(),
        'ends_at': today
            .add(const Duration(hours: 1))
            .toUtc()
            .toIso8601String(),
        'status': 'planned',
        'color': 'blue',
        'location': 'Зал',
      },
    ]);
    await tester.pumpAndSettle();
    tomorrow.complete([]);
    initial.complete([]);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Последний день'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Последний день'), findsOneWidget);
    expect(find.text('На этот день занятий нет'), findsNothing);
    expect(repository.writes, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'cards use confirmed tap, zoom only on double tap and bound flings',
    (tester) async {
      final deck = ExerciseDeck();
      await tester.pumpWidget(
        MaterialApp(home: ExerciseCardsScreen(deck: deck)),
      );
      await tester.pumpAndSettle();
      final image = find.byKey(const Key('card_gesture_region'));
      await tester.ensureVisible(image);
      await tester.tap(image);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(image);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('card_caption')), findsNothing);
      expect(find.text('Уменьшить'), findsOneWidget);
      await tester.tap(image);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('card_caption')), findsOneWidget);
      await tester.fling(image, const Offset(200, 0), 1200);
      await tester.pumpAndSettle();
      expect(deck.index, 0);
      expect(find.byKey(const Key('card_caption')), findsOneWidget);
      expect(find.text('Уменьшить'), findsOneWidget);
      await tester.fling(image, const Offset(-200, 0), 1200);
      await tester.pumpAndSettle();
      expect(deck.index, 1);
      expect(find.byKey(const Key('card_caption')), findsNothing);
      expect(find.text('Увеличить'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.fling(image, const Offset(-200, 0), 1200);
        await tester.pumpAndSettle();
      }
      expect(deck.index, 3);
      expect(deck.ratings, isEmpty);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Следующая карточка'),
            )
            .onPressed,
        isNull,
      );
      await tapText(tester, 'Показать подпись');
      expect(find.textContaining('Подпись: Растяжка'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'long press and menu button only open safe actions, edit opens a form',
    (tester) async {
      final auth = AuthRepository()..openDemo();
      final repository = _DelayedDays(auth);
      addTearDown(() {
        repository.dispose();
        auth.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CalendarScreen(repository: repository)),
        ),
      );
      await tester.pump();
      final item = await repository.record('scheduled-trainings', 1);
      repository.pending.values.single.complete([item]);
      await tester.pumpAndSettle();
      final row = find.textContaining('09:00–09:45');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.longPress(row);
      await tester.pumpAndSettle();
      expect(find.text('Открыть'), findsOneWidget);
      expect(find.text('Редактировать'), findsOneWidget);
      expect(repository.writes, 0);
      await tapText(tester, 'Отмена');
      expect(repository.writes, 0);
      await tester.tap(find.byTooltip('Меню занятия: Анна Примерова'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Редактировать');
      expect(find.byType(NewTrainingScreen), findsOneWidget);
      expect(repository.writes, 0);
      expect(find.text('Редактировать занятие'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
