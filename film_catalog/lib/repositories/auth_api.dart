import 'package:dio/dio.dart';

import '../core/api_exceptions.dart';
import '../models/app_user.dart';

class AuthTokens {
  const AuthTokens(this.access, this.refresh, this.user, this.sessionExpiresAt);
  final String access;
  final String refresh;
  final AppUser user;
  final DateTime sessionExpiresAt;
  factory AuthTokens.fromJson(Map<String, dynamic> data) => AuthTokens(
    data['accessToken'] as String,
    data['refreshToken'] as String,
    AppUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
    DateTime.parse(data['sessionExpiresAt'] as String),
  );
}

class AuthApi {
  AuthApi(String baseUrl)
    : _dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          headers: {'Content-Type': 'application/json'},
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
  final Dio _dio;

  Future<AuthTokens> login(String username, String password) async {
    final response = await guard(
      () => _dio.post(
        '/auth/login',
        data: {'username': username, 'password': password},
      ),
    );
    return AuthTokens.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AppUser> register(
    String username,
    String name,
    String password,
  ) async {
    final response = await guard(
      () => _dio.post(
        '/auth/register',
        data: {'username': username, 'name': name, 'password': password},
      ),
    );
    return AppUser.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AppUser> me(String access) async {
    final response = await guard(
      () => _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $access'}),
      ),
    );
    return AppUser.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AuthTokens> refresh(String token) async {
    final response = await guard(
      () => _dio.post('/auth/refresh', data: {'refreshToken': token}),
    );
    return AuthTokens.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<void> logout(String access) async {
    await guard(
      () => _dio.post(
        '/auth/logout',
        options: Options(headers: {'Authorization': 'Bearer $access'}),
      ),
    );
  }
}
