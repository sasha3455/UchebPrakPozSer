import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:film_catalog/core/api_client.dart';
import 'package:film_catalog/core/api_exceptions.dart';
import 'package:film_catalog/models/reference_entities.dart';
import 'package:film_catalog/repositories/reference_repository.dart';

class ReferenceAdapter implements HttpClientAdapter {
  ReferenceAdapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add('${options.method} ${options.path}');
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody reply(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    'content-type': ['application/json'],
  },
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('loads reference entities from API instead of browser seed', () async {
    final dio = buildDio();
    final adapter = ReferenceAdapter((options) {
      if (options.path == '/genres') {
        return reply(200, [
          {'id': 42, 'name': 'Новый жанр', 'description': 'Тест'},
        ]);
      }
      return reply(200, []);
    });
    dio.httpClientAdapter = adapter;
    final repository = ReferenceRepository(
      await SharedPreferences.getInstance(),
      dio: dio,
    );
    expect(repository.genres, isEmpty);
    await repository.load();
    expect(repository.genres.single.id, 42);
    expect(repository.studios, isEmpty);
    expect(
      adapter.paths,
      containsAll(['GET /genres', 'GET /studios', 'GET /viewers']),
    );
  });

  test('creates a genre through POST and reads server assigned id', () async {
    final dio = buildDio();
    final adapter = ReferenceAdapter(
      (options) => reply(201, {
        'id': 51,
        'name': 'Неонуар',
        'description': 'Тест',
        'deletedAt': null,
      }),
    );
    dio.httpClientAdapter = adapter;
    final repository = ReferenceRepository(
      await SharedPreferences.getInstance(),
      dio: dio,
    );
    final saved = await repository.saveEntity(
      'genres',
      const Genre(id: 0, name: 'Неонуар', description: 'Тест'),
      0,
      (Genre value) => value.toJson(),
      Genre.fromJson,
    );
    expect(saved.id, 51);
    expect(adapter.paths.single, 'POST /genres');
  });

  test('surfaces a linked studio conflict as 409', () async {
    final dio = buildDio();
    dio.httpClientAdapter = ReferenceAdapter(
      (_) => reply(409, {'message': 'Со студией связаны фильмы.'}),
    );
    final repository = ReferenceRepository(
      await SharedPreferences.getInstance(),
      dio: dio,
    );
    await expectLater(
      repository.deleteEntity('studios', 1),
      throwsA(isA<ConflictException>()),
    );
  });
}
