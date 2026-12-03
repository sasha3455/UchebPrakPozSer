import 'package:dio/dio.dart';

import '../core/api_exceptions.dart';
import '../models/movie.dart';
import '../models/movie_query.dart';
import '../models/page_result.dart';
import 'movie_repository.dart';

class ApiMovieRepository implements MovieRepository {
  ApiMovieRepository(this._dio);
  final Dio _dio;
  CancelToken? _findCancel;

  Map<String, dynamic> _query(MovieQuery q) => {
    if (q.search.trim().isNotEmpty) 'search': q.search.trim(),
    if (q.genre != null) 'genre': q.genre,
    if (q.studio != null) 'studio': q.studio,
    if (q.yearFrom != null) 'yearFrom': q.yearFrom,
    if (q.yearTo != null) 'yearTo': q.yearTo,
    'sort': '${q.sortField},${q.sortAscending ? 'asc' : 'desc'}',
    'page': q.page,
    'size': q.size,
    if (q.includeDeleted) 'includeDeleted': true,
    if (q.forceError) '__fail': 500,
    if (q.delay > 0) '__delay': q.delay,
  };

  Future<Response<dynamic>> _read(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancel,
  }) =>
      guard(() => _dio.get(path, queryParameters: query, cancelToken: cancel));

  @override
  Future<PageResult<Movie>> find(MovieQuery q) async {
    _findCancel?.cancel('Устаревший поисковый запрос');
    final cancel = CancelToken();
    _findCancel = cancel;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await _read(
          '/movies',
          query: _query(q),
          cancel: cancel,
        );
        final data = (response.data as Map).cast<String, dynamic>();
        final rawItems = data['items'] is List
            ? data['items'] as List
            : const [];
        return PageResult(
          items: rawItems
              .whereType<Map>()
              .map((item) => Movie.fromJson(item.cast<String, dynamic>()))
              .toList(),
          page: data['page'] is num ? (data['page'] as num).toInt() : q.page,
          size: data['size'] is num ? (data['size'] as num).toInt() : q.size,
          total: data['total'] is num ? (data['total'] as num).toInt() : 0,
        );
      } on NetworkException {
        if (cancel.isCancelled || attempt == 2) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 250 * (attempt + 1)));
      }
    }
    throw const NetworkException();
  }

  @override
  Future<Movie?> findById(int id) async {
    final response = await guardRead(() => _dio.get('/movies/$id'));
    return Movie.fromJson((response.data as Map).cast<String, dynamic>());
  }

  @override
  Future<Movie> create(Movie movie) async {
    final response = await guard(
      () => _dio.post('/movies', data: movie.toJson()),
    );
    return Movie.fromJson((response.data as Map).cast<String, dynamic>());
  }

  @override
  Future<Movie> update(Movie movie) async {
    final response = await guard(
      () => _dio.put('/movies/${movie.id}', data: movie.toJson()),
    );
    return Movie.fromJson((response.data as Map).cast<String, dynamic>());
  }

  @override
  Future<void> softDelete(int id) async {
    await guard(() => _dio.delete('/movies/$id'));
  }

  @override
  Future<void> hardDelete(int id) async {
    await guard(
      () => _dio.delete('/movies/$id', queryParameters: {'hard': true}),
    );
  }

  @override
  Future<void> restore(int id) async {
    await guard(() => _dio.post('/movies/$id/restore'));
  }

  @override
  Future<int> deleteMany(List<int> ids) async {
    final response = await guard(
      () => _dio.post('/movies/bulk-delete', data: {'ids': ids}),
    );
    return ((response.data as Map)['deleted'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<bool> isTitleUnique(String title, {int? exceptId}) async {
    final response = await guardRead(
      () => _dio.get(
        '/movies/unique',
        queryParameters: _uniqueQuery(title, exceptId),
      ),
    );
    return (response.data as Map)['unique'] == true;
  }

  Map<String, dynamic> _uniqueQuery(String title, int? exceptId) {
    final query = <String, dynamic>{'title': title};
    if (exceptId != null) query['exceptId'] = exceptId;
    return query;
  }
}
