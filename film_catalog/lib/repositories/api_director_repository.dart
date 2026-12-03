import 'package:dio/dio.dart';

import '../core/api_exceptions.dart';
import '../models/director.dart';
import '../models/director_query.dart';
import '../models/page_result.dart';
import 'director_repository.dart';

class ApiDirectorRepository implements DirectorRepository {
  ApiDirectorRepository(this._dio);
  final Dio _dio;
  CancelToken? _cancel;

  @override
  Future<List<Director>> options() async {
    final response = await guardRead(
      () => _dio.get('/directors', queryParameters: {'page': 1, 'size': 50}),
    );
    final data = (response.data as Map).cast<String, dynamic>();
    return (data['items'] as List)
        .map((item) => Director.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  @override
  Future<PageResult<Director>> find(DirectorQuery q) async {
    _cancel?.cancel('Устаревший запрос');
    final token = CancelToken();
    _cancel = token;
    final query = <String, dynamic>{
      if (q.search.trim().isNotEmpty) 'search': q.search.trim(),
      if (q.country != null) 'country': q.country,
      'sort': '${q.sortField},${q.sortAscending ? 'asc' : 'desc'}',
      'page': q.page,
      'size': q.size,
      if (q.includeDeleted) 'includeDeleted': true,
    };
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await guard(
          () => _dio.get(
            '/directors',
            queryParameters: query,
            cancelToken: token,
          ),
        );
        final data = (response.data as Map).cast<String, dynamic>();
        return PageResult(
          items: (data['items'] as List)
              .map(
                (item) =>
                    Director.fromJson((item as Map).cast<String, dynamic>()),
              )
              .toList(),
          page: (data['page'] as num).toInt(),
          size: (data['size'] as num).toInt(),
          total: (data['total'] as num).toInt(),
        );
      } on NetworkException {
        if (token.isCancelled || attempt == 2) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
      }
    }
    throw const NetworkException();
  }

  @override
  Future<Director?> findById(int id) async => Director.fromJson(
    (await guardRead(() => _dio.get('/directors/$id'))).data
        as Map<String, dynamic>,
  );

  @override
  Future<Director> create(Director value) async => Director.fromJson(
    (await guard(() => _dio.post('/directors', data: value.toJson()))).data
        as Map<String, dynamic>,
  );

  @override
  Future<Director> update(Director value) async => Director.fromJson(
    (await guard(
          () => _dio.put('/directors/${value.id}', data: value.toJson()),
        )).data
        as Map<String, dynamic>,
  );

  @override
  Future<void> softDelete(int id) async =>
      guard(() => _dio.delete('/directors/$id'));

  @override
  Future<void> hardDelete(int id) async => guard(
    () => _dio.delete('/directors/$id', queryParameters: {'hard': true}),
  );

  @override
  Future<void> restore(int id) async =>
      guard(() => _dio.post('/directors/$id/restore'));

  @override
  Future<int> deleteMany(List<int> ids) async {
    final response = await guard(
      () => _dio.post('/directors/bulk-delete', data: {'ids': ids}),
    );
    return ((response.data as Map)['deleted'] as num).toInt();
  }
}
