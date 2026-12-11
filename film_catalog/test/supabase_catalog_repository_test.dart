import 'package:dio/dio.dart';
import 'package:film_catalog/core/api_exceptions.dart';
import 'package:film_catalog/repositories/supabase_catalog_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_movie_repository_test.dart' show FakeAdapter, jsonReply;

void main() {
  late Dio dio;
  late SupabaseCatalogRepository repository;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    repository = SupabaseCatalogRepository(dio);
  });

  test(
    'the screening RPC returns a conflict without retrying the write',
    () async {
      final adapter = FakeAdapter(
        (_) async => jsonReply(409, {'code': 'PT409', 'message': 'Зал занят.'}),
      );
      dio.httpClientAdapter = adapter;

      await expectLater(
        repository.saveScreening(null, {'hall_id': 1}),
        throwsA(
          isA<ConflictException>().having(
            (e) => e.message,
            'message',
            'Зал занят.',
          ),
        ),
      );
      expect(
        adapter.requests.single.path,
        '/rest/v1/rpc/save_catalog_screening',
      );
    },
  );

  test(
    'a missing screening migration falls back to one table update',
    () async {
      final adapter = FakeAdapter(
        (request) async => request.path.startsWith('/rest/v1/rpc/')
            ? jsonReply(404, {'code': 'PGRST202'})
            : jsonReply(200, [
                {'id': 42},
              ]),
      );
      dio.httpClientAdapter = adapter;

      await repository.saveScreening(42, {'hall_id': 3});

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.method, 'PATCH');
      expect(adapter.requests.last.uri.queryParameters['id'], 'eq.42');
    },
  );

  test('a server failure is not retried as a second write', () async {
    final adapter = FakeAdapter(
      (_) async => jsonReply(500, {'message': 'Ошибка сервера'}),
    );
    dio.httpClientAdapter = adapter;

    await expectLater(
      repository.saveScreening(null, {}),
      throwsA(isA<ServerException>()),
    );
    expect(adapter.requests, hasLength(1));
  });
}
