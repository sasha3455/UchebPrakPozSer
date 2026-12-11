import 'dart:convert';

import 'package:dio/dio.dart';

sealed class ApiException implements Exception {
  const ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class NetworkException extends ApiException {
  const NetworkException([
    super.message = 'Сервер недоступен. Проверьте соединение и CORS.',
  ]);
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([super.message = 'Требуется вход в систему.']);
}

class ForbiddenException extends ApiException {
  const ForbiddenException([super.message = 'Недостаточно прав для действия.']);
}

class NotFoundException extends ApiException {
  const NotFoundException([super.message = 'Запись не найдена.']);
}

class ConflictException extends ApiException {
  const ConflictException(super.message);
}

class ValidationException extends ApiException {
  const ValidationException(super.message, this.errors);
  final Map<String, String> errors;
}

class ServerException extends ApiException {
  const ServerException([super.message = 'Ошибка сервера. Попробуйте позже.']);
}

Map<String, String> _fieldErrors(dynamic body) {
  if (body is! Map) return const {};
  Object? errors = body['errors'];
  if (errors == null && body['details'] is String) {
    try {
      errors = jsonDecode(body['details'] as String);
    } on FormatException {
      return const {};
    }
  }
  return errors is Map
      ? errors.map((key, value) => MapEntry('$key', '$value'))
      : const {};
}

ApiException mapHttpError(int status, dynamic body) {
  if (body is Map && body['code'] == '23P01') {
    return const ConflictException(
      'В этом зале уже запланирован сеанс на указанное время.',
    );
  }

  if (body is Map && body['code'] == '23514') {
    final message = body['message'] as String? ?? '';
    const fields = {
      'title': 'Название не соответствует ограничениям.',
      'description': 'Проверьте длину описания.',
      'birth_year': 'Укажите допустимый год рождения.',
      'year': 'Укажите допустимый год.',
      'duration_minutes': 'Укажите допустимую длительность.',
      'rating': 'Рейтинг должен быть от 0 до 10.',
      'capacity': 'Укажите допустимую вместимость.',
      'country': 'Проверьте длину названия страны.',
      'biography': 'Сократите текст профиля.',
      'note': 'Сократите заметку.',
      'name': 'Проверьте длину имени или названия.',
    };
    for (final entry in fields.entries) {
      if (message.contains('_${entry.key}_check')) {
        return ValidationException('Проверьте поле формы.', {
          entry.key: entry.value,
        });
      }
    }
  }
  if (body is Map && body['error_code'] is String) {
    final authError = switch (body['error_code']) {
      'email_address_invalid' => const ValidationException(
        'Проверьте адрес электронной почты.',
        {'email': 'Укажите действительный адрес электронной почты.'},
      ),
      'email_exists' || 'user_already_exists' => const ValidationException(
        'Такой аккаунт уже зарегистрирован.',
        {'email': 'Этот адрес уже используется.'},
      ),
      'weak_password' => const ValidationException(
        'Пароль не соответствует требованиям.',
        {'password': 'Выберите более надёжный пароль.'},
      ),
      'email_address_not_authorized' => const ServerException(
        'Supabase не разрешает отправить письмо на этот адрес. Проверьте настройки SMTP проекта.',
      ),
      'over_email_send_rate_limit' => const ServerException(
        'Лимит отправки писем исчерпан. Попробуйте позже.',
      ),
      'signup_disabled' => const ForbiddenException('Регистрация отключена.'),
      'email_not_confirmed' => const UnauthorizedException(
        'Подтвердите адрес электронной почты и попробуйте войти снова.',
      ),
      'invalid_credentials' => const UnauthorizedException(
        'Неверный адрес электронной почты или пароль.',
      ),
      _ => null,
    };
    if (authError != null) return authError;
  }
  final rawMessage = body is Map ? body['message'] ?? body['msg'] : null;
  final message = rawMessage is String ? rawMessage : null;
  return switch (status) {
    401 => UnauthorizedException(message ?? 'Требуется вход в систему.'),
    403 => ForbiddenException(message ?? 'Недостаточно прав для действия.'),
    404 => NotFoundException(message ?? 'Запись не найдена.'),
    409 => ConflictException(
      message ?? 'Операция нарушает целостность данных.',
    ),
    422 => ValidationException(
      message ?? 'Ошибка валидации',
      _fieldErrors(body),
    ),
    _ => ServerException(message ?? 'Неизвестная ошибка (код $status).'),
  };
}

ApiException mapDioError(DioException error) {
  if (error.error is ApiException) return error.error as ApiException;
  if (error.response != null) {
    return mapHttpError(
      error.response!.statusCode ?? 500,
      error.response!.data,
    );
  }
  return switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => const NetworkException(
      'Сервер не ответил вовремя.',
    ),
    DioExceptionType.connectionError => const NetworkException(),
    DioExceptionType.cancel => const NetworkException('Запрос отменён.'),
    _ => const ServerException(),
  };
}

Future<T> guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on DioException catch (error) {
    throw mapDioError(error);
  }
}

Future<T> guardRead<T>(Future<T> Function() action) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      return await guard(action);
    } on NetworkException {
      if (attempt == 2) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
    }
  }
  throw const NetworkException();
}
