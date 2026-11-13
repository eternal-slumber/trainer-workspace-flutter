import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/statistics/domain/training_statistics.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';

import '../../support/mobile_api_server.dart';

void main() {
  test('empty, single and unknown statuses preserve the total', () {
    expect(countTrainingStatuses([]).values.reduce((a, b) => a + b), 0);
    expect(
      countTrainingStatuses([
        {'status': 'completed'},
      ])['completed'],
      1,
    );
    final counts = countTrainingStatuses([
      {'status': 'planned'},
      {'status': 'completed'},
      {'status': 'cancelled'},
      {'status': 'new_server_status'},
      {'status': null},
    ]);
    expect(counts, {'planned': 1, 'completed': 1, 'cancelled': 1, 'other': 2});
  });

  test('period includes both local dates and uses exclusive UTC end', () {
    final range = statisticsRange(
      DateTime(2026, 11, 1, 17),
      DateTime(2026, 11, 30, 2),
    );
    expect(DateTime.parse(range['from']!), DateTime(2026, 11, 1).toUtc());
    expect(DateTime.parse(range['to']!), DateTime(2026, 12, 1).toUtc());
    expect(
      () => statisticsRange(DateTime(2026, 11, 2), DateTime(2026, 11, 1)),
      throwsA(isA<ApiError>()),
    );
  });

  test(
    'statistics fetch all 25 rows and reject failure on a later page',
    () async {
      final server = MobileApiServer();
      await server.start();
      addTearDown(server.close);
      final auth = AuthRepository(isDemo: false, baseUrl: server.baseUrl);
      addTearDown(auth.dispose);
      await auth.signIn(
        email: 'trainer@example.test',
        password: 'test-password',
      );
      final demoAuth = AuthRepository()..openDemo();
      addTearDown(demoAuth.dispose);
      final demo = WorkspaceRepository(demoAuth);
      addTearDown(demo.dispose);
      final training = await demo.record('scheduled-trainings', 1);
      final repository = WorkspaceRepository(auth);
      addTearDown(repository.dispose);
      var fail = false;
      final pages = <String>[];
      server.handle = (request) async {
        final page = int.parse(request.uri.queryParameters['page']!);
        pages.add('$page');
        expect(
          request.uri.queryParameters['from'],
          DateTime(2026, 11, 1).toUtc().toIso8601String(),
        );
        expect(
          request.uri.queryParameters['to'],
          DateTime(2026, 12, 1).toUtc().toIso8601String(),
        );
        if (page == 2 && fail) {
          await sendJson(request, {'message': 'Unavailable'}, status: 503);
          return;
        }
        await sendJson(request, {
          'data': [
            for (var i = page == 1 ? 1 : 21; i <= (page == 1 ? 20 : 25); i++)
              {
                ...jsonDecode(jsonEncode(training)) as Map<String, dynamic>,
                'id': i,
                'status': i == 25
                    ? 'unknown'
                    : i.isEven
                    ? 'completed'
                    : 'planned',
              },
          ],
          'meta': {'current_page': page, 'last_page': 2},
        });
      };
      final counts = await loadTrainingStatistics(
        repository,
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 30),
      );
      expect(pages, ['1', '2']);
      expect(counts, {
        'planned': 12,
        'completed': 12,
        'cancelled': 0,
        'other': 1,
      });
      fail = true;
      await expectLater(
        loadTrainingStatistics(
          repository,
          DateTime(2026, 11, 1),
          DateTime(2026, 11, 30),
        ),
        throwsA(isA<ApiError>()),
      );
    },
  );
}
