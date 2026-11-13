import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/validation/number_input.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/examples/domain/guess_game.dart';
import 'package:tr_workspace/features/examples/presentation/guess_screen.dart';
import 'package:tr_workspace/features/number_gestures/domain/gesture_number_input.dart';
import 'package:tr_workspace/features/number_gestures/presentation/gesture_number_screen.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/plan_editor_screen.dart';
import 'package:tr_workspace/features/workspace/presentation/workspace_widgets.dart';

Map<String, Object?> prediction(int id, String? name, [double score = 10]) => {
  'id': id,
  'name': name,
  'score': score,
};
GestureNumberInput numeric(
  int min,
  int max, {
  bool required = true,
  String initial = '',
}) => GestureNumberInput(
  maxDigits: 4,
  validator: (value) => numberError(value, min, max, required: required),
  initialValue: initial,
);
void digits(GestureNumberInput input, String text) {
  for (var i = 0; i < text.length; i++) {
    input.recognize(prediction(i + 1, 'digit_${text[i]}'));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  if (text == 'Образцы 0–9 и S') {
    await tester.runAsync(() async {
      await tester.tap(target);
      await tester.pump();
      await rootBundle.loadString('assets/gestures/numbers.json');
    });
  } else {
    await tester.tap(target);
  }
  await tester.pumpAndSettle();
}

Future<void> tapTip(WidgetTester tester, String text) async {
  final target = find.byTooltip(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

String textValue(WidgetTester tester, String field) =>
    tester.widget<TextFormField>(find.byKey(ValueKey(field))).controller!.text;

class _NativeNumbers {
  _NativeNumbers(this.tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async {
        if (call.method == 'create') {
          final data = call.arguments as Map;
          view = data['id'] as int;
          final createdView = view;
          revisions[view] = 0;
          final channel = MethodChannel(
            'trainer_workspace/number_gestures/$view',
          );
          channels.add(channel);
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            (call) async {
              if (call.method == 'info') {
                return {
                  'ready': ready,
                  'samples': {
                    for (var i = 0; i < 10; i++) 'digit_$i': 3,
                    'submit': 3,
                  },
                };
              }
              if (call.method == 'clear') {
                revisions[createdView] = call.arguments as int;
              }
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
      },
    );
  }
  final WidgetTester tester;
  final channels = <MethodChannel>[];
  final revisions = <int, int>{};
  int view = -1, event = 0;
  bool ready = true;
  void dispose() {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      null,
    );
    for (final channel in channels) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    }
  }

  Future<void> emit(
    String? name, {
    double score = 10,
    int? id,
    int? revision,
  }) async {
    final done = Completer<void>();
    tester.binding.channelBuffers.push(
      'trainer_workspace/number_gestures/$view',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('prediction', {
          ...prediction(id ?? ++event, name, score),
          'revision': revision ?? revisions[view],
        }),
      ),
      (_) => done.complete(),
    );
    await done.future;
    await tester.pumpAndSettle();
  }
}

class _CountingRepository extends WorkspaceRepository {
  _CountingRepository(super.auth);
  int writes = 0;
  Map<String, dynamic>? body;
  @override
  Future<Map<String, dynamic>> save(
    String resource,
    Map<String, dynamic> body, {
    int? id,
  }) {
    writes++;
    this.body = body;
    return super.save(resource, body, id: id);
  }
}

void main() {
  test(
    'resource is a complete GestureStore v1 with three real strokes per name',
    () {
      final bytes = File('android/app/src/main/res/raw/gestures')
          .readAsBytesSync();
      final data = ByteData.sublistView(bytes);
      var offset = 0;
      int short() {
        final value = data.getUint16(offset);
        offset += 2;
        return value;
      }

      int integer() {
        final value = data.getInt32(offset);
        offset += 4;
        return value;
      }

      int long() {
        final value = data.getInt64(offset);
        offset += 8;
        return value;
      }

      expect(short(), 1);
      expect(integer(), 11);
      final names = <String>{}, ids = <int>{};
      for (var n = 0; n < 11; n++) {
        final length = short();
        names.add(String.fromCharCodes(bytes.sublist(offset, offset + length)));
        offset += length;
        final count = integer();
        expect(count, greaterThanOrEqualTo(3));
        for (var sample = 0; sample < count; sample++) {
          expect(ids.add(long()), isTrue);
          expect(integer(), 1);
          final points = integer();
          expect(points, greaterThan(10));
          for (var point = 0; point < points; point++) {
            expect(data.getFloat32(offset).isFinite, isTrue);
            expect(data.getFloat32(offset + 4).isFinite, isTrue);
            offset += 8;
            expect(long(), point * 16);
          }
        }
      }
      expect(names, {for (var i = 0; i < 10; i++) 'digit_$i', 'submit'});
      expect(ids, hasLength(33));
      expect(offset, bytes.length);
    },
  );
  test(
    'prediction score, name, duplicate and no prediction leave buffer safe',
    () {
      final input = numeric(1, 1440);
      input.recognize(prediction(1, 'digit_4'));
      for (final raw in [
        prediction(1, 'digit_9'),
        prediction(2, 'digit_2', numberGestureMinimumScore),
        prediction(3, 'digit_2', double.nan),
        prediction(4, 'digit_2', double.infinity),
        prediction(5, 'other'),
        prediction(6, null, 0),
        null,
        {'name': 'digit_2'},
      ]) {
        expect(input.recognize(raw), isFalse);
        expect(input.buffer, '4');
      }
      expect(input.recognize(prediction(7, 'digit_2')), isFalse);
      expect(input.buffer, '42');
      expect(input.recognize(prediction(8, 'submit')), isTrue);
      expect(input.accept(), 42);
      expect(input.accept(), isNull);
    },
  );
  test('zeros, limits, overflow and edits use one numeric validation', () {
    final input = numeric(1, 1440);
    digits(input, '005');
    expect(input.accept(), 5);
    input.clear();
    expect(input.accept(), isNull);
    expect(input.buffer, isEmpty);
    final full = numeric(0, 3600);
    digits(full, '3600');
    full.recognize(prediction(5, 'digit_9'));
    expect(full.buffer, '3600');
    expect(full.message, contains('4 цифр'));
    expect(full.accept(), 3600);
    full.backspace();
    expect(full.buffer, '360');
    full.clear();
    expect(full.buffer, isEmpty);
    final overflow = numeric(1, 1440, initial: '9' * 100);
    expect(overflow.buffer, isEmpty);
    expect(overflow.accept(), isNull);
    expect(numberError('9' * 100, 0, 3600), isNotNull);
    for (final (min, max, accepted, rejected) in [
      (0, 100, '100', '101'),
      (1, 1440, '1440', '1441'),
      (1, 100, '100', '0'),
      (0, 3600, '0', '3601'),
    ]) {
      expect(
        numeric(min, max, initial: accepted).accept(),
        int.parse(accepted),
      );
      expect(numeric(min, max, initial: rejected).accept(), isNull);
    }
    final optional = numeric(1, 1440, required: false);
    expect(optional.accept(), isNull);
    expect(numeric(0, 3600, required: false, initial: '0000').accept(), 0);
  });
  test(
    '4,2,S is one shared game attempt and a won game never restarts from input',
    () {
      final game = GuessGame(secret: 42),
          input = GestureNumberInput(
            maxDigits: 3,
            validator: GuessGame.validateInput,
          );
      digits(input, '42');
      if (input.recognize(prediction(3, 'submit'))) {
        game.guess('${input.accept()}');
      }
      expect(game.attempts, 1);
      expect(game.won, isTrue);
      expect(input.recognize(prediction(3, 'submit')), isFalse);
      game.guess('0');
      expect(game.attempts, 1);
      expect(game.won, isTrue);
      final empty = GestureNumberInput(
        maxDigits: 3,
        validator: GuessGame.validateInput,
      );
      expect(empty.recognize(prediction(4, 'submit')), isTrue);
      expect(empty.accept(), isNull);
    },
  );

  group('panel and integration', () {
    late _NativeNumbers native;
    void setup(WidgetTester tester) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.reset);
      native = _NativeNumbers(tester);
      addTearDown(native.dispose);
    }

    testWidgets(
      'panel keeps buffer on rotation, rejects stale results, normalizes and submits once',
      (tester) async {
        setup(tester);
        GestureNumberResult? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: FilledButton(
                  onPressed: () async {
                    result = await Navigator.push<GestureNumberResult>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GestureNumberScreen(
                          label: 'Минуты',
                          validator: (value) =>
                              numberError(value, 1, 1440, required: true),
                        ),
                      ),
                    );
                  },
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        );
        await tapText(tester, 'Открыть');
        expect(find.textContaining('11 символов'), findsOneWidget);
        await native.emit('digit_0');
        await native.emit('digit_0');
        await native.emit('digit_5');
        expect(find.text('Число: 005'), findsOneWidget);
        await tapText(tester, 'Образцы 0–9 и S');
        await native.emit('digit_9');
        await native.emit('submit');
        await tapText(tester, 'Закрыть');
        expect(result, isNull);
        expect(find.text('Число: 005'), findsOneWidget);
        tester.view.physicalSize = const Size(1200, 800);
        await tester.pumpAndSettle();
        expect(find.text('Число: 005'), findsOneWidget);
        await tapText(tester, 'Очистить');
        await native.emit('digit_9', revision: 0);
        expect(find.text('Число: пусто'), findsOneWidget);
        await native.emit('digit_0');
        await native.emit('digit_0');
        await native.emit('digit_5');
        await native.emit('submit');
        expect(result?.value, 5);
        expect(find.byType(GestureNumberScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'missing library leaves keyboard available and guide fits a small large-text screen',
      (tester) async {
        setup(tester);
        native.ready = false;
        await tester.pumpWidget(
          MaterialApp(
            home: GestureNumberScreen(
              label: 'Минуты',
              validator: (value) => numberError(value, 1, 1440, required: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Не удалось загрузить библиотеку'),
          findsOneWidget,
        );
        expect(find.text('Клавиатура'), findsOneWidget);
        tester.view.physicalSize = const Size(320, 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        for (
          var i = 0;
          i < 12 && find.text('Образцы 0–9 и S').evaluate().isEmpty;
          i++
        ) {
          await tester.dragFrom(const Offset(8, 420), const Offset(0, -300));
          await tester.pumpAndSettle();
        }
        await tapText(tester, 'Образцы 0–9 и S');
        expect(find.text('Один символ — один штрих'), findsOneWidget);
        await tapText(tester, 'Закрыть');
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'gesture acceptance changes only the stable field, optional null differs from rest zero',
      (tester) async {
        setup(tester);
        final auth = AuthRepository()..openDemo();
        final repository = _CountingRepository(auth);
        addTearDown(() {
          repository.dispose();
          auth.dispose();
        });
        final initial = await repository.record('training-plans', 1);
        await tester.pumpWidget(
          MaterialApp(
            home: PlanEditorScreen(repository: repository, initial: initial),
          ),
        );
        await tester.pumpAndSettle();
        await tapTip(tester, 'Ввести жестами: Общая длительность, минут');
        expect(find.text('Число: 45'), findsOneWidget);
        await tapText(tester, 'Очистить');
        await native.emit('digit_1');
        await native.emit('digit_4');
        await native.emit('digit_4');
        await native.emit('digit_0');
        await native.emit('submit');
        expect(textValue(tester, 'total_duration_minutes'), '1440');
        expect(repository.writes, 0);
        await tapText(tester, 'Открыть блок');
        await tapText(tester, 'Редактировать упражнение');
        expect(
          find.byTooltip('Ввести жестами: Повторения, например 8–12'),
          findsNothing,
        );
        await tapTip(tester, 'Ввести жестами: Отдых, секунд (необязательно)');
        expect(find.text('Число: 60'), findsOneWidget);
        await tapText(tester, 'Очистить');
        await native.emit('digit_0');
        await native.emit('submit');
        expect(textValue(tester, 'rest_seconds'), '0');
        await tapTip(
          tester,
          'Ввести жестами: Длительность, минут (необязательно)',
        );
        await tapText(tester, 'Не указано');
        expect(textValue(tester, 'duration_minutes'), '');
        await tester.enterText(
          find.byKey(const ValueKey('repetitions')),
          '8–12',
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(repository.writes, 0);
        await tapText(tester, 'Сохранить план');
        expect(repository.writes, 1);
        final exercise = repository.body!['blocks'][0]['exercises'][0];
        expect(exercise['rest_seconds'], 0);
        expect(exercise['duration_minutes'], isNull);
        expect(exercise['repetitions'], '8–12');
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('reordering keeps field owner and deletion closes its panel', (
      tester,
    ) async {
      setup(tester);
      final first = {'minutes': '10'}, second = {'minutes': '20'};
      var fields = [first, second];
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setter) {
              update = setter;
              return Scaffold(
                body: Column(
                  children: [
                    for (final values in fields)
                      DraftInput(
                        key: ObjectKey(values),
                        field: 'minutes',
                        label: identical(values, first)
                            ? 'Первое поле'
                            : 'Второе поле',
                        values: values,
                        limit: 4,
                        min: 1,
                        max: 1440,
                        required: true,
                        gestureInput: true,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tapTip(tester, 'Ввести жестами: Первое поле');
      update(() => fields = [second, first]);
      await tester.pumpAndSettle();
      await tapText(tester, 'Очистить');
      await native.emit('digit_5');
      await native.emit('submit');
      expect(first['minutes'], '5');
      expect(second['minutes'], '20');
      await tapTip(tester, 'Ввести жестами: Первое поле');
      update(() => fields = [second]);
      await tester.pumpAndSettle();
      expect(find.byType(GestureNumberScreen), findsNothing);
      expect(second['minutes'], '20');
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'game gesture S counts once, rotation keeps victory and keyboard remains available',
      (tester) async {
        setup(tester);
        final game = GuessGame(secret: 42);
        await tester.pumpWidget(MaterialApp(home: GuessScreen(game: game)));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButtonFormField<bool>));
        await tester.pumpAndSettle();
        await tapText(tester, 'Жесты');
        await native.emit('submit');
        expect(game.attempts, 0);
        expect(find.text('Сначала нарисуйте число.'), findsOneWidget);
        await native.emit('other');
        expect(game.attempts, 0);
        await native.emit('digit_4');
        await native.emit('digit_2');
        await native.emit('submit');
        expect(game.attempts, 1);
        expect(game.won, isTrue);
        tester.view.physicalSize = const Size(1200, 800);
        await tester.pumpAndSettle();
        expect(find.text('Вы угадали!'), findsOneWidget);
        expect(find.text('Попыток: 1'), findsOneWidget);
        await tapText(tester, 'Играть ещё');
        await tapText(tester, 'Нарисовать число');
        await tapText(tester, 'Клавиатура');
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester
              .state<FormFieldState<bool>>(
                find.byType(DropdownButtonFormField<bool>),
              )
              .value,
          isFalse,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
