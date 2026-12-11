import 'package:film_catalog/core/api_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PostgREST 422 preserves field messages from JSON details', () {
    final error =
        mapHttpError(422, {
              'message': 'Проверьте связи фильма.',
              'details': '{"directors":"Выберите режиссёра."}',
            })
            as ValidationException;

    expect(error.errors, {'directors': 'Выберите режиссёра.'});
  });

  test('Postgres exclusion constraint maps to a screening conflict', () {
    final error = mapHttpError(400, {'code': '23P01'});
    expect(error, isA<ConflictException>());
    expect(error.message, contains('сеанс'));
  });

  test('plain validation details do not break error parsing', () {
    final error = mapHttpError(422, {'details': 'Invalid input'});
    expect(error, isA<ValidationException>());
    expect((error as ValidationException).errors, isEmpty);
  });
  test('a database range constraint identifies the invalid form field', () {
    final error =
        mapHttpError(400, {
              'code': '23514',
              'message':
                  'violates check constraint "directors_birth_year_check"',
            })
            as ValidationException;

    expect(error.errors.keys, ['birth_year']);
  });
}
