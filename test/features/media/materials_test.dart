import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/app/app.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/exercises/data/exercise_repository.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_detail_screen.dart';
import 'package:tr_workspace/features/media/presentation/materials_button.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/workspace/presentation/training_screens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AuthRepository auth;
  late List<MethodCall> calls;
  setUp(() {
    auth = AuthRepository()..openDemo();
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mediaChannel, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(() {
    auth.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mediaChannel, null);
  });

  test('session separates users, servers and demo without credentials', () {
    final demo = mediaSession(auth);
    auth.isDemo = false;
    auth.baseUrl = 'https://one.example/api/mobile/v1/';
    final one = mediaSession(auth);
    expect(one, isNot(demo));
    auth.baseUrl = 'https://two.example/api/mobile/v1/';
    expect(mediaSession(auth), isNot(one));
    auth.baseUrl = 'https://one.example/api/mobile/v1/';
    auth.user = const UserDto(
      id: 2,
      name: 'Другой тренер',
      email: 'other@example.test',
      workingDayStartsAt: '09:00:00',
      workingDayEndsAt: '18:00:00',
      timezone: 'UTC',
    );
    expect(mediaSession(auth), isNot(one));
    expect(mediaSession(auth), isNot(contains('email')));
    auth.signingOut = true;
    expect(mediaSession(auth), isNull);
  });

  testWidgets(
    'both detail screens pass exact owner context without API writes',
    (tester) async {
      final workspace = WorkspaceRepository(auth);
      addTearDown(workspace.dispose);
      final training = (await workspace.page('scheduled-trainings'))
          .items
          .first;
      for (final (screen, type, id) in [
        (
          ExerciseDetailScreen(repository: ExerciseRepository(auth), id: 1),
          'exercise',
          1,
        ),
        (
          TrainingDetailScreen(
            repository: workspace,
            id: training['id'] as int,
          ),
          'scheduled_training',
          training['id'] as int,
        ),
      ]) {
        await tester.pumpWidget(MaterialApp(home: screen));
        await tester.pumpAndSettle();
        final button = find.text('Материалы');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(calls.last.method, 'open');
        expect(calls.last.arguments, {
          'session': mediaSession(auth),
          'server_origin': 'demo://trainer_workspace',
          'user_id': 1,
          'owner_type': type,
          'owner_id': id,
        });
      }
    },
  );

  testWidgets(
    'logout invalidates native session and reopening uses a new one',
    (tester) async {
      await tester.pumpWidget(TrainerWorkspaceApp(authRepository: auth));
      await tester.pumpAndSettle();
      final previous = mediaSession(auth);
      expect(calls.last.arguments, previous);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(calls.last.method, 'session');
      expect(calls.last.arguments, isNull);
      auth.openDemo();
      await tester.pumpAndSettle();
      expect(calls.last.arguments, isNot(previous));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
