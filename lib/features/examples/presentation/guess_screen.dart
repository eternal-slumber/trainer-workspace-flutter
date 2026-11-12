import 'package:flutter/material.dart';

import '../domain/guess_game.dart';

class GuessScreen extends StatefulWidget {
  const GuessScreen({super.key});

  @override
  State<GuessScreen> createState() => _GuessScreenState();
}

class _GuessScreenState extends State<GuessScreen> {
  final _input = TextEditingController();
  var _game = GuessGame();

  void _check() => setState(() {
    if (_game.won) {
      _game = GuessGame();
      _input.clear();
    } else {
      _game.guess(_input.text);
    }
  });

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Угадай число')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Игра работает на устройстве. Новая игра начинается после завершения процесса.',
                ),
                const SizedBox(height: 24),
                Semantics(liveRegion: true, child: Text(_game.message)),
                const SizedBox(height: 16),
                Text('Попыток: ${_game.attempts}'),
                const SizedBox(height: 16),
                TextField(
                  controller: _input,
                  enabled: !_game.won,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Ваше число (0–100)',
                  ),
                  onSubmitted: (_) => _check(),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _check,
                  child: Text(_game.won ? 'Играть ещё' : 'Проверить'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
