import 'dart:math';

class GuessGame {
  GuessGame({int? secret}) : _secret = secret ?? Random().nextInt(101) {
    if (_secret < 0 || _secret > 100) throw RangeError.range(_secret, 0, 100);
  }

  final int _secret;
  int attempts = 0;
  bool won = false;
  String message = 'Введите целое число от 0 до 100 включительно.';

  void guess(String input) {
    if (won) return;
    final text = input.trim();
    final number = text.length <= 3 && RegExp(r'^\d+$').hasMatch(text)
        ? int.tryParse(text)
        : null;
    if (number == null || number < 0 || number > 100) {
      message = 'Нужно целое число от 0 до 100.';
      return;
    }
    attempts++;
    won = number == _secret;
    message = won
        ? 'Вы угадали!'
        : number < _secret
        ? 'Загаданное число больше.'
        : 'Загаданное число меньше.';
  }
}
