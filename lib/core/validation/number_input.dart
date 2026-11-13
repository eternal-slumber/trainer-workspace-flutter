String? numberError(
  String? value,
  int min,
  int max, {
  bool required = false,
  int maxDigits = 10,
}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty && !required) return null;
  final number = text.length <= maxDigits && RegExp(r'^\d+$').hasMatch(text)
      ? int.tryParse(text)
      : null;
  return number == null || number < min || number > max
      ? 'Целое число от $min до $max.'
      : null;
}
