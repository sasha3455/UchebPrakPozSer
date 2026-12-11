import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_exceptions.dart';
import '../repositories/supabase_catalog_repository.dart';

class SupabaseSession extends ChangeNotifier {
  SupabaseSession(String url, String key, this._prefs)
    : _client = Dio(
        BaseOptions(
          baseUrl: url,
          headers: {'apikey': key},
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ),
      ),
      _auth = Dio(
        BaseOptions(
          baseUrl: url,
          headers: {'apikey': key},
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ),
      ) {
    repository = SupabaseCatalogRepository(_client);
    _client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['Authorization'] = 'Bearer $_access';
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode != 401 ||
              error.requestOptions.extra['retried'] == true) {
            handler.next(error);
            return;
          }
          try {
            await refresh();
            error.requestOptions.extra['retried'] = true;
            handler.resolve(await _client.fetch<dynamic>(error.requestOptions));
          } on DioException catch (retryError) {
            handler.next(retryError);
          } catch (_) {
            handler.next(error);
          }
        },
      ),
    );
  }
  final Dio _client;
  final Dio _auth;
  final SharedPreferences _prefs;
  late final SupabaseCatalogRepository repository;
  String? _access;
  String? _refresh;
  String? memberId;
  String? role;
  Future<void>? _refreshing;
  bool get signedIn => memberId != null && role != null;

  Future<void> restore() async {
    _refresh = _prefs.getString('catalog_refresh');
    if (_refresh != null) await refresh();
  }

  Future<void> manageAccount(CatalogRow payload) async {
    await guard(
      () => _client.post('/functions/v1/catalog-users', data: payload),
    );
  }

  Future<void> register(String email, String password, String name) async {
    await guard(
      () => _auth.post(
        '/auth/v1/signup',
        data: {
          'email': email,
          'password': password,
          'data': {'name': name},
        },
      ),
    );
  }

  Future<void> login(String email, String password) async {
    final result = await guard(
      () => _auth.post<Map<String, dynamic>>(
        '/auth/v1/token',
        queryParameters: {'grant_type': 'password'},
        data: {'email': email, 'password': password},
      ),
    );
    await _accept(result.data!);
  }

  Future<void> refresh() =>
      _refreshing ??= _renew().whenComplete(() => _refreshing = null);

  Future<void> _renew() async {
    final saved = _refresh;
    if (saved == null) throw const UnauthorizedException();
    try {
      final result = await guard(
        () => _auth.post<Map<String, dynamic>>(
          '/auth/v1/token',
          queryParameters: {'grant_type': 'refresh_token'},
          data: {'refresh_token': saved},
        ),
      );
      await _accept(result.data!, loadRole: role == null);
    } on ApiException catch (error) {
      if (error is! NetworkException) await _clear();
      rethrow;
    }
  }

  Future<void> _accept(CatalogRow data, {bool loadRole = true}) async {
    _access = data['access_token'] as String;
    _refresh = data['refresh_token'] as String;
    await _prefs.setString('catalog_refresh', _refresh!);
    if (loadRole) {
      final user = data['user'] as Map<String, dynamic>;
      final id = user['id'] as String;
      final rows = await guard(
        () => _auth.get<List<dynamic>>(
          '/rest/v1/members',
          queryParameters: {'id': 'eq.$id', 'select': 'role'},
          options: Options(headers: {'Authorization': 'Bearer $_access'}),
        ),
      );
      final member = rows.data?.singleOrNull as Map?;
      if (member == null) throw const ForbiddenException('Профиль не найден.');
      memberId = id;
      role = member['role'] as String;
    }
    notifyListeners();
  }

  Future<void> logout() async {
    final access = _access;
    await _clear();
    if (access != null) {
      await guard(
        () => _auth.post(
          '/auth/v1/logout',
          options: Options(headers: {'Authorization': 'Bearer $access'}),
        ),
      );
    }
  }

  Future<void> _clear() async {
    _access = null;
    _refresh = null;
    memberId = null;
    role = null;
    await _prefs.remove('catalog_refresh');
    notifyListeners();
  }
}
