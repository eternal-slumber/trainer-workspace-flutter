import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/core/network/api_client.dart';
import 'package:tr_workspace/features/auth/data/auth_repository.dart';
import 'package:tr_workspace/features/workspace/data/workspace_repository.dart';
import 'package:tr_workspace/features/exercises/presentation/exercise_search_controller.dart';
import 'package:tr_workspace/features/workspace/data/plan_draft.dart';

const values = {
  'name': 'Новое упражнение',
  'description': 'Полное описание',
  'goal': 'Подготовка',
  'difficulty': 'Лёгкая',
  'tags': 'Кор, Кор, Сила',
};

void main() {
  test(
    'shared exercise writes refresh search and can be selected into a plan',
    () async {
      final auth = AuthRepository()..openDemo();
      final workspace = WorkspaceRepository(auth);
      final search = ExerciseSearchController(workspace.exercises);
      addTearDown(auth.dispose);
      addTearDown(workspace.dispose);
      addTearDown(search.dispose);
      await search.search('Новое');
      final saved = await workspace.exercises.saveDemo(values);
      await Future<void>.delayed(Duration.zero);
      expect(search.items.single.id, saved.id);
      expect((await workspace.exercises.find(saved.id)).tags, ['Кор', 'Сила']);
      final selected = PlanExerciseDraft.fromExercise(
        await workspace.exercises.find(saved.id),
      );
      expect(selected.exerciseId, saved.id);
      final draft = PlanDraft();
      draft.values.addAll({
        'title': 'План из библиотеки',
        'goal': 'Подготовка',
      });
      draft.blocks.first.values['name'] = 'Основная часть';
      draft.blocks.first.exercises.add(selected);
      final plan = await workspace.save(
        'training-plans',
        draft.toJson(scheduledTrainingId: 2),
      );
      expect(plan['blocks'][0]['exercises'][0]['exercise_id'], saved.id);
      final edited = await workspace.exercises.saveDemo({
        ...values,
        'name': 'Обновлённое',
      }, id: saved.id);
      expect(edited.name, 'Обновлённое');
      final storedPlan = await workspace.record(
        'training-plans',
        plan['id'] as int,
      );
      expect(
        storedPlan['blocks'][0]['exercises'][0]['name'],
        'Новое упражнение',
      );
      await Future<void>.delayed(Duration.zero);
      expect(search.items, isEmpty);
      expect(
        (await workspace.exercises.search(query: 'Обновлённое'))
            .items
            .single
            .id,
        saved.id,
      );
      await auth.signOut();
      auth.openDemo();
      await expectLater(
        workspace.exercises.find(saved.id),
        throwsA(isA<ApiError>()),
      );
      final next = WorkspaceRepository(auth);
      addTearDown(next.dispose);
      expect(
        (await next.exercises.search(query: 'Обновлённое')).items,
        isEmpty,
      );
    },
  );

  test(
    'mock editing validates bounds and cannot change system or server data',
    () async {
      final auth = AuthRepository()..openDemo();
      final workspace = WorkspaceRepository(auth);
      addTearDown(auth.dispose);
      addTearDown(workspace.dispose);
      for (final invalid in [
        {...values, 'name': ''},
        {...values, 'age_min': '50', 'age_max': '20'},
        {...values, 'duration_minutes': '0'},
        {...values, 'difficulty': 'other'},
        {...values, 'tags': List.filled(51, 'я').join()},
      ]) {
        await expectLater(
          workspace.exercises.saveDemo(invalid),
          throwsA(
            isA<ApiError>().having((e) => e.statusCode, 'validation', 422),
          ),
        );
      }
      await expectLater(
        workspace.exercises.saveDemo(values, id: 1),
        throwsA(isA<ApiError>().having((e) => e.statusCode, 'read only', 403)),
      );
      expect((await workspace.exercises.find(1)).name, 'Приседания');
      auth.configure(demo: false, url: 'https://example.test/api/mobile/v1/');
      await expectLater(
        workspace.exercises.saveDemo(values),
        throwsA(isA<ApiError>()),
      );
    },
  );
}
