import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/features/examples/domain/guess_game.dart';

void main() {
  for (final secret in [0, 50, 100]) {
    test('secret $secret: hints, victory and no further comparisons', () {
      final game = GuessGame(secret: secret);
      if (secret > 0) {
        game.guess('${secret - 1}');
        expect(game.message, 'Загаданное число больше.');
      }
      if (secret < 100) {
        game.guess('${secret + 1}');
        expect(game.message, 'Загаданное число меньше.');
      }
      final before = game.attempts;
      game.guess('$secret');
      expect(game.won, isTrue);
      expect(game.attempts, before + 1);
      game.guess('42');
      expect(game.attempts, before + 1);
      expect(game.message, 'Вы угадали!');
    });
  }
  test('invalid input does not count; whitespace and leading zeros work', () {
    final game = GuessGame(secret: 5);
    for (final input in [
      '',
      ' ',
      '-1',
      '+',
      '+5',
      '1.5',
      '101',
      '999999999999999999999999',
      'abc',
    ]) {
      game.guess(input);
      expect(game.attempts, 0);
      expect(game.won, isFalse);
    }
    game.guess(' 005 ');
    expect(game.won, isTrue);
    expect(() => GuessGame(secret: 101), throwsRangeError);
  });
}
