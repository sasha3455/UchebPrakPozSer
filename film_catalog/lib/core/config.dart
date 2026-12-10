import 'package:flutter/foundation.dart';

const _configuredApi = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: '/api',
);

final apiBaseUrl = kIsWeb
    ? Uri.base.resolve(_configuredApi).toString()
    : (Uri.parse(_configuredApi).hasScheme ? _configuredApi : '');

const useApi = bool.fromEnvironment('USE_API', defaultValue: false);
