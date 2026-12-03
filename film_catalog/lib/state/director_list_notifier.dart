import 'package:flutter/foundation.dart';

import '../models/director.dart';
import '../models/director_query.dart';
import '../models/page_result.dart';
import '../repositories/director_repository.dart';
import 'load_status.dart';

class DirectorListNotifier extends ChangeNotifier {
  DirectorListNotifier(this._repository);

  final DirectorRepository _repository;
  DirectorQuery _query = const DirectorQuery();
  PageResult<Director> _result = PageResult.empty();
  LoadStatus _status = LoadStatus.idle;
  String? _error;
  final Set<int> _selected = {};
  bool _disposed = false;
  int _loadVersion = 0;
  List<Director> _options = [];
  bool _optionsLoaded = false;
  String? _optionsError;
  Future<void>? _optionsFuture;
  List<Director> get options => List.unmodifiable(_options);
  String? get optionsError => _optionsError;

  Future<void> initialize() async {
    await load();
    await loadOptions();
  }

  Future<void> loadOptions({bool force = false}) async {
    final pending = _optionsFuture;
    if (pending != null) {
      await pending;
      if (!force) return;
    }
    if (_optionsLoaded && !force) return;
    final next = _loadOptions();
    _optionsFuture = next;
    try {
      await next;
    } finally {
      if (identical(_optionsFuture, next)) _optionsFuture = null;
    }
  }

  Future<void> _loadOptions() async {
    try {
      _options = await _repository.options();
      _optionsLoaded = true;
      _optionsError = null;
      _safeNotify();
    } catch (error) {
      _optionsError = '$error';
      _safeNotify();
    }
  }

  DirectorQuery get query => _query;
  PageResult<Director> get result => _result;
  LoadStatus get status => _status;
  String? get error => _error;
  Set<int> get selected => Set.unmodifiable(_selected);
  bool get hasSelection => _selected.isNotEmpty;

  Future<void> load() async {
    final version = ++_loadVersion;
    _status = LoadStatus.loading;
    _error = null;
    _safeNotify();
    try {
      final result = await _repository.find(_query);
      if (version != _loadVersion) return;
      _result = result;
      _status = LoadStatus.success;
    } catch (e) {
      if (version != _loadVersion) return;
      _error = 'Не удалось загрузить режиссёров: $e';
      _status = LoadStatus.error;
    }
    _safeNotify();
  }

  Future<void> applyQuery(DirectorQuery next) async {
    if (_query == next && _status == LoadStatus.success) return;
    _query = next;
    _selected.clear();
    await load();
  }

  void toggleSelection(int id) {
    _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
    _safeNotify();
  }

  Future<void> deleteSelected() async {
    await _repository.deleteMany(_selected.toList());
    _selected.clear();
    await load();
    await loadOptions(force: true);
  }

  Future<void> softDelete(int id) async {
    await _repository.softDelete(id);
    await load();
    await loadOptions(force: true);
  }

  Future<void> hardDelete(int id) async {
    await _repository.hardDelete(id);
    await load();
    await loadOptions(force: true);
  }

  Future<void> restore(int id) async {
    await _repository.restore(id);
    await load();
    await loadOptions(force: true);
  }

  Future<Director?> findById(int id) => _repository.findById(id);

  Future<Director> save(Director director) async {
    final saved = director.id == 0
        ? await _repository.create(director)
        : await _repository.update(director);
    await load();
    await loadOptions(force: true);
    return saved;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
