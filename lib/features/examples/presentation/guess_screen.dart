import 'package:flutter/material.dart';

import '../domain/guess_game.dart';
import '../../number_gestures/presentation/gesture_number_screen.dart';

class GuessScreen extends StatefulWidget {
  const GuessScreen({super.key, this.game});
  final GuessGame? game;

  @override
  State<GuessScreen> createState() => _GuessScreenState();
}

class _GuessScreenState extends State<GuessScreen> {
  final _input = TextEditingController();
  late var _game = widget.game ?? GuessGame();
  final _focus = FocusNode();
  bool _gestureMode = false, _drawing = false;

  void _guess() {
    if (!_game.won) setState(() => _game.guess(_input.text));
  }

  Future<void> _drawNumber() async {
    if (_drawing || _game.won || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _drawing = true;
    FocusScope.of(context).unfocus();
    try {
      final result = await Navigator.of(context).push<GestureNumberResult>(
        MaterialPageRoute(
          builder: (_) => GestureNumberScreen(
            label: 'Ваше число (0–100)',
            maxDigits: 3,
            validator: GuessGame.validateInput,
            initialValue: _input.text,
          ),
        ),
      );
      if (!mounted || result == null || _game.won) return;
      if (result.keyboard) {
        setState(() => _gestureMode = false);
        _focus.requestFocus();
      } else if (result.value != null) {
        _input.text = '${result.value}';
        _guess();
      }
    } finally {
      if (mounted) setState(() => _drawing = false);
    }
  }

  void _check() => setState(() {
    if (_game.won) {
      _game = GuessGame();
      _input.clear();
    } else {
      if (_gestureMode) {
        _drawNumber();
      } else {
        _game.guess(_input.text);
      }
    }
  });

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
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
                DropdownButtonFormField<bool>(
                  key: ValueKey(_gestureMode),
                  initialValue: _gestureMode,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Способ ввода'),
                  items: const [
                    DropdownMenuItem(value: false, child: Text('Клавиатура')),
                    DropdownMenuItem(value: true, child: Text('Жесты')),
                  ],
                  onChanged: _game.won || _drawing
                      ? null
                      : (value) {
                          setState(() => _gestureMode = value!);
                          if (_gestureMode) _drawNumber();
                        },
                ),
                const SizedBox(height: 16),
                if (!_gestureMode)
                  TextField(
                    controller: _input,
                    focusNode: _focus,
                    enabled: !_game.won,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Ваше число (0–100)',
                    ),
                    onSubmitted: (_) => _guess(),
                  )
                else ...[
                  Text(
                    'Последний ввод: ${_input.text.isEmpty ? 'не указан' : _input.text}',
                  ),
                  OutlinedButton(
                    onPressed: _game.won || _drawing ? null : _drawNumber,
                    child: const Text('Нарисовать число'),
                  ),
                ],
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
