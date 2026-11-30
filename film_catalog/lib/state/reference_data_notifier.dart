import 'package:flutter/foundation.dart';

import '../models/reference_entities.dart';
import '../repositories/reference_repository.dart';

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
  List<Genre> get genres => List.unmodifiable(repository.genres);
  List<Studio> get studios => List.unmodifiable(repository.studios);
  List<Viewer> get viewers => List.unmodifiable(repository.viewers);

  Future<void> saveGenre(Genre value) async {
    _replaceGenre(
      value.id == 0
          ? Genre(
              id: _nextId++,
              name: value.name,
              description: value.description,
            )
          : value,
    );
    await repository.persist();
    notifyListeners();
  }

  Future<void> saveStudio(Studio value) async {
    _replaceStudio(
      value.id == 0
          ? Studio(
              id: _nextId++,
              name: value.name,
              country: value.country,
              website: value.website,
            )
          : value,
    );
    await repository.persist();
    notifyListeners();
  }

  Future<String?> saveViewer(Viewer value) async {
    final duplicate = viewers.any(
      (item) =>
          item.email.toLowerCase() == value.email.toLowerCase() &&
          item.id != value.id,
    );
    if (duplicate) return 'Зритель с таким email уже существует';
    _replaceViewer(
      value.id == 0
          ? Viewer(
              id: _nextId++,
              name: value.name,
              email: value.email,
              phone: value.phone,
              card: value.card,
            )
          : value,
    );
    await repository.persist();
    notifyListeners();
    return null;
  }

  Future<String?> deleteStudio(Studio studio, int linkedMovies) async {
    if (linkedMovies > 0) {
      return 'Нельзя удалить студию: связанных фильмов $linkedMovies';
    }
    final index = repository.studios.indexWhere((item) => item.id == studio.id);
    if (index >= 0) {
      repository.studios[index] = studio.copyWith(deletedAt: DateTime.now());
    }
    await repository.persist();
    notifyListeners();
    return null;
  }

  Future<void> deleteGenre(Genre value) async {
    final index = repository.genres.indexWhere((item) => item.id == value.id);
    if (index >= 0) {
      repository.genres[index] = value.copyWith(deletedAt: DateTime.now());
    }
    await repository.persist();
    notifyListeners();
  }

  Future<void> deleteViewer(Viewer value) async {
    final index = repository.viewers.indexWhere((item) => item.id == value.id);
    if (index >= 0) {
      repository.viewers[index] = value.copyWith(deletedAt: DateTime.now());
    }
    await repository.persist();
    notifyListeners();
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
