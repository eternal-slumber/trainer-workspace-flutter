import 'package:flutter/material.dart';

import '../../../app/auth_navigation.dart';
import '../../../app/auth_scope.dart';
import '../../examples/domain/exercise_deck.dart';
import '../../examples/presentation/examples_screen.dart';
import '../../exercises/data/exercise_repository.dart';
import '../../exercises/presentation/exercise_library_screen.dart';
import '../../workspace/data/workspace_repository.dart';
import '../../drafts/presentation/note_drafts_screen.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../../workspace/presentation/appearance_screen.dart';
import '../../workspace/presentation/workspace_tabs.dart';
import '../../workspace/presentation/workspace_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  WorkspaceRepository? _workspace;
  final _deck = ExerciseDeck();
  @override
  void dispose() {
    _workspace?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final workspace = _workspace ??= WorkspaceRepository(auth);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('TrainerWorkspace'),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Меню',
              enabled: !auth.signingOut,
              onSelected: (value) {
                switch (value) {
                  case 'statistics':
                    openWorkspace(
                      context,
                      StatisticsScreen(repository: workspace),
                    );
                  case 'drafts':
                    openWorkspace(
                      context,
                      NoteDraftsScreen(workspace: workspace),
                    );
                  case 'library':
                    openWorkspace(
                      context,
                      ExerciseLibraryScreen(
                        repository: ExerciseRepository(auth),
                        deck: _deck,
                      ),
                    );
                  case 'examples':
                    openWorkspace(context, ExamplesScreen(deck: _deck));
                  case 'appearance':
                    openWorkspace(context, const AppearanceScreen());
                  case 'connection':
                    AuthNavigation.openConnection(context);
                  case 'about':
                    AuthNavigation.openAbout(context);
                  case 'logout':
                    auth.signOut();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'statistics', child: Text('Статистика')),
                PopupMenuItem(value: 'drafts', child: Text('Черновики')),
                PopupMenuItem(
                  value: 'library',
                  child: Text('Библиотека упражнений'),
                ),
                PopupMenuItem(
                  value: 'examples',
                  child: Text('Лабораторные примеры'),
                ),
                PopupMenuItem(value: 'appearance', child: Text('Оформление')),
                PopupMenuItem(value: 'connection', child: Text('Подключение')),
                PopupMenuItem(value: 'about', child: Text('О приложении')),
                PopupMenuItem(value: 'logout', child: Text('Выйти')),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text('Здравствуйте, ${auth.user!.name}!'),
              ),
              Text('Режим: ${auth.isDemo ? 'Демо' : 'Сервер'}'),
              const TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: 'Расписание'),
                  Tab(text: 'Клиенты'),
                  Tab(text: 'Планы'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _KeepTab(child: ScheduleTab(repository: workspace)),
                    _KeepTab(child: SubjectsTab(repository: workspace)),
                    _KeepTab(child: PlansTab(repository: workspace)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeepTab extends StatefulWidget {
  const _KeepTab({required this.child});
  final Widget child;
  @override
  State<_KeepTab> createState() => _KeepTabState();
}

class _KeepTabState extends State<_KeepTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
