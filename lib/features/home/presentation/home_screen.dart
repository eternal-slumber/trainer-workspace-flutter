import 'package:flutter/material.dart';

import '../../../app/auth_navigation.dart';
import '../../../app/auth_scope.dart';
import '../../schedule/data/training_repository.dart';
import '../../schedule/presentation/new_training_screen.dart';
import '../../examples/domain/exercise_deck.dart';
import '../../examples/presentation/examples_screen.dart';
import '../../exercises/data/exercise_repository.dart';
import '../../exercises/presentation/exercise_library_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  TrainingRepository? _trainings;
  ExerciseRepository? _exercises;
  final _deck = ExerciseDeck();

  void _open(Widget screen) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    _trainings ??= TrainingRepository(auth);
    _exercises ??= ExerciseRepository(auth);
    return Scaffold(
      appBar: AppBar(title: const Text('TrainerWorkspace')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Здравствуйте, ${auth.user!.name}!',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 16),
                  Text('Режим: ${auth.isDemo ? 'Демо' : 'Сервер'}'),
                  const SizedBox(height: 32),
                  OutlinedButton(
                    onPressed: auth.signingOut
                        ? null
                        : () =>
                              _open(NewTrainingScreen(repository: _trainings!)),
                    child: const Text('Новое занятие'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: auth.signingOut
                        ? null
                        : () => _open(
                            ExerciseLibraryScreen(
                              repository: _exercises!,
                              deck: _deck,
                            ),
                          ),
                    child: const Text('Библиотека упражнений'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: auth.signingOut
                        ? null
                        : () => _open(ExamplesScreen(deck: _deck)),
                    child: const Text('Лабораторные примеры'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: auth.signingOut
                        ? null
                        : () => AuthNavigation.openConnection(context),
                    child: const Text('Подключение'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: auth.signingOut
                        ? null
                        : () => AuthNavigation.openAbout(context),
                    child: const Text('О приложении'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: auth.signingOut ? null : auth.signOut,
                    child: Text(auth.signingOut ? 'Выходим…' : 'Выйти'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
