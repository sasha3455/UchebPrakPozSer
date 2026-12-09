import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';

import '../models/reference_entities.dart';
import '../core/api_exceptions.dart';
import '../state/auth_notifier.dart';
import '../models/app_user.dart';

class ReferenceRepository {
  ReferenceRepository(this._prefs, {Dio? dio, AuthNotifier? auth})
    : _dio = dio,
      _auth = auth,
      genres = dio == null
          ? _restore(_prefs, 'genres_v1', seedGenres, Genre.fromJson)
          : [],
      studios = dio == null
          ? _restore(_prefs, 'studios_v1', seedStudios, Studio.fromJson)
          : [],
      viewers = dio == null
          ? _restore(_prefs, 'viewers_v1', seedViewers, Viewer.fromJson)
          : [];

  final SharedPreferences _prefs;
  final Dio? _dio;
  final AuthNotifier? _auth;
  bool get isApi => _dio != null;
  final List<Genre> genres;
  final List<Studio> studios;
  final List<Viewer> viewers;

  Future<void> load() async {
    if (_dio == null) return;
    Future<List<T>> read<T>(
      String path,
      T Function(Map<String, dynamic>) decode,
    ) async {
      final response = await guardRead(
        () => _dio.get(
          path,
          queryParameters: _auth?.user?.role == Role.admin
              ? {'includeDeleted': true}
              : null,
        ),
      );
      return (response.data as List)
          .map((item) => decode((item as Map).cast<String, dynamic>()))
          .toList();
    }

    final results = await Future.wait<dynamic>([
      read('/genres', Genre.fromJson),
      read('/studios', Studio.fromJson),
      if (_auth?.user?.role != Role.reader) read('/viewers', Viewer.fromJson),
    ]);
    genres
      ..clear()
      ..addAll(results[0] as List<Genre>);
    studios
      ..clear()
      ..addAll(results[1] as List<Studio>);
    viewers.clear();
    if (results.length > 2) viewers.addAll(results[2] as List<Viewer>);
  }

  Future<T> saveEntity<T>(
    String type,
    T value,
    int id,
    Map<String, dynamic> Function(T) encode,
    T Function(Map<String, dynamic>) decode,
  ) async {
    if (_dio == null) {
      await persist();
      return value;
    }
    final response = await guard(
      () => id == 0
          ? _dio.post('/$type', data: encode(value))
          : _dio.put('/$type/$id', data: encode(value)),
    );
    return decode((response.data as Map).cast<String, dynamic>());
  }

  Future<void> deleteEntity(String type, int id, {bool hard = false}) async {
    if (_dio == null) return;
    await guard(
      () => _dio.delete(
        '/$type/$id',
        queryParameters: hard ? {'hard': true} : null,
      ),
    );
  }

  Future<void> restoreEntity(String type, int id) async {
    if (_dio == null) return;
    await guard(() => _dio.post('/$type/$id/restore'));
  }

  Future<int> deleteMany(String type, List<int> ids) async {
    if (_dio == null) return 0;
    final response = await guard(
      () => _dio.post('/$type/bulk-delete', data: {'ids': ids}),
    );
    return ((response.data as Map)['deleted'] as num).toInt();
  }

  static List<T> _restore<T>(
    SharedPreferences prefs,
    String key,
    List<T> seed,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = prefs.getString(key);
    if (raw == null) return [...seed];
    try {
      return (jsonDecode(raw) as List)
          .map((item) => fromJson((item as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [...seed];
    }
  }

  Future<void> persist() async {
    await _prefs.setString(
      'genres_v1',
      jsonEncode(genres.map((item) => item.toJson()).toList()),
    );
    await _prefs.setString(
      'studios_v1',
      jsonEncode(studios.map((item) => item.toJson()).toList()),
    );
    await _prefs.setString(
      'viewers_v1',
      jsonEncode(viewers.map((item) => item.toJson()).toList()),
    );
  }
}

const seedGenres = <Genre>[
  Genre(id: 1, name: 'Драма', description: 'Истории о человеческих отношениях'),
  Genre(
    id: 2,
    name: 'Триллер',
    description: 'Напряжённые и загадочные истории',
  ),
  Genre(
    id: 3,
    name: 'Криминал',
    description: 'Истории преступлений и расследований',
  ),
  Genre(id: 4, name: 'Комедия', description: 'Фильмы для хорошего настроения'),
  Genre(id: 5, name: 'Фантастика', description: 'Научные и космические миры'),
  Genre(id: 6, name: 'Боевик', description: 'Динамичные приключения'),
  Genre(id: 7, name: 'Исторический', description: 'События прошлого'),
  Genre(id: 8, name: 'Фэнтези', description: 'Волшебные миры'),
];

const seedStudios = <Studio>[
  Studio(
    id: 1,
    name: '20th Century Fox',
    country: 'США',
    website: 'https://www.20thcenturystudios.com',
  ),
  Studio(
    id: 2,
    name: 'Warner Bros.',
    country: 'США',
    website: 'https://www.warnerbros.com',
  ),
  Studio(
    id: 3,
    name: 'Universal Pictures',
    country: 'США',
    website: 'https://www.universalpictures.com',
  ),
  Studio(
    id: 4,
    name: 'Columbia Pictures',
    country: 'США',
    website: 'https://www.sonypictures.com',
  ),
  Studio(
    id: 5,
    name: 'Paramount Pictures',
    country: 'США',
    website: 'https://www.paramount.com',
  ),
  Studio(
    id: 6,
    name: 'Sony Pictures',
    country: 'США',
    website: 'https://www.sonypictures.com',
  ),
];

final seedViewers = <Viewer>[
  Viewer(
    id: 1,
    name: 'Иван Петров',
    email: 'ivan@example.com',
    phone: '+7 900 111-22-33',
    card: ViewerCard(
      number: 'FC-1001',
      issuedAt: DateTime(2025, 1, 10),
      expiresAt: DateTime(2027, 1, 10),
    ),
  ),
  Viewer(
    id: 2,
    name: 'Анна Смирнова',
    email: 'anna@example.com',
    phone: '+7 900 444-55-66',
    card: ViewerCard(
      number: 'FC-1002',
      issuedAt: DateTime(2025, 2, 5),
      expiresAt: DateTime(2027, 2, 5),
    ),
  ),
];
