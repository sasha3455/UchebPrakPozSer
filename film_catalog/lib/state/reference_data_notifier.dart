import 'package:flutter/foundation.dart';

import '../models/reference_entities.dart';
import '../repositories/reference_repository.dart';
import '../core/api_exceptions.dart';

class ReferenceDataNotifier extends ChangeNotifier {
  ReferenceDataNotifier(this.repository) {
    final ids = [
      ...repository.genres.map((item) => item.id),
      ...repository.studios.map((item) => item.id),
      ...repository.viewers.map((item) => item.id),
    ];
    if (ids.isNotEmpty) _nextId = ids.reduce((a, b) => a > b ? a : b) + 1;
  }

  final ReferenceRepository repository;
  int _nextId = 100;
  bool loading = false;
  String? error;
  bool _loaded = false;
  Future<void>? _pendingLoad;

  Future<void> load({bool force = false}) {
    if (_pendingLoad != null) return _pendingLoad!;
    if (_loaded && !force) return Future.value();
    return _pendingLoad = _loadInternal().whenComplete(
      () => _pendingLoad = null,
    );
  }

  Future<void> _loadInternal() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await repository.load();
      _loaded = true;
    } catch (e) {
      error = '$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  List<Genre> get genres => List.unmodifiable(repository.genres);
  List<Studio> get studios => List.unmodifiable(repository.studios);
  List<Viewer> get viewers => List.unmodifiable(repository.viewers);

  Future<void> saveGenre(Genre value) async {
    final saved = await repository.saveEntity(
      'genres',
      value,
      value.id,
      (item) => item.toJson(),
      Genre.fromJson,
    );
    _replaceGenre(
      repository.isApi
          ? saved
          : value.id == 0
          ? Genre(
              id: _nextId++,
              name: value.name,
              description: value.description,
            )
          : value,
    );
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<void> saveStudio(Studio value) async {
    final saved = await repository.saveEntity(
      'studios',
      value,
      value.id,
      (item) => item.toJson(),
      Studio.fromJson,
    );
    _replaceStudio(
      repository.isApi
          ? saved
          : value.id == 0
          ? Studio(
              id: _nextId++,
              name: value.name,
              country: value.country,
              website: value.website,
            )
          : value,
    );
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<String?> saveViewer(Viewer value) async {
    final duplicate =
        !repository.isApi &&
        viewers.any(
          (item) =>
              item.email.toLowerCase() == value.email.toLowerCase() &&
              item.id != value.id,
        );
    if (duplicate) return 'Зритель с таким email уже существует';
    final saved = await repository.saveEntity(
      'viewers',
      value,
      value.id,
      (item) => item.toJson(),
      Viewer.fromJson,
    );
    _replaceViewer(
      repository.isApi
          ? saved
          : value.id == 0
          ? Viewer(
              id: _nextId++,
              name: value.name,
              email: value.email,
              phone: value.phone,
              card: value.card,
            )
          : value,
    );
    if (!repository.isApi) await repository.persist();
    notifyListeners();
    return null;
  }

  Future<String?> deleteStudio(Studio studio, int linkedMovies) async {
    if (!repository.isApi && linkedMovies > 0) {
      return 'Нельзя удалить студию: связанных фильмов $linkedMovies';
    }
    try {
      await repository.deleteEntity('studios', studio.id);
    } on ConflictException catch (error) {
      return error.message;
    }
    final index = repository.studios.indexWhere((item) => item.id == studio.id);
    if (index >= 0) {
      repository.studios[index] = studio.copyWith(deletedAt: DateTime.now());
    }
    if (!repository.isApi) await repository.persist();
    notifyListeners();
    return null;
  }

  Future<void> deleteGenre(Genre value) async {
    await repository.deleteEntity('genres', value.id);
    final index = repository.genres.indexWhere((item) => item.id == value.id);
    if (index >= 0) {
      repository.genres[index] = value.copyWith(deletedAt: DateTime.now());
    }
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<void> deleteViewer(Viewer value) async {
    await repository.deleteEntity('viewers', value.id);
    final index = repository.viewers.indexWhere((item) => item.id == value.id);
    if (index >= 0) {
      repository.viewers[index] = value.copyWith(deletedAt: DateTime.now());
    }
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<void> hardDelete(String type, int id) async {
    await repository.deleteEntity(type, id, hard: true);
    _remove(type, id);
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<void> restore(String type, int id) async {
    await repository.restoreEntity(type, id);
    if (type == 'genres') {
      final index = repository.genres.indexWhere((item) => item.id == id);
      if (index >= 0) {
        repository.genres[index] = repository.genres[index].copyWith(
          clearDeletedAt: true,
        );
      }
    } else if (type == 'studios') {
      final index = repository.studios.indexWhere((item) => item.id == id);
      if (index >= 0) {
        repository.studios[index] = repository.studios[index].copyWith(
          clearDeletedAt: true,
        );
      }
    } else {
      final index = repository.viewers.indexWhere((item) => item.id == id);
      if (index >= 0) {
        repository.viewers[index] = repository.viewers[index].copyWith(
          clearDeletedAt: true,
        );
      }
    }
    if (!repository.isApi) await repository.persist();
    notifyListeners();
  }

  Future<int> deleteMany(String type, List<int> ids) async {
    final count = repository.isApi
        ? await repository.deleteMany(type, ids)
        : ids.length;
    if (repository.isApi) {
      await load(force: true);
    } else {
      for (final id in ids) {
        if (type == 'genres') {
          final item = repository.genres.firstWhere((item) => item.id == id);
          await deleteGenre(item);
        } else if (type == 'studios') {
          final item = repository.studios.firstWhere((item) => item.id == id);
          await deleteStudio(item, 0);
        } else {
          final item = repository.viewers.firstWhere((item) => item.id == id);
          await deleteViewer(item);
        }
      }
    }
    return count;
  }

  void _remove(String type, int id) {
    if (type == 'genres') {
      repository.genres.removeWhere((item) => item.id == id);
    }
    if (type == 'studios') {
      repository.studios.removeWhere((item) => item.id == id);
    }
    if (type == 'viewers') {
      repository.viewers.removeWhere((item) => item.id == id);
    }
  }

  void _replaceGenre(Genre value) {
    final index = repository.genres.indexWhere((item) => item.id == value.id);
    if (index < 0) {
      repository.genres.add(value);
    } else {
      repository.genres[index] = value;
    }
  }

  void _replaceStudio(Studio value) {
    final index = repository.studios.indexWhere((item) => item.id == value.id);
    if (index < 0) {
      repository.studios.add(value);
    } else {
      repository.studios[index] = value;
    }
  }

  void _replaceViewer(Viewer value) {
    final index = repository.viewers.indexWhere((item) => item.id == value.id);
    if (index < 0) {
      repository.viewers.add(value);
    } else {
      repository.viewers[index] = value;
    }
  }
}
