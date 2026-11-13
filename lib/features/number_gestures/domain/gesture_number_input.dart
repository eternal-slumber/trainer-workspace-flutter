const numberGestureMinimumScore = 4.0;

class GestureNumberInput {
  GestureNumberInput({
    required this.maxDigits,
    required this.validator,
    String initialValue = '',
  }) {
    if (maxDigits < 1 || maxDigits > 4) throw RangeError.range(maxDigits, 1, 4);
    final text = initialValue.trim();
    if (text.isNotEmpty) {
      if (text.length <= maxDigits && RegExp(r'^\d+$').hasMatch(text)) {
        _buffer = text;
        message = 'Загружено текущее значение этого поля.';
      } else {
        message = 'Текущее значение не помещается в панель. Нарисуйте новое или вернитесь к клавиатуре.';
      }
    }
  }
  final int maxDigits;
  final String? Function(String) validator;
  String _buffer = '';
  int _lastGestureId = -1;
  bool _submitted = false;
  String get buffer => _buffer;
  String message = 'Рисуйте по одному символу. S — принять число.';
  String? symbol;
  double? score;

  bool recognize(Object? payload) {
    if (payload is! Map ||
        payload['id'] is! int ||
        (payload['id'] as int) <= 0) {
      return false;
    }
    final id = payload['id'] as int;
    if (id <= _lastGestureId || _submitted) return false;
    _lastGestureId = id;
    final name = payload['name'], rawScore = payload['score'];
    score = rawScore is num && rawScore.isFinite ? rawScore.toDouble() : null;
    symbol = null;
    if (name is! String ||
        score == null ||
        score! <= numberGestureMinimumScore ||
        !(RegExp(r'^digit_[0-9]$').hasMatch(name) || name == 'submit')) {
      message = 'Жест не распознан уверенно. Повторите рисунок или используйте клавиатуру.';
      return false;
    }
    symbol = name == 'submit' ? 'S' : name.substring(6);
    if (name == 'submit') return true;
    if (_buffer.length >= maxDigits) {
      message = 'Не более $maxDigits цифр. Сотрите цифру или очистите число.';
      return false;
    }
    _buffer += symbol!;
    message = 'Добавлена цифра $symbol. Проверьте число перед принятием.';
    return false;
  }

  int? accept() {
    if (_submitted) return null;
    if (_buffer.isEmpty) {
      message = 'Сначала нарисуйте число.';
      return null;
    }
    final error = validator(_buffer);
    if (error != null) {
      message = error;
      return null;
    }
    final value = _buffer.length <= maxDigits ? int.tryParse(_buffer) : null;
    if (value == null) {
      message = 'Число слишком большое.';
      return null;
    }
    _submitted = true;
    return value;
  }

  void backspace() {
    _submitted = false;
    if (_buffer.isNotEmpty) _buffer = _buffer.substring(0, _buffer.length - 1);
    message = 'Последняя цифра стёрта.';
  }

  void clear() {
    _buffer = '';
    _submitted = false;
    symbol = null;
    score = null;
    message = 'Число очищено.';
  }
}
