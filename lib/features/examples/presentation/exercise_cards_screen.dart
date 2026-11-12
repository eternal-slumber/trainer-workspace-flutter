import 'package:flutter/material.dart';

import '../../exercises/presentation/exercise_illustration.dart';
import '../../gestures/presentation/horizontal_fling_region.dart';
import '../domain/exercise_deck.dart';

class ExerciseCardsScreen extends StatefulWidget {
  const ExerciseCardsScreen({super.key, required this.deck});
  final ExerciseDeck deck;
  @override
  State<ExerciseCardsScreen> createState() => _ExerciseCardsScreenState();
}

class _ExerciseCardsScreenState extends State<ExerciseCardsScreen> {
  final _form = GlobalKey<FormState>();
  late final _query = TextEditingController(text: widget.deck.query);
  bool _zoomed = false, _caption = false;

  void _change(VoidCallback action) => setState(() {
    action();
    _zoomed = false;
    _caption = false;
  });
  void _nextCard() {
    if (widget.deck.index < widget.deck.cards.length - 1) {
      _change(widget.deck.nextCard);
    }
  }

  void _previousCard() {
    if (widget.deck.index > 0) _change(widget.deck.previousCard);
  }

  void _showCaption() => setState(() => _caption = true);
  void _toggleZoom() => setState(() => _zoomed = !_zoomed);

  void _search() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    _change(() => widget.deck.search(_query.text));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    final card = deck.current;
    return Scaffold(
      appBar: AppBar(title: const Text('Учебные карточки')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Оценки сохраняются на этом устройстве'),
                  const Text(
                    'В памяти текущего сеанса, без отправки на сервер.',
                  ),
                  const SizedBox(height: 16),
                  Form(
                    key: _form,
                    child: TextFormField(
                      key: const Key('card_search_query'),
                      controller: _query,
                      decoration: const InputDecoration(
                        labelText: 'Поиск учебных карточек',
                      ),
                      textInputAction: TextInputAction.search,
                      onFieldSubmitted: (_) => _search(),
                      validator: (value) => (value?.trim().length ?? 0) > 100
                          ? 'Не более 100 символов.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _search, child: const Text('Найти')),
                  const SizedBox(height: 24),
                  if (card != null) ...[
                    Text('Карточка ${deck.index + 1} из ${deck.cards.length}'),
                    const SizedBox(height: 12),
                    HorizontalFlingRegion(
                      key: const Key('card_gesture_region'),
                      next: _nextCard,
                      previous: _previousCard,
                      child: GestureDetector(
                        onTap: _showCaption,
                        onDoubleTap: _toggleZoom,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Transform.scale(
                            key: const Key('card_image_scale'),
                            scale: _zoomed ? 2 : 1,
                            child: ExerciseIllustration(
                              loadType: card.loadType,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Быстрый жест по изображению — другая карточка. Двойное касание — увеличение, одиночное — подпись.',
                    ),
                    if (_caption)
                      Text(
                        'Подпись: ${card.title} — ${card.query}',
                        key: const Key('card_caption'),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: deck.index == 0 ? null : _previousCard,
                          child: const Text('Предыдущая карточка'),
                        ),
                        TextButton(
                          onPressed: deck.index >= deck.cards.length - 1
                              ? null
                              : _nextCard,
                          child: const Text('Следующая карточка'),
                        ),
                        TextButton(
                          onPressed: _showCaption,
                          child: const Text('Показать подпись'),
                        ),
                        TextButton(
                          onPressed: _toggleZoom,
                          child: Text(_zoomed ? 'Уменьшить' : 'Увеличить'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('Учебная иллюстрация'),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        card.title,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    Text('Ключевые слова: ${card.query}'),
                    if (deck.ratings[card.id] != null)
                      Text(
                        deck.ratings[card.id]!
                            ? 'Оценка: понравилось'
                            : 'Оценка: не понравилось',
                      ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('like_button'),
                      onPressed: () => _change(() => deck.rate(card.id, true)),
                      icon: const Icon(Icons.thumb_up_outlined),
                      label: const Text('Нравится'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('dislike_button'),
                      onPressed: () => _change(() => deck.rate(card.id, false)),
                      icon: const Icon(Icons.thumb_down_outlined),
                      label: const Text('Не нравится'),
                    ),
                  ] else ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        deck.cards.isEmpty
                            ? 'Карточки не найдены'
                            : 'Карточки закончились',
                      ),
                    ),
                    Text('Оценено карточек: ${deck.ratings.length}'),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () {
                        _query.clear();
                        _change(deck.restart);
                      },
                      child: const Text('Начать заново'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
