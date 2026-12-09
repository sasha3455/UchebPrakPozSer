import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_exceptions.dart';
import 'config.dart';
import '../state/auth_notifier.dart';

Dio buildDio({AuthNotifier? auth}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
      validateStatus: (status) => status != null && status < 500,
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (auth?.accessToken != null) {
          options.headers['Authorization'] = 'Bearer ${auth!.accessToken}';
        }
        if (kDebugMode) debugPrint('[API] ${options.method} ${options.uri}');
        handler.next(options);
      },
      onResponse: (response, handler) {
        if (kDebugMode) {
          debugPrint(
            '[API] ${response.statusCode} ${response.requestOptions.uri}',
          );
        }
        final status = response.statusCode ?? 0;
        if (status >= 400) {
          handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
              error: mapHttpError(status, response.data),
            ),
            true,
          );
        } else {
          handler.next(response);
        }
      },
      onError: (error, handler) async {
        if (kDebugMode) {
          debugPrint('[API] error ${error.requestOptions.uri}: ${error.type}');
        }
        if (auth != null &&
            error.response?.statusCode == 401 &&
            !error.requestOptions.path.contains('/auth/') &&
            error.requestOptions.extra['retried'] != true) {
          final token = await auth.refreshTokens();
          if (token != null) {
            final options = error.requestOptions;
            options.headers['Authorization'] = 'Bearer $token';
            options.extra['retried'] = true;
            try {
              final response = await dio.fetch<dynamic>(options);
              handler.resolve(response);
              return;
            } on DioException catch (retryError) {
              handler.next(retryError);
              return;
            }
          }
        }
        handler.next(error);
      },
    ),
  );
  return dio;
}
