import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:film_catalog/core/api_client.dart';
import 'package:film_catalog/core/api_exceptions.dart';
import 'package:film_catalog/models/movie_query.dart';
import 'package:film_catalog/repositories/api_movie_repository.dart';
import 'package:film_catalog/repositories/in_memory_movie_repository.dart';

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.reply);
  final Future<ResponseBody> Function(RequestOptions) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonReply(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    'content-type': ['application/json'],
  },
);

void main() {
  late Dio dio;
  late ApiMovieRepository repository;

  setUp(() {
    dio = buildDio();
    repository = ApiMovieRepository(dio);
  });

  test(
    'sends filters, sorting and page to server; reads only returned page',
    () async {
      final adapter = FakeAdapter(
        (_) async => jsonReply(200, {
          'items': [seedMovies.first.toJson()],
          'page': 2,
          'size': 10,
          'total': 30,
        }),
      );
      dio.httpClientAdapter = adapter;
      final result = await repository.find(
        const MovieQuery(
          search: 'Fight',
          genre: 'Драма',
          page: 2,
          sortField: 'year',
          sortAscending: false,
        ),
      );
      expect(result.items.single.title, 'Fight Club');
      expect(result.total, 30);
      expect(adapter.requests.single.uri.queryParameters['page'], '2');
      expect(adapter.requests.single.uri.queryParameters['sort'], 'year,desc');
      expect(adapter.requests.single.uri.queryParameters['genre'], 'Драма');
    },
  );

  test('maps 422 response to field validation errors', () async {
    dio.httpClientAdapter = FakeAdapter(
      (_) async => jsonReply(422, {
        'message': 'Ошибка валидации',
        'errors': {'title': 'Название уже существует.'},
      }),
    );
    await expectLater(
      repository.create(seedMovies.first),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.errors['title'],
          'title',
          'Название уже существует.',
        ),
      ),
    );
  });

  test('maps 409 response to conflict exception', () async {
    dio.httpClientAdapter = FakeAdapter(
      (_) async => jsonReply(409, {'message': 'Конфликт данных.'}),
    );
    await expectLater(
      repository.hardDelete(1),
      throwsA(isA<ConflictException>()),
    );
  });

  test('retries a failed read at most three times', () async {
    var count = 0;
    final adapter = FakeAdapter((options) async {
      count++;
      if (count < 3) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      return jsonReply(200, {'items': [], 'page': 1, 'size': 10, 'total': 0});
    });
    dio.httpClientAdapter = adapter;
    expect((await repository.find(const MovieQuery())).total, 0);
    expect(count, 3);
  });

  test(
    'unavailable server becomes NetworkException after three read attempts',
    () async {
      final adapter = FakeAdapter(
        (options) async => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
      dio.httpClientAdapter = adapter;
      await expectLater(
        repository.find(const MovieQuery()),
        throwsA(isA<NetworkException>()),
      );
      expect(adapter.requests.length, 3);
    },
  );

  test('does not retry a create request', () async {
    final adapter = FakeAdapter(
      (options) async => throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      ),
    );
    dio.httpClientAdapter = adapter;
    await expectLater(
      repository.create(seedMovies.first),
      throwsA(isA<NetworkException>()),
    );
    expect(adapter.requests.length, 1);
  });

  test('sends delayed error query to server', () async {
    final adapter = FakeAdapter(
      (_) async => jsonReply(500, {'message': 'Ошибка'}),
    );
    dio.httpClientAdapter = adapter;
    await expectLater(
      repository.find(const MovieQuery(forceError: true, delay: 1500)),
      throwsA(isA<ServerException>()),
    );
    expect(adapter.requests.single.uri.queryParameters['__fail'], '500');
    expect(adapter.requests.single.uri.queryParameters['__delay'], '1500');
  });
}
