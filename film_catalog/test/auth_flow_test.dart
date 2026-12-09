import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:film_catalog/core/api_client.dart';
import 'package:film_catalog/core/api_exceptions.dart';
import 'package:film_catalog/models/app_user.dart';
import 'package:film_catalog/repositories/auth_api.dart';
import 'package:film_catalog/state/auth_notifier.dart';

const reader = AppUser(
  id: 1,
  username: 'reader',
  name: 'Зритель',
  role: Role.reader,
);

class FakeAuthApi extends AuthApi {
  FakeAuthApi() : super('http://localhost:8080/api');
  int refreshCount = 0;
  bool rejectRefresh = false;

  @override
  Future<AuthTokens> login(String username, String password) async =>
      AuthTokens(
        'old',
        'refresh-old',
        reader,
        DateTime.now().add(const Duration(hours: 1)),
      );

  @override
  Future<AuthTokens> refresh(String token) async {
    refreshCount++;
    if (rejectRefresh) throw StateError('expired');
    return AuthTokens(
      'new',
      'refresh-new',
      reader,
      DateTime.now().add(const Duration(hours: 1)),
    );
  }

  @override
  Future<AppUser> me(String access) async => reader;

  @override
  Future<void> logout(String access) async {}
}

class TokenAdapter implements HttpClientAdapter {
  int calls = 0;
  final headers = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    headers.add('${options.headers['Authorization']}');
    final status = options.headers['Authorization'] == 'Bearer new' ? 200 : 401;
    final payload = status == 200 ? {'items': []} : {'message': 'Токен истёк'};
    return ResponseBody.fromString(
      jsonEncode(payload),
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class ForbiddenAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({'message': 'Недостаточно прав.'}),
    403,
    headers: {
      'content-type': ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('401 refreshes token and retries original request once', () async {
    final api = FakeAuthApi();
    final auth = AuthNotifier(await SharedPreferences.getInstance(), api);
    await auth.login('reader', 'Reader123!');
    final dio = buildDio(auth: auth);
    final adapter = TokenAdapter();
    dio.httpClientAdapter = adapter;
    final response = await dio.get('/movies');
    expect(response.statusCode, 200);
    expect(api.refreshCount, 1);
    expect(adapter.calls, 2);
    expect(adapter.headers, ['Bearer old', 'Bearer new']);
    auth.dispose();
  });

  test('failed refresh logs out without a request loop', () async {
    final api = FakeAuthApi()..rejectRefresh = true;
    final auth = AuthNotifier(await SharedPreferences.getInstance(), api);
    await auth.login('reader', 'Reader123!');
    final dio = buildDio(auth: auth);
    final adapter = TokenAdapter();
    dio.httpClientAdapter = adapter;
    await expectLater(dio.get('/movies'), throwsA(isA<DioException>()));
    expect(api.refreshCount, 1);
    expect(adapter.calls, 1);
    expect(auth.isAuthenticated, isFalse);
    auth.dispose();
  });

  test(
    'local UI role override cannot make a server operation succeed',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final auth = AuthNotifier(prefs, FakeAuthApi());
      await auth.login('reader', 'Reader123!');
      await prefs.setString('auth_demo_role', 'admin');
      expect(auth.displayRole, Role.admin);
      expect(auth.user!.role, Role.reader);
      final dio = buildDio(auth: auth)..httpClientAdapter = ForbiddenAdapter();
      await expectLater(
        guard(() => dio.post('/movies', data: {})),
        throwsA(isA<ForbiddenException>()),
      );
      auth.dispose();
    },
  );

  test('reload restores user from token and logout clears tokens', () async {
    final prefs = await SharedPreferences.getInstance();
    final first = AuthNotifier(prefs, FakeAuthApi());
    await first.login('reader', 'Reader123!');
    first.dispose();
    final second = AuthNotifier(prefs, FakeAuthApi());
    await second.restore();
    expect(second.isAuthenticated, isTrue);
    expect(second.user?.name, 'Зритель');
    expect(prefs.getString('auth_access_token'), 'old');
    expect(prefs.getKeys().any((key) => key.contains('password')), isFalse);
    await second.logout();
    expect(prefs.getString('auth_access_token'), isNull);
    expect(prefs.getString('auth_refresh_token'), isNull);
    second.dispose();
  });
}
