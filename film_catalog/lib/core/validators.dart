typedef Validator = String? Function(String? value);

class V {
  static Validator required([String message = 'Поле обязательно']) =>
      (value) => value == null || value.trim().isEmpty ? message : null;

  static Validator length({int min = 0, int max = 255}) => (value) {
    final text = value?.trim() ?? '';
    if (text.length < min) return 'Не короче $min символов';
    if (text.length > max) return 'Не длиннее $max символов';
    return null;
  };

  static Validator integer({int? min, int? max}) => (value) {
    final number = int.tryParse(value?.trim() ?? '');
    if (number == null) return 'Введите целое число';
    if (min != null && number < min) return 'Значение не меньше $min';
    if (max != null && number > max) return 'Значение не больше $max';
    return null;
  };

  static Validator positiveInteger() => integer(min: 1);

  static Validator decimal({double? min, double? max}) => (value) {
    final number = double.tryParse((value ?? '').replaceAll(',', '.'));
    if (number == null) return 'Введите число';
    if (min != null && number < min) return 'Значение не меньше $min';
    if (max != null && number > max) return 'Значение не больше $max';
    return null;
  };

  static Validator email() {
    final expression = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');
    return (value) =>
        expression.hasMatch(value?.trim() ?? '') ? null : 'Некорректный email';
  }

  static Validator combine(List<Validator> validators) => (value) {
    for (final validator in validators) {
      final error = validator(value);
      if (error != null) return error;
    }
    return null;
  };
}
