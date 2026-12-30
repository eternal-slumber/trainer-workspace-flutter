import 'package:flutter/material.dart';

import '../../examples/domain/exercise_deck.dart';
import '../../examples/presentation/exercise_cards_screen.dart';
import '../data/exercise_repository.dart';
import 'exercise_detail_screen.dart';
import 'exercise_editor_screen.dart';
import '../../workspace/presentation/workspace_widgets.dart';
import 'exercise_search_controller.dart';

class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({
    super.key,
    required this.repository,
    required this.deck,
    this.select = false,
  });
  final ExerciseRepository repository;
  final ExerciseDeck deck;
  final bool select;
  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _form = GlobalKey<FormState>();
  late final _search = ExerciseSearchController(widget.repository);

  @override
  void initState() {
    super.initState();
    _search.search('');
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _search.search(_query.text);
  }

  void _open(Widget screen) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.select ? 'Выбрать упражнение' : 'Библиотека упражнений',
      ),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _search,
        builder: (context, _) {
          final items = [..._search.items]
            ..sort((a, b) {
              if (a.isSystem != b.isSystem) return a.isSystem ? 1 : -1;
              return a.name.compareTo(b.name);
            });
          return ListView.builder(
            key: const PageStorageKey('exercise_list'),
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            itemCount: items.length + 3,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!widget.select) ...[
                      const SectionHeading(
                        description: 'Личная библиотека и системные упражнения',
                      ),
                      if (widget.repository.auth.isDemo) ...[
                        FilledButton.icon(
                          onPressed: () => _open(
                            ExerciseEditorScreen(repository: widget.repository),
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Добавить упражнение'),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ],
                    Form(
                      key: _form,
                      child: TextFormField(
                        key: const Key('search_query'),
                        controller: _query,
                        textInputAction: TextInputAction.search,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Поиск по имени',
                        ),
                        validator: (value) => (value?.trim().length ?? 0) > 100
                            ? 'Не более 100 символов.'
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('search_button'),
                      onPressed: _submit,
                      child: const Text('Найти'),
                    ),
                    const SizedBox(height: 12),
                    if (!widget.select)
                      OutlinedButton(
                        onPressed: () =>
                            _open(ExerciseCardsScreen(deck: widget.deck)),
                        child: const Text('Учебные карточки'),
                      ),
                    const SizedBox(height: 24),
                  ],
                );
              }
              if (index == 1) {
                if (_search.loading) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Загружаем упражнения',
                    ),
                  );
                }
                if (_search.items.isEmpty && _search.error == null) {
                  return Semantics(
                    liveRegion: true,
                    child: Text(
                      _search.query.isEmpty
                          ? 'Библиотека пуста.'
                          : 'По вашему запросу ничего не найдено.',
                    ),
                  );
                }
                return const SizedBox.shrink();
              }
              if (index == items.length + 2) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_search.error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(_search.error!.message),
                        ),
                      ),
                    if (_search.loadingMore)
                      const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Загружаем следующую страницу',
                        ),
                      ),
                    if (!_search.loading &&
                        !_search.loadingMore &&
                        (_search.hasMore || _search.error != null))
                      OutlinedButton(
                        onPressed: _search.items.isEmpty
                            ? () => _search.search(_search.query)
                            : _search.nextPage,
                        child: Text(
                          _search.error != null ? 'Повторить' : 'Ещё',
                        ),
                      ),
                  ],
                );
              }
              final exercise = items[index - 2];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (index == 2 ||
                      items[index - 3].isSystem != exercise.isSystem)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: Text(
                        exercise.isSystem
                            ? 'Системные упражнения'
                            : 'Мои упражнения',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  Card(
                    key: ValueKey(exercise.id),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      title: Text(exercise.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                exercise.isSystem ? 'Системное' : 'Моё',
                              ),
                              StatusBadge(exercise.difficulty),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(exercise.goal),
                          Text(
                            exercise.equipment?.isNotEmpty == true
                                ? exercise.equipment!
                                : 'Инвентарь не требуется',
                          ),
                          if (exercise.durationMinutes != null)
                            Text('${exercise.durationMinutes} мин'),
                          if (exercise.tags.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final tag in exercise.tags)
                                  StatusBadge(tag),
                              ],
                            ),
                          ],
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        if (widget.select) {
                          if (ModalRoute.of(context)?.isCurrent == true) {
                            Navigator.pop(context, exercise);
                          }
                          return;
                        }
                        _open(
                          ExerciseDetailScreen(
                            repository: widget.repository,
                            id: exercise.id,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    ),
  );
}
