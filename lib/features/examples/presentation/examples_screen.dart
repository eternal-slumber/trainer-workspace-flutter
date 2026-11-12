import 'package:flutter/material.dart';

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
