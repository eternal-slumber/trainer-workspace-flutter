import 'package:flutter/material.dart';

import '../../../app/auth_scope.dart';
import '../../local/presentation/local_tool_button.dart';

import '../domain/exercise_deck.dart';
import '../../gestures/presentation/gesture_lab_screen.dart';
import 'exercise_cards_screen.dart';
import 'guess_screen.dart';

class ExamplesScreen extends StatelessWidget {
  const ExamplesScreen({super.key, required this.deck});
  final ExerciseDeck deck;

  void _open(BuildContext context, Widget screen) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Лабораторные примеры')),
    body: SafeArea(
      child: ListView(
        children: [
          ListTile(
            title: const Text('Круговая диаграмма'),
            onTap: () => openLocalTool(context, AuthScope.of(context), 'pie', {
              'title': 'Bananas, Kiwi, Oranges, Cream',
              'categories': [
                {'label': 'Bananas', 'value': 25, 'color': 0xffffd54f},
                {'label': 'Kiwi', 'value': 25, 'color': 0xff70a94c},
                {'label': 'Oranges', 'value': 25, 'color': 0xffff8b35},
                {'label': 'Cream', 'value': 25, 'color': 0xffffffff},
              ],
            }),
          ),
          ListTile(
            title: const Text('SQLite'),
            onTap: () =>
                openLocalTool(context, AuthScope.of(context), 'sqlite'),
          ),
          ListTile(
            title: const Text('HTML и ориентация'),
            onTap: () => openLocalTool(context, AuthScope.of(context), 'html'),
          ),
          ListTile(
            title: const Text('Стандартные жесты'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, const GestureLabScreen()),
          ),
          ListTile(
            title: const Text('Угадай число'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, const GuessScreen()),
          ),
          ListTile(
            title: const Text('Учебные карточки'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, ExerciseCardsScreen(deck: deck)),
          ),
        ],
      ),
    ),
  );
}
