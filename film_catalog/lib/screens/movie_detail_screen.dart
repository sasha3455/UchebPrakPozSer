import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/validators.dart';
import '../core/api_exceptions.dart';
import '../models/movie.dart';
import '../state/director_list_notifier.dart';
import '../state/movie_list_notifier.dart';
import '../state/reference_data_notifier.dart';
import '../state/auth_notifier.dart';
import 'movie_list_screen.dart';

class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({required this.id, super.key});
  final int id;
  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _year = TextEditingController();
  final _duration = TextEditingController();
  final _rating = TextEditingController();
  final _description = TextEditingController();
  Movie? _movie;
  bool _loading = true;
  String? _loadError;
  bool _saving = false;
  bool _dirty = false;
  Map<String, String> _serverErrors = {};
  String _fallbackStudio = movieStudios.first;
  Set<int> _genreIds = {};
  Set<int> _directorIds = {};
  int? _studioId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Movie? movie;
    final refs = context.read<ReferenceDataNotifier>();
    final directors = context.read<DirectorListNotifier>();
    final movies = context.read<MovieListNotifier>();
    try {
      await refs.load();
      if (refs.error != null) throw NetworkException(refs.error!);
      await directors.loadOptions();
      if (directors.optionsError != null) {
        throw NetworkException(directors.optionsError!);
      }
      if (widget.id != 0) {
        movie = await movies.findById(widget.id);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '$error';
        });
      }
      return;
    }
    if (!mounted) return;
    _movie = movie;
    if (movie != null) {
      _title.text = movie.title;
      _year.text = '${movie.year}';
      _duration.text = '${movie.durationMinutes}';
      _rating.text = '${movie.rating}';
      _description.text = movie.description;
      _fallbackStudio = movie.studio;
      _studioId = movie.studioId;
      _genreIds = movie.genreIds.toSet();
      _directorIds = movie.directorIds.toSet();
    } else {
      _year.text = '2024';
      _duration.text = '120';
      _rating.text = '7.0';
    }
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_saving) return;
    _serverErrors = {};
    if (!_formKey.currentState!.validate()) return;
    final refs = context.read<ReferenceDataNotifier>();
    final studios = refs.studios.where((item) => !item.isDeleted).toList();
    final selectedStudio =
        studios.where((item) => item.id == _studioId).firstOrNull ??
        (studios.isNotEmpty ? studios.first : null);
    final title = _title.text.trim();
    setState(() => _saving = true);
    final movie = Movie(
      id: _movie?.id ?? 0,
      title: title,
      year: int.parse(_year.text),
      durationMinutes: int.parse(_duration.text),
      genre: _genreName(refs),
      studio: selectedStudio?.name ?? _fallbackStudio,
      studioId: selectedStudio?.id,
      genreIds: _genreIds.toList(),
      directorIds: _directorIds.toList(),
      rating: double.parse(_rating.text.replaceAll(',', '.')),
      description: _description.text.trim(),
      deletedAt: _movie?.deletedAt,
    );
    try {
      await context.read<MovieListNotifier>().save(movie);
      if (mounted) context.go('/movies');
    } on ValidationException catch (error) {
      if (!mounted) return;
      setState(() => _serverErrors = error.errors);
      _formKey.currentState!.validate();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _genreName(ReferenceDataNotifier refs) {
    final selected = refs.genres
        .where((item) => _genreIds.contains(item.id))
        .firstOrNull;
    return selected?.name ?? 'Драма';
  }

  Future<void> _hardDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить фильм навсегда?'),
        content: Text(
          '«${_movie?.title}» будет удалён без возможности восстановления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<MovieListNotifier>().hardDelete(_movie!.id);
      if (mounted) context.go('/movies');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _loadError = null;
                  });
                  _load();
                },
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }
    final auth = context.watch<AuthNotifier>();
    if (!auth.canManageCatalog && _movie != null) {
      final movie = _movie!;
      return Scaffold(
        appBar: AppBar(title: Text(movie.title)),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(movie.title, style: Theme.of(context).textTheme.headlineSmall),
            Text('${movie.year} · ${movie.genre} · ${movie.studio}'),
            Text('Рейтинг: ${movie.rating} · ${movie.durationMinutes} мин.'),
            const SizedBox(height: 16),
            Text(movie.description),
          ],
        ),
      );
    }
    final refs = context.watch<ReferenceDataNotifier>();
    final directorState = context.watch<DirectorListNotifier>();
    final directors = directorState.options.isNotEmpty
        ? directorState.options
        : directorState.result.items;
    final studios = refs.studios.where((item) => !item.isDeleted).toList();
    final genres = refs.genres.where((item) => !item.isDeleted).toList();
    final studioId =
        _studioId ??
        studios.where((item) => item.name == _fallbackStudio).firstOrNull?.id ??
        studios.firstOrNull?.id;
    if (_genreIds.isEmpty && genres.isNotEmpty) {
      _genreIds = {genres.first.id};
    }
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.id == 0 ? 'Новый фильм' : 'Карточка фильма'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: () {
                  if (_serverErrors.isNotEmpty) _serverErrors = {};
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_movie != null) _MovieSummary(movie: _movie!),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _title,
                      decoration: const InputDecoration(labelText: 'Название'),
                      validator: (value) =>
                          _serverErrors['title'] ??
                          V.combine([
                            V.required('Введите название'),
                            V.length(min: 2, max: 200),
                          ])(value),
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) => Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: constraints.maxWidth < 540
                                ? constraints.maxWidth
                                : 180,
                            child: TextFormField(
                              controller: _year,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Год',
                              ),
                              validator: (value) =>
                                  _serverErrors['year'] ??
                                  V.integer(min: 1880, max: 2100)(value),
                            ),
                          ),
                          SizedBox(
                            width: constraints.maxWidth < 540
                                ? constraints.maxWidth
                                : 180,
                            child: TextFormField(
                              controller: _duration,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Длительность, мин.',
                              ),
                              validator: (value) =>
                                  _serverErrors['durationMinutes'] ??
                                  V.positiveInteger()(value),
                            ),
                          ),
                          SizedBox(
                            width: constraints.maxWidth < 540
                                ? constraints.maxWidth
                                : 180,
                            child: TextFormField(
                              controller: _rating,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Рейтинг',
                              ),
                              validator: (value) =>
                                  _serverErrors['rating'] ??
                                  V.decimal(min: 0, max: 10)(value),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: studioId,
                      decoration: const InputDecoration(labelText: 'Студия'),
                      items: studios
                          .map(
                            (studio) => DropdownMenuItem(
                              value: studio.id,
                              child: Text(studio.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() => _studioId = value),
                      validator: (value) =>
                          _serverErrors['studioId'] ??
                          (value == null ? 'Выберите студию' : null),
                    ),
                    const SizedBox(height: 12),
                    _chipField<List<int>>(
                      label: 'Жанры',
                      values: genres.map((genre) => (genre.id, genre.name)),
                      selected: _genreIds,
                      onChanged: (value) => setState(() => _genreIds = value),
                      emptyMessage: 'Выберите хотя бы один жанр',
                    ),
                    const SizedBox(height: 12),
                    _chipField<List<int>>(
                      label: 'Режиссёры',
                      values: directors.map(
                        (director) => (director.id, director.name),
                      ),
                      selected: _directorIds,
                      onChanged: (value) =>
                          setState(() => _directorIds = value),
                      emptyMessage: 'Выберите хотя бы одного режиссёра',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(labelText: 'Описание'),
                      validator: (value) =>
                          _serverErrors['description'] ??
                          V.combine([
                            V.required('Добавьте описание'),
                            V.length(min: 10, max: 1000),
                          ])(value),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save),
                      label: Text(_saving ? 'Сохранение…' : 'Сохранить'),
                    ),
                    if (_movie != null && auth.canPurge) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _hardDelete,
                        icon: const Icon(Icons.delete_forever),
                        label: const Text('Удалить навсегда'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chipField<T>({
    required String label,
    required Iterable<(int, String)> values,
    required Set<int> selected,
    required ValueChanged<Set<int>> onChanged,
    required String emptyMessage,
  }) => FormField<List<int>>(
    initialValue: selected.toList(),
    validator: (value) => value == null || value.isEmpty ? emptyMessage : null,
    builder: (field) => InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: field.errorText),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: values.map((entry) {
          final isSelected = selected.contains(entry.$1);
          return FilterChip(
            label: Text(entry.$2),
            selected: isSelected,
            onSelected: (_) {
              final next = {...selected};
              isSelected ? next.remove(entry.$1) : next.add(entry.$1);
              field.didChange(next.toList());
              onChanged(next);
            },
          );
        }).toList(),
      ),
    ),
  );

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Есть несохранённые изменения'),
        content: const Text('Выйти без сохранения?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Остаться'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) context.pop();
  }

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    _duration.dispose();
    _rating.dispose();
    _description.dispose();
    super.dispose();
  }
}

class _MovieSummary extends StatelessWidget {
  const _MovieSummary({required this.movie});
  final Movie movie;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.primaryContainer,
    child: ListTile(
      leading: CircleAvatar(child: Text(movie.title.substring(0, 1))),
      title: Text(movie.title),
      subtitle: Text(
        '${movie.year} · ${movie.genre} · рейтинг ${movie.rating.toStringAsFixed(1)}',
      ),
    ),
  );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
