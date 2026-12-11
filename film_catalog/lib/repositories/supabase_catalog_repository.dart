import 'package:dio/dio.dart';

import '../core/api_exceptions.dart';
import '../models/page_result.dart';

typedef CatalogRow = Map<String, dynamic>;

enum CatalogTable {
  movies,
  directors,
  genres,
  studios,
  halls,
  screenings,
  profiles,
  members,
  watchlist,
}

class SupabaseCatalogRepository {
  SupabaseCatalogRepository(this._dio);

  // The client supplies the project's publishable key and the user's JWT.
  final Dio _dio;

  Future<PageResult<CatalogRow>> list(
    CatalogTable table, {
    int page = 1,
    int size = 10,
    Map<String, String> filters = const {},
    String? order,
    String select = '*',
  }) async {
    if (page < 1 || size < 1 || size > 100) {
      throw ArgumentError('Invalid page or page size');
    }
    final response = await guardRead(
      () => _dio.get<List<dynamic>>(
        '/rest/v1/${table.name}',
        queryParameters: {
          ...filters,
          'select': select,
          'limit': size,
          'offset': (page - 1) * size,
          'order': ?order,
        },
        options: Options(headers: {'Prefer': 'count=exact'}),
      ),
    );
    final items = _rows(response.data);
    final range = response.headers.value('content-range');
    final total = int.tryParse(range?.split('/').last ?? '');
    if (total == null) {
      throw const ServerException('Сервер не вернул число записей.');
    }
    return PageResult(items: items, page: page, size: size, total: total);
  }

  Future<void> saveScreening(int? id, CatalogRow fields) async {
    try {
      await _dio.post<dynamic>(
        '/rest/v1/rpc/save_catalog_screening',
        data: {'screening_id': id, 'fields': fields},
      );
    } on DioException catch (error) {
      final body = error.response?.data;
      if (body is! Map || body['code'] != 'PGRST202') {
        throw mapDioError(error);
      }
      if (id == null) {
        await create(CatalogTable.screenings, fields);
      } else {
        await update(CatalogTable.screenings, {'id': id}, fields);
      }
    }
  }

  Future<void> saveMovie({
    required int? id,
    required CatalogRow fields,
    required Set<int> directors,
    required Set<int> genres,
  }) async {
    await guard(
      () => _dio.post<dynamic>(
        '/rest/v1/rpc/save_catalog_movie',
        data: {
          'movie_id': id,
          'fields': fields,
          'directors': directors.toList(),
          'genres': genres.toList(),
        },
      ),
    );
  }

  Future<CatalogRow> create(CatalogTable table, CatalogRow values) async {
    final response = await guard(
      () => _dio.post<List<dynamic>>(
        '/rest/v1/${table.name}',
        data: values,
        options: Options(headers: {'Prefer': 'return=representation'}),
      ),
    );
    return _one(response.data);
  }

  Future<CatalogRow> update(
    CatalogTable table,
    Map<String, Object> key,
    CatalogRow values,
  ) async {
    final response = await guard(
      () => _dio.patch<List<dynamic>>(
        '/rest/v1/${table.name}',
        queryParameters: _keyFilters(table, key),
        data: values,
        options: Options(headers: {'Prefer': 'return=representation'}),
      ),
    );
    return _one(response.data);
  }

  Future<void> archiveMany(CatalogTable table, Set<int> ids) async {
    if (ids.isEmpty) return;
    await guard(
      () => _dio.patch<void>(
        '/rest/v1/${table.name}',
        queryParameters: {
          'id': 'in.(${ids.join(',')})',
          'deleted_at': 'is.null',
        },
        data: {'deleted_at': DateTime.now().toUtc().toIso8601String()},
      ),
    );
  }

  Future<void> delete(CatalogTable table, Map<String, Object> key) async {
    final response = await guard(
      () => _dio.delete<List<dynamic>>(
        '/rest/v1/${table.name}',
        queryParameters: _keyFilters(table, key),
        options: Options(headers: {'Prefer': 'return=representation'}),
      ),
    );
    _one(response.data);
  }

  Map<String, String> _keyFilters(CatalogTable table, Map<String, Object> key) {
    final expected = table == CatalogTable.watchlist
        ? const {'member_id', 'movie_id'}
        : const {'id'};
    if (key.length != expected.length || !expected.every(key.containsKey)) {
      throw ArgumentError('Provide the complete primary key');
    }
    return key.map((column, value) => MapEntry(column, 'eq.$value'));
  }

  List<CatalogRow> _rows(List<dynamic>? raw) => [
    for (final item in raw ?? const []) Map<String, dynamic>.from(item as Map),
  ];

  CatalogRow _one(List<dynamic>? raw) {
    final rows = _rows(raw);
    if (rows.isEmpty) throw const NotFoundException();
    if (rows.length != 1) {
      throw const ServerException('Сервер вернул несколько записей.');
    }
    return rows.single;
  }
}
