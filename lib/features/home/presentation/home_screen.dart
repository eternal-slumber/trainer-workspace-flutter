import 'package:flutter/material.dart';

import '../../../app/auth_navigation.dart';
import '../../../app/auth_scope.dart';
import '../../../app/workspace_section.dart';
import '../../examples/domain/exercise_deck.dart';
import '../../examples/presentation/examples_screen.dart';
import '../../exercises/presentation/exercise_library_screen.dart';
import '../../workspace/data/workspace_repository.dart';
import '../../drafts/presentation/note_drafts_screen.dart';
import '../../statistics/presentation/statistics_screen.dart';
import '../../workspace/presentation/appearance_screen.dart';
import '../../workspace/presentation/calendar_screen.dart';
import '../../workspace/presentation/overview_screen.dart';
import '../../workspace/presentation/subject_list_screen.dart';
import '../../workspace/presentation/plan_list_screen.dart';
import '../../workspace/presentation/workspace_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  WorkspaceRepository? _workspace;
  final _deck = ExerciseDeck();
  final _storage = PageStorageBucket();
  WorkspaceSection _section = WorkspaceSection.overview;

  void _select(WorkspaceSection section) {
    FocusScope.of(context).unfocus();
    setState(() => _section = section);
  }

  void _open(String value) {
    final repository = _workspace!;
    final auth = repository.auth;
    switch (value) {
      case 'groups':
        openWorkspace(
          context,
          PageStorage(
            bucket: _storage,
            child: Scaffold(
              appBar: AppBar(title: const Text('Группы')),
              body: SafeArea(
                child: SubjectListScreen(
                  repository: repository,
                  resource: 'training-groups',
                ),
              ),
            ),
          ),
          routeName: '/training-groups',
        );
      case 'plans':
        openWorkspace(
          context,
          PageStorage(
            bucket: _storage,
            child: Scaffold(
              appBar: AppBar(title: const Text('Планы тренировок')),
              body: SafeArea(child: PlanListScreen(repository: repository)),
            ),
          ),
          routeName: '/training-plans',
        );
      case 'library':
        openWorkspace(
          context,
          ExerciseLibraryScreen(repository: repository.exercises, deck: _deck),
          routeName: '/exercises',
        );
      case 'statistics':
        openWorkspace(context, StatisticsScreen(repository: repository));
      case 'drafts':
        openWorkspace(context, NoteDraftsScreen(workspace: repository));
      case 'examples':
        openWorkspace(context, ExamplesScreen(deck: _deck));
      case 'background':
        openWorkspace(context, const AppearanceScreen());
      case 'connection':
        AuthNavigation.openConnection(context);
      case 'about':
        AuthNavigation.openAbout(context);
      case 'logout':
        auth.signOut();
    }
  }

  static const _destinations = [
    ('groups', 'Группы', Icons.groups_outlined),
    ('library', 'Упражнения', Icons.fitness_center),
    ('plans', 'Планы тренировок', Icons.assignment_outlined),
    ('statistics', 'Статистика', Icons.bar_chart),
    ('drafts', 'Черновики', Icons.edit_note),
    ('connection', 'Подключение', Icons.settings_outlined),
    ('about', 'О приложении', Icons.info_outline),
    ('logout', 'Выйти', Icons.logout),
    ('examples', 'Лабораторные примеры', Icons.science_outlined),
    ('background', 'Оформление', Icons.palette_outlined),
  ];

  @override
  void dispose() {
    _workspace?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final workspace = _workspace ??= WorkspaceRepository(auth);
    return PopScope(
      canPop: _section == WorkspaceSection.overview,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(WorkspaceSection.overview);
      },
      child: Scaffold(
        appBar: _section == WorkspaceSection.overview
            ? null
            : AppBar(
                title: Text(_section.title),
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(
                    height: 1,
                    color: Theme.of(context).dividerColor,
                  ),
                ),
              ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: NavigationBar(
              height: MediaQuery.textScalerOf(context).scale(12) > 14.5
                  ? 88
                  : null,
              selectedIndex: _section.index,
              onDestinationSelected: (index) =>
                  _select(WorkspaceSection.values[index]),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final section in WorkspaceSection.values)
                  NavigationDestination(
                    icon: Icon(section.icon),
                    label: section.title,
                  ),
              ],
            ),
          ),
        ),
        body: PageStorage(
          bucket: _storage,
          child: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: _section.index,
              children: [
                OverviewScreen(repository: workspace),
                CalendarScreen(repository: workspace),
                SubjectListScreen(repository: workspace, resource: 'trainees'),
                ListView(
                  key: const PageStorageKey('more'),
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final (value, title, icon) in _destinations) ...[
                      if (const [
                        'groups',
                        'statistics',
                        'connection',
                        'examples',
                      ].contains(value))
                        Padding(
                          padding: EdgeInsets.only(
                            top: value == 'groups' ? 0 : 24,
                            bottom: 4,
                          ),
                          child: Text(
                            value == 'groups'
                                ? 'Разделы'
                                : value == 'statistics'
                                ? 'Инструменты'
                                : value == 'examples'
                                ? 'Для разработки'
                                : 'Настройки',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      if (value == 'connection' && auth.isDemo)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Демонстрационный режим',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Данные хранятся локально в текущем сеансе.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ListTile(
                        enabled: !auth.signingOut,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        minTileHeight: 56,
                        leading: Icon(icon),
                        title: Text(title),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(value),
                      ),
                      const Divider(height: 1),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
