import 'dart:math';

import '../../../core/validation/number_input.dart';

class GuessGame {
  GuessGame({int? secret}) : _secret = secret ?? Random().nextInt(101) {
    if (_secret < 0 || _secret > 100) throw RangeError.range(_secret, 0, 100);
  }

  final int _secret;
  int attempts = 0;
  bool won = false;
  String message = 'Введите целое число от 0 до 100 включительно.';

  static String? validateInput(String input) =>
      numberError(input, 0, 100, required: true, maxDigits: 3) == null
      ? null
      : 'Нужно целое число от 0 до 100.';

  void guess(String input) {
    if (won) return;
    final error = validateInput(input);
    if (error != null) {
      message = error;
      return;
    }
    final number = int.parse(input.trim());
    attempts++;
    won = number == _secret;
    message = won
        ? 'Вы угадали!'
        : number < _secret
        ? 'Загаданное число больше.'
        : 'Загаданное число меньше.';
  }
}
