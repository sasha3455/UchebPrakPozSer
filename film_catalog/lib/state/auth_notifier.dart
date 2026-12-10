import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_exceptions.dart';
import '../core/config.dart';
import '../models/app_user.dart';
import '../repositories/auth_api.dart';

class AuthNotifier extends ChangeNotifier {
  AuthNotifier(this._prefs, this._api);
  static const _accessKey = 'auth_access_token';
  static const _refreshKey = 'auth_refresh_token';
  static const _sessionKey = 'auth_session_expires';
  static const _lastActionKey = 'auth_last_action';
  static const _demoRoleKey = 'auth_demo_role';

  final SharedPreferences _prefs;
  final AuthApi _api;
  AppUser? _user;
  String? _access;
  String? _refresh;
  DateTime? _sessionExpires;
  Future<String?>? _refreshing;
  Timer? _timer;
  Timer? _absoluteTimer;
  DateTime? _lastActivity;
  bool warning = false;
  String? notice;

  AppUser? get user => _user;
  String? get accessToken => _access;
  bool get isAuthenticated => _user != null;
  Role get displayRole {
    if (kDebugMode) {
      final name = _prefs.getString(_demoRoleKey);
      for (final role in Role.values) {
        if (role.name == name) return role;
      }
    }
    return _user?.role ?? Role.reader;
  }

  bool get canManageCatalog =>
      !useApi || (isAuthenticated && displayRole.canManageCatalog);
  bool get canManageUsers => isAuthenticated && displayRole.canManageUsers;
  bool get canPurge => !useApi || (isAuthenticated && displayRole.canPurge);

  Future<void> restore() async {
    _access = _prefs.getString(_accessKey);
    _refresh = _prefs.getString(_refreshKey);
    _sessionExpires = DateTime.tryParse(_prefs.getString(_sessionKey) ?? '');
    if (_access == null) return;
    if (_sessionExpires != null && !DateTime.now().isBefore(_sessionExpires!)) {
      await logout(noticeText: 'Время сессии истекло.');
      return;
    }
    final lastAction = DateTime.tryParse(
      _prefs.getString(_lastActionKey) ?? '',
    );
    if (lastAction != null &&
        DateTime.now().difference(lastAction) >= const Duration(minutes: 3)) {
      await logout(noticeText: 'Сессия завершена из-за неактивности.');
      return;
    }
    _lastActivity = lastAction ?? DateTime.now();
    try {
      _user = await _api.me(_access!);
    } on UnauthorizedException {
      final newAccess = await refreshTokens();
      if (newAccess == null) return;
    } catch (_) {
      // Keep tokens during a temporary server outage. Login remains available.
    }
    if (_user != null) _schedule();
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    final tokens = await _api.login(username, password);
    await _accept(tokens);
  }

  Future<AppUser> register(String username, String name, String password) =>
      _api.register(username, name, password);

  Future<void> _accept(AuthTokens tokens) async {
    _access = tokens.access;
    _refresh = tokens.refresh;
    _user = tokens.user;
    _sessionExpires = tokens.sessionExpiresAt;
    warning = false;
    notice = null;
    await _prefs.setString(_accessKey, tokens.access);
    await _prefs.setString(_refreshKey, tokens.refresh);
    await _prefs.setString(
      _sessionKey,
      tokens.sessionExpiresAt.toIso8601String(),
    );
    _lastActivity = DateTime.now();
    await _prefs.setString(_lastActionKey, _lastActivity!.toIso8601String());
    _schedule();
    notifyListeners();
  }

  Future<String?> refreshTokens() =>
      _refreshing ??= _refreshInternal().whenComplete(() => _refreshing = null);

  Future<String?> _refreshInternal() async {
    final token = _refresh;
    if (token == null) {
      await logout(noticeText: 'Сессия истекла. Войдите снова.');
      return null;
    }
    try {
      final tokens = await _api.refresh(token);
      await _accept(tokens);
      return tokens.access;
    } catch (_) {
      await logout(noticeText: 'Сессия истекла. Войдите снова.');
      return null;
    }
  }

  Future<void> logout({String? noticeText}) async {
    final access = _access;
    _timer?.cancel();
    _absoluteTimer?.cancel();
    _user = null;
    _access = null;
    _refresh = null;
    _sessionExpires = null;
    _lastActivity = null;
    warning = false;
    notice = noticeText;
    await _prefs.remove(_accessKey);
    await _prefs.remove(_refreshKey);
    await _prefs.remove(_sessionKey);
    await _prefs.remove(_lastActionKey);
    await _prefs.remove(_demoRoleKey);
    notifyListeners();
    if (access != null) {
      try {
        await _api.logout(access);
      } catch (_) {
        /* Session already expired. */
      }
    }
  }

  void activity() {
    if (!isAuthenticated) return;
    final now = DateTime.now();
    if (_lastActivity != null &&
        now.difference(_lastActivity!) < const Duration(seconds: 1)) {
      return;
    }
    _lastActivity = now;
    _prefs.setString(_lastActionKey, now.toIso8601String());
    if (warning) {
      warning = false;
      notifyListeners();
    }
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!isAuthenticated) return;
    final remaining = _sessionExpires?.difference(DateTime.now());
    if (remaining != null && remaining <= Duration.zero) {
      unawaited(logout(noticeText: 'Время сессии истекло.'));
      return;
    }
    _absoluteTimer?.cancel();
    if (remaining != null) {
      _absoluteTimer = Timer(
        remaining,
        () => unawaited(logout(noticeText: 'Время сессии истекло.')),
      );
    }
    final idleLeft =
        const Duration(minutes: 3) -
        DateTime.now().difference(_lastActivity ?? DateTime.now());
    if (idleLeft <= Duration.zero) {
      unawaited(logout(noticeText: 'Сессия завершена из-за неактивности.'));
      return;
    }
    if (idleLeft <= const Duration(seconds: 30)) {
      warning = true;
      notifyListeners();
      _timer = Timer(
        idleLeft,
        () => unawaited(
          logout(noticeText: 'Сессия завершена из-за неактивности.'),
        ),
      );
      return;
    }
    _timer = Timer(idleLeft - const Duration(seconds: 30), () {
      warning = true;
      notifyListeners();
      _timer = Timer(
        const Duration(seconds: 30),
        () => unawaited(
          logout(noticeText: 'Сессия завершена из-за неактивности.'),
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _absoluteTimer?.cancel();
    super.dispose();
  }
}
