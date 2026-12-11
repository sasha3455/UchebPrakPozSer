import '../core/api_exceptions.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/page_result.dart';
import '../repositories/supabase_catalog_repository.dart';
import '../state/supabase_session.dart';

class SupabaseCatalogApp extends StatefulWidget {
  const SupabaseCatalogApp(this.session, {super.key});
  final SupabaseSession session;

  @override
  State<SupabaseCatalogApp> createState() => _SupabaseCatalogAppState();
}

const _titles = {
  CatalogTable.movies: 'Фильмы',
  CatalogTable.directors: 'Режиссёры',
  CatalogTable.studios: 'Студии',
  CatalogTable.genres: 'Жанры',
  CatalogTable.halls: 'Залы',
  CatalogTable.screenings: 'Расписание',
  CatalogTable.profiles: 'Профиль',
  CatalogTable.watchlist: 'Мой список',
  CatalogTable.members: 'Пользователи',
};

Set<CatalogTable> _sections(String? role) => {
  CatalogTable.movies,
  CatalogTable.directors,
  CatalogTable.studios,
  CatalogTable.genres,
  CatalogTable.profiles,
  if (role == 'viewer') CatalogTable.watchlist,
  if (role == 'editor' || role == 'admin') CatalogTable.halls,
  if (role == 'editor') CatalogTable.screenings,
  if (role == 'admin') CatalogTable.members,
};

class _SupabaseCatalogAppState extends State<SupabaseCatalogApp> {
  late final _router = GoRouter(
    refreshListenable: widget.session,
    redirect: (_, state) {
      if (!widget.session.signedIn) {
        return state.uri.path == '/login'
            ? null
            : Uri(
                path: '/login',
                queryParameters: {'from': state.uri.toString()},
              ).toString();
      }
      if (state.uri.path == '/login') {
        final from = state.uri.queryParameters['from'];
        return from != null &&
                from.startsWith('/') &&
                !from.startsWith('//') &&
                Uri.tryParse(from)?.path != '/login'
            ? from
            : '/movies';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/movies'),
      GoRoute(path: '/login', builder: (_, _) => _Login(widget.session)),
      GoRoute(
        path: '/:section',
        builder: (_, state) {
          final name = state.pathParameters['section'];
          final table = CatalogTable.values
              .where((item) => item.name == name)
              .firstOrNull;
          if (!_sections(widget.session.role).contains(table)) {
            return Scaffold(
              appBar: AppBar(title: const Text('Доступ запрещён')),
              body: Center(
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => context.go('/movies'),
                    child: const Text('К каталогу'),
                  ),
                ),
              ),
            );
          }
          return _CatalogPage(
            key: ValueKey(state.uri),
            session: widget.session,
            table: table!,
            uri: state.uri,
          );
        },
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Каталог фильмов и режиссёров',
    theme: ThemeData(colorSchemeSeed: Colors.deepPurple),
    routerConfig: _router,
  );
}

class _Login extends StatefulWidget {
  const _Login(this.session);
  final SupabaseSession session;
  @override
  State<_Login> createState() => _LoginState();
}

class _LoginState extends State<_Login> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _message;
  Map<String, String> _authErrors = {};

  Future<void> _submit() async {
    _authErrors = {};
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_register) {
        await widget.session.register(
          _email.text.trim(),
          _password.text,
          _name.text.trim(),
        );
        if (mounted) {
          setState(() {
            _register = false;
            _message =
                'Подтвердите адрес почты, если это требуется, и войдите.';
          });
        }
      } else {
        await widget.session.login(_email.text.trim(), _password.text);
      }
    } on ValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        _authErrors = error.errors;
        _message = error.errors.isEmpty ? error.message : null;
      });
      _form.currentState!.validate();
    } catch (error) {
      if (mounted) setState(() => _message = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_register ? 'Регистрация' : 'Вход')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Form(
          key: _form,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              if (_register)
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Имя'),
                  validator: (v) =>
                      (v?.trim().length ?? 0) < 2 ? 'Введите имя' : null,
                ),
              TextFormField(
                controller: _email,
                decoration: const InputDecoration(
                  labelText: 'Электронная почта',
                ),
                validator: (v) =>
                    _authErrors['email'] ??
                    (RegExp(r'^\S+@\S+\.\S+$').hasMatch(v?.trim() ?? '')
                        ? null
                        : 'Введите корректный адрес'),
              ),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Пароль'),
                validator: (v) =>
                    _authErrors['password'] ??
                    ((v?.length ?? 0) < 8 ? 'Минимум 8 символов' : null),
              ),
              const SizedBox(height: 16),
              if (_message != null) Text(_message!),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_register ? 'Зарегистрироваться' : 'Войти'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _register = !_register),
                child: Text(_register ? 'Перейти ко входу' : 'Создать аккаунт'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CatalogPage extends StatefulWidget {
  const _CatalogPage({
    required this.session,
    required this.table,
    required this.uri,
    super.key,
  });
  final SupabaseSession session;
  final CatalogTable table;
  final Uri uri;

  @override
  State<_CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<_CatalogPage> {
  bool get _screenings => widget.table == CatalogTable.screenings;

  DateTime? get _selectedDay {
    final raw = widget.uri.queryParameters['day'];
    final date = DateTime.tryParse(raw ?? '');
    return date != null && date.year >= 1900 && date.year <= 2200
        ? DateUtils.dateOnly(date)
        : null;
  }

  String _screeningTime(Object? value) {
    final date = DateTime.tryParse('$value')?.toLocal();
    if (date == null) return '—';
    final locale = MaterialLocalizations.of(context);
    return '${locale.formatCompactDate(date)} ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
  }

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      initialDate: _selectedDay ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: 'Календарь сеансов',
    );
    if (!mounted || day == null) return;
    _go({'day': day.toIso8601String().split('T').first, 'page': '1'});
  }

  late Future<PageResult<CatalogRow>> _data = _load();
  late final _search = TextEditingController(
    text: widget.uri.queryParameters['search'],
  );
  int get _page => (int.tryParse(widget.uri.queryParameters['page'] ?? '') ?? 1)
      .clamp(1, 100000);
  String get _sortColumn => switch (widget.table) {
    CatalogTable.movies => 'title',
    CatalogTable.directors ||
    CatalogTable.studios ||
    CatalogTable.genres ||
    CatalogTable.halls ||
    CatalogTable.members => 'name',
    CatalogTable.screenings => 'starts_at',
    CatalogTable.profiles => 'id',
    CatalogTable.watchlist => 'movie_id',
  };

  Future<PageResult<CatalogRow>> _load() {
    final search = widget.uri.queryParameters['search']?.trim();
    final movie = widget.table == CatalogTable.movies;
    final query = widget.uri.queryParameters;
    final director = widget.table == CatalogTable.directors;
    final film = int.tryParse(query['film'] ?? '');
    final day = _screenings ? _selectedDay : null;
    return widget.session.repository.list(
      widget.table,
      page: _page,
      select: movie
          ? '*,movie_directors(director_id),movie_genres(genre_id)'
          : director && film != null
          ? '*,movie_directors!inner(movie_id)'
          : _screenings
          ? '*,movies(title),halls(name)'
          : '*',
      order: '$_sortColumn.${query['sort'] == 'desc' ? 'desc' : 'asc'}',
      filters: {
        if (day != null) ...{
          'starts_at':
              'lt.${DateTime(day.year, day.month, day.day + 1).toUtc().toIso8601String()}',
          'ends_at': 'gt.${day.toUtc().toIso8601String()}',
        },
        if (search != null &&
            search.isNotEmpty &&
            ['name', 'title'].contains(_sortColumn))
          _sortColumn: 'ilike.*${search.replaceAll('*', '')}*',
        if (movie && int.tryParse(query['year'] ?? '') != null)
          'year': 'eq.${query['year']}',
        if (movie && int.tryParse(query['studio'] ?? '') != null)
          'studio_id': 'eq.${query['studio']}',
        if (movie && double.tryParse(query['rating'] ?? '') != null)
          'rating': 'gte.${query['rating']}',
        if (director && (query['country']?.trim().isNotEmpty ?? false))
          'country': 'ilike.*${query['country']!.trim().replaceAll('*', '')}*',
        if (director && int.tryParse(query['birthYear'] ?? '') != null)
          'birth_year': 'eq.${query['birthYear']}',
        if (director && film != null) 'movie_directors.movie_id': 'eq.$film',
        if (const {
          CatalogTable.movies,
          CatalogTable.directors,
          CatalogTable.genres,
          CatalogTable.studios,
          CatalogTable.halls,
          CatalogTable.screenings,
        }.contains(widget.table))
          'deleted_at': query['deleted'] == 'true' && _editable
              ? 'not.is.null'
              : 'is.null',
      },
    );
  }

  void _go(Map<String, String> changes) => context.go(
    widget.uri
        .replace(queryParameters: {...widget.uri.queryParameters, ...changes})
        .toString(),
  );

  final _selected = <int>{};

  Future<void> _archiveSelected() async {
    try {
      await widget.session.repository.archiveMany(
        widget.table,
        Set.of(_selected),
      );
      if (mounted) {
        setState(() {
          _selected.clear();
          _data = _load();
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  bool get _archivable => const {
    CatalogTable.movies,
    CatalogTable.directors,
    CatalogTable.genres,
    CatalogTable.studios,
    CatalogTable.halls,
    CatalogTable.screenings,
  }.contains(widget.table);

  bool get _editable => switch (widget.table) {
    CatalogTable.profiles || CatalogTable.watchlist => true,
    CatalogTable.members => widget.session.role == 'admin',
    _ => widget.session.role == 'editor' || widget.session.role == 'admin',
  };

  Map<String, Object> _keyFor(CatalogRow row) =>
      widget.table == CatalogTable.watchlist
      ? {
          'member_id': row['member_id'] as String,
          'movie_id': row['movie_id'] as int,
        }
      : {'id': row['id'] as Object};

  Future<void> _editFilters() async {
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _CatalogFilters(
        widget.uri.queryParameters,
        directors: widget.table == CatalogTable.directors,
      ),
    );
    if (mounted && values != null) _go({...values, 'page': '1'});
  }

  Future<void> _openForm([CatalogRow? row]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => widget.table == CatalogTable.screenings
          ? _ScreeningForm(widget.session.repository, row: row)
          : _RecordForm(
              session: widget.session,
              table: widget.table,
              row: row,
              keyValues: row == null ? null : _keyFor(row),
            ),
    );
    if (mounted && result == true) setState(() => _data = _load());
  }

  Future<void> _remove(CatalogRow row, {bool permanent = false}) async {
    try {
      if (permanent ||
          widget.table == CatalogTable.members ||
          widget.table == CatalogTable.watchlist ||
          widget.table == CatalogTable.profiles) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Удалить запись?'),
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
        if (confirmed != true) return;
        if (widget.table == CatalogTable.members) {
          await widget.session.manageAccount({
            'action': 'delete',
            'id': row['id'],
          });
        } else {
          await widget.session.repository.delete(widget.table, _keyFor(row));
        }
      } else {
        await widget.session.repository.update(widget.table, _keyFor(row), {
          'deleted_at': row['deleted_at'] == null
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        });
      }
      if (mounted) setState(() => _data = _load());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_titles[widget.table]!),
      actions: [
        if (_selected.isNotEmpty)
          IconButton(
            tooltip: 'В архив: ${_selected.length}',
            onPressed: _archiveSelected,
            icon: const Icon(Icons.inventory_2_outlined),
          ),
        if (widget.table == CatalogTable.movies ||
            widget.table == CatalogTable.directors)
          IconButton(
            tooltip: 'Фильтры',
            onPressed: _editFilters,
            icon: const Icon(Icons.filter_list),
          ),
        if (_archivable && _editable)
          IconButton(
            tooltip: 'Переключить архив',
            onPressed: () => _go({
              'deleted': widget.uri.queryParameters['deleted'] == 'true'
                  ? 'false'
                  : 'true',
              'page': '1',
            }),
            icon: const Icon(Icons.archive_outlined),
          ),
        IconButton(
          tooltip: 'Обновить',
          onPressed: () => setState(() => _data = _load()),
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Выйти',
          onPressed: () async {
            try {
              await widget.session.logout();
            } catch (_) {}
          },
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    floatingActionButton: _editable
        ? FloatingActionButton(
            tooltip: 'Добавить запись',
            onPressed: () => _openForm(),
            child: const Icon(Icons.add),
          )
        : null,
    drawer: Drawer(
      child: ListView(
        children: [
          for (final section in _sections(widget.session.role))
            ListTile(
              title: Text(_titles[section]!),
              onTap: () => context.go('/${section.name}'),
            ),
        ],
      ),
    ),
    body: Center(
      child: SizedBox(
        width: 1200,
        child: Column(
          children: [
            if (['name', 'title'].contains(_sortColumn))
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _search,
                  onSubmitted: (value) => _go({'search': value, 'page': '1'}),
                  decoration: InputDecoration(
                    labelText: 'Поиск',
                    suffixIcon: IconButton(
                      tooltip: 'Найти',
                      onPressed: () =>
                          _go({'search': _search.text, 'page': '1'}),
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
              ),
            TextButton(
              onPressed: () => _go({
                'sort': widget.uri.queryParameters['sort'] == 'desc'
                    ? 'asc'
                    : 'desc',
              }),
              child: const Text('Сменить порядок сортировки'),
            ),
            if (_screenings)
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.calendar_month),
                    label: Text(
                      _selectedDay == null
                          ? 'Календарь'
                          : MaterialLocalizations.of(
                              context,
                            ).formatCompactDate(_selectedDay!),
                    ),
                  ),
                  if (_selectedDay != null)
                    TextButton(
                      onPressed: () => _go({'day': '', 'page': '1'}),
                      child: const Text('Все сеансы'),
                    ),
                ],
              ),
            Expanded(
              child: FutureBuilder(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${snapshot.error}',
                            textAlign: TextAlign.center,
                          ),
                          OutlinedButton(
                            onPressed: () => setState(() => _data = _load()),
                            child: const Text('Повторить'),
                          ),
                        ],
                      ),
                    );
                  }
                  final page = snapshot.data!;
                  if (page.items.isEmpty && _page == 1) {
                    return const Center(child: Text('Записи не найдены'));
                  }
                  return Column(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          itemCount: page.items.length,
                          itemBuilder: (_, index) {
                            final row = page.items[index];
                            final id = row['id'];
                            final selectable =
                                _editable &&
                                _archivable &&
                                id is int &&
                                row['deleted_at'] == null;

                            return Card(
                              child: ListTile(
                                leading: selectable
                                    ? Checkbox(
                                        value: _selected.contains(id),
                                        onChanged: (value) => setState(() {
                                          if (value == true) {
                                            _selected.add(id);
                                          } else {
                                            _selected.remove(id);
                                          }
                                        }),
                                      )
                                    : null,
                                trailing: _editable
                                    ? PopupMenuButton<String>(
                                        tooltip: 'Действия с записью',
                                        onSelected: (action) {
                                          if (action == 'edit') {
                                            _openForm(row);
                                          } else {
                                            _remove(
                                              row,
                                              permanent: action == 'purge',
                                            );
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                            value: 'edit',
                                            child: Text('Изменить'),
                                          ),
                                          if (widget.table !=
                                                  CatalogTable.members ||
                                              row['id'] !=
                                                  widget.session.memberId)
                                            PopupMenuItem(
                                              value: 'remove',
                                              child: Text(
                                                row['deleted_at'] != null
                                                    ? 'Восстановить'
                                                    : 'Удалить',
                                              ),
                                            ),
                                          if (widget.session.role == 'admin' &&
                                              !const {
                                                CatalogTable.members,
                                                CatalogTable.profiles,
                                                CatalogTable.watchlist,
                                              }.contains(widget.table))
                                            const PopupMenuItem(
                                              value: 'purge',
                                              child: Text('Удалить навсегда'),
                                            ),
                                        ],
                                      )
                                    : null,
                                title: Text(
                                  _screenings
                                      ? ((row['movies'] as Map?)?['title']
                                                ?.toString() ??
                                            'Фильм №${row['movie_id']}')
                                      : '${row[_sortColumn] ?? row['id'] ?? ''}',
                                ),
                                subtitle: Text(
                                  _screenings
                                      ? "${(row['halls'] as Map?)?['name'] ?? 'Зал №${row['hall_id']}'} · ${_screeningTime(row['starts_at'])} – ${_screeningTime(row['ends_at'])}"
                                      : row.entries
                                            .where(
                                              (e) =>
                                                  e.key != _sortColumn &&
                                                  e.value != null,
                                            )
                                            .map((e) => '${e.key}: ${e.value}')
                                            .join(' · '),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Предыдущая страница',
                            onPressed: _page > 1
                                ? () => _go({'page': '${_page - 1}'})
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text('Страница $_page · записей: ${page.total}'),
                          IconButton(
                            tooltip: 'Следующая страница',
                            onPressed: page.hasNext
                                ? () => _go({'page': '${_page + 1}'})
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ScreeningForm extends StatefulWidget {
  const _ScreeningForm(this.repository, {this.row});
  final CatalogRow? row;
  final SupabaseCatalogRepository repository;

  @override
  State<_ScreeningForm> createState() => _ScreeningFormState();
}

class _ScreeningFormState extends State<_ScreeningForm> {
  final _key = GlobalKey<FormState>();
  late final _start = TextEditingController(
    text: widget.row?['starts_at'] as String?,
  );
  late final _end = TextEditingController(
    text: widget.row?['ends_at'] as String?,
  );
  late final _options = Future.wait([
    _readOptions(CatalogTable.movies, 'title'),
    _readOptions(CatalogTable.halls, 'name'),
  ]);
  late int? _movie = widget.row?['movie_id'] as int?;
  late int? _hall = widget.row?['hall_id'] as int?;
  bool _saving = false;
  String? _error;

  Future<List<CatalogRow>> _readOptions(
    CatalogTable table,
    String label,
  ) async {
    final rows = <CatalogRow>[];
    for (var page = 1; ; page++) {
      final result = await widget.repository.list(
        table,
        page: page,
        size: 100,
        select: 'id,$label',
        order: 'id.asc',
      );
      rows.addAll(result.items);
      if (!result.hasNext) return rows;
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final values = <String, dynamic>{
        'movie_id': _movie,
        'hall_id': _hall,
        'starts_at': DateTime.parse(
          _start.text.trim(),
        ).toUtc().toIso8601String(),
        'ends_at': DateTime.parse(_end.text.trim()).toUtc().toIso8601String(),
      };
      await widget.repository.saveScreening(widget.row?['id'] as int?, values);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Новый сеанс'),
    content: SizedBox(
      width: 440,
      child: FutureBuilder(
        future: _options,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Text('${snapshot.error}');
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Form(
            key: _key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _select(
                    snapshot.data![0],
                    'title',
                    'Фильм',
                    (value) => _movie = value,
                  ),
                  _select(
                    snapshot.data![1],
                    'name',
                    'Зал',
                    (value) => _hall = value,
                  ),
                  TextFormField(
                    controller: _start,
                    decoration: const InputDecoration(
                      labelText: 'Начало (ГГГГ-ММ-ДД ЧЧ:ММ)',
                    ),
                    validator: (v) => DateTime.tryParse(v?.trim() ?? '') == null
                        ? 'Введите дату и время'
                        : null,
                  ),
                  TextFormField(
                    controller: _end,
                    decoration: const InputDecoration(
                      labelText: 'Окончание (ГГГГ-ММ-ДД ЧЧ:ММ)',
                    ),
                    validator: (v) {
                      final end = DateTime.tryParse(v?.trim() ?? '');
                      final start = DateTime.tryParse(_start.text.trim());
                      if (end == null) return 'Введите дату и время';
                      return start != null && !end.isAfter(start)
                          ? 'Окончание должно быть позже начала'
                          : null;
                    },
                  ),
                  if (_error != null) Text(_error!),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Сохранить'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Закрыть'),
      ),
    ],
  );

  Widget _select(
    List<CatalogRow> rows,
    String key,
    String label,
    ValueChanged<int?> onChanged,
  ) => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: label == 'Зал' ? _hall : _movie,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final row in rows)
        DropdownMenuItem(
          value: row['id'] as int,
          child: Text('${row[key]}', overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: _saving ? null : onChanged,
    validator: (value) => value == null ? 'Выберите значение' : null,
  );
}

typedef _Field = ({String key, String label, int min, int max, bool numeric});

class _RecordForm extends StatefulWidget {
  const _RecordForm({
    required this.session,
    required this.table,
    this.row,
    this.keyValues,
  });
  final SupabaseSession session;
  final CatalogTable table;
  final CatalogRow? row;
  final Map<String, Object>? keyValues;

  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _form = GlobalKey<FormState>();
  late final _fields = _schema(widget.table);
  late final _controllers = {
    for (final field in _fields)
      field.key: TextEditingController(
        text: widget.row?[field.key]?.toString(),
      ),
  };
  Set<int> _selectedLinks(String relation, String key) => {
    for (final item in widget.row?[relation] as List? ?? const [])
      (item as Map)[key] as int,
  };
  late final _directors = _selectedLinks('movie_directors', 'director_id');
  late final _genres = _selectedLinks('movie_genres', 'genre_id');
  late final _directorOptions = _options(CatalogTable.directors, 'name');
  late final _genreOptions = _options(CatalogTable.genres, 'name');
  String? _error;
  Map<String, String> _fieldErrors = {};
  bool _saving = false;

  _Field _text(String key, String label, int min, int max) =>
      (key: key, label: label, min: min, max: max, numeric: false);

  _Field _number(String key, String label, int min, int max) =>
      (key: key, label: label, min: min, max: max, numeric: true);

  List<_Field> _schema(CatalogTable table) => switch (table) {
    CatalogTable.movies => [
      _text('title', 'Название', 2, 200),
      _number('studio_id', 'Номер студии', 1, 2147483647),
      _number('year', 'Год', 1888, 2100),
      _number('duration_minutes', 'Длительность, мин.', 1, 1440),
      _number('rating', 'Рейтинг', 0, 10),
      _text('description', 'Описание', 10, 1000),
    ],
    CatalogTable.directors => [
      _text('name', 'Имя', 2, 120),
      _text('country', 'Страна', 2, 80),
      _number('birth_year', 'Год рождения', 1800, 2100),
    ],
    CatalogTable.genres => [_text('name', 'Название', 2, 80)],
    CatalogTable.studios => [_text('name', 'Название', 2, 120)],
    CatalogTable.halls => [
      _text('name', 'Название', 2, 100),
      _number('capacity', 'Вместимость', 1, 10000),
    ],
    CatalogTable.profiles => [_text('biography', 'О себе', 0, 1000)],
    CatalogTable.watchlist => [
      if (widget.row == null)
        _number('movie_id', 'Номер фильма', 1, 2147483647),
      _text('note', 'Заметка', 0, 300),
    ],
    CatalogTable.members => [
      _text('name', 'Имя', 2, 120),
      if (widget.row == null) ...[
        _text('email', 'Электронная почта', 3, 254),
        _text('password', 'Временный пароль', 8, 128),
      ] else
        _text('role', 'Роль', 3, 20),
    ],
    CatalogTable.screenings => [],
  };

  late final _relations = <String, Future<List<CatalogRow>>>{
    if (widget.table == CatalogTable.movies)
      'studio_id': _options(CatalogTable.studios, 'name'),
    if (widget.table == CatalogTable.watchlist && widget.row == null)
      'movie_id': _options(CatalogTable.movies, 'title'),
  };

  Future<List<CatalogRow>> _options(CatalogTable table, String label) async {
    final rows = <CatalogRow>[];
    for (var page = 1; ; page++) {
      final result = await widget.session.repository.list(
        table,
        page: page,
        size: 100,
        select: 'id,$label',
        order: 'id.asc',
      );
      rows.addAll(result.items);
      if (!result.hasNext) return rows;
    }
  }

  Widget _relationField(_Field field) => FutureBuilder(
    future: _relations[field.key],
    builder: (context, snapshot) {
      final rows = snapshot.data ?? const <CatalogRow>[];
      final stored = int.tryParse(_controllers[field.key]!.text);
      return DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: rows.any((row) => row['id'] == stored) ? stored : null,
        decoration: InputDecoration(
          labelText: field.key == 'studio_id' ? 'Студия' : 'Фильм',
          helperText: snapshot.hasError
              ? '${snapshot.error}'
              : snapshot.hasData
              ? null
              : 'Загрузка списка…',
        ),
        items: [
          for (final row in rows)
            DropdownMenuItem(
              value: row['id'] as int,
              child: Text(
                '${row['name'] ?? row['title']}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _saving
            ? null
            : (value) =>
                  _controllers[field.key]!.text = value?.toString() ?? '',
        validator: (value) => value == null ? 'Выберите значение' : null,
      );
    },
  );

  Widget _multiSelect(
    String label,
    Future<List<CatalogRow>> options,
    Set<int> selected,
  ) => FormField<Set<int>>(
    initialValue: Set.of(selected),
    validator: (_) =>
        _fieldErrors[label == 'Жанры' ? 'genres' : 'directors'] ??
        (selected.isEmpty ? 'Выберите хотя бы один вариант' : null),
    builder: (field) => InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: field.errorText),
      child: FutureBuilder(
        future: options,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Text('${snapshot.error}');
          if (!snapshot.hasData) return const LinearProgressIndicator();
          return Wrap(
            spacing: 6,
            children: [
              for (final row in snapshot.data!)
                FilterChip(
                  label: Text('${row['name']}'),
                  selected: selected.contains(row['id']),
                  onSelected: _saving
                      ? null
                      : (checked) {
                          final id = row['id'] as int;
                          if (checked) {
                            selected.add(id);
                          } else {
                            selected.remove(id);
                          }
                          field.didChange(Set.of(selected));
                        },
                ),
            ],
          );
        },
      ),
    ),
  );

  num? _parse(_Field field, String value) => field.key == 'rating'
      ? double.tryParse(value.replaceAll(',', '.'))
      : int.tryParse(value);

  String? _validate(_Field field, String? raw) {
    if (_fieldErrors.containsKey(field.key)) return _fieldErrors[field.key];
    final value = raw?.trim() ?? '';
    if (field.numeric) {
      final number = _parse(field, value);
      return number == null ||
              !number.isFinite ||
              number < field.min ||
              number > field.max
          ? 'Введите число от ${field.min} до ${field.max}'
          : null;
    }
    if (field.key == 'role' &&
        !const {'viewer', 'editor', 'admin'}.contains(value)) {
      return 'Укажите viewer, editor или admin';
    }
    return value.length < field.min || value.length > field.max
        ? 'Допустимая длина: ${field.min}–${field.max}'
        : null;
  }

  Future<void> _save() async {
    if (_saving) return;
    _fieldErrors = {};
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final values = <String, dynamic>{
      for (final field in _fields)
        field.key: field.numeric
            ? _parse(field, _controllers[field.key]!.text.trim())
            : _controllers[field.key]!.text.trim(),
    };
    try {
      final key = widget.keyValues;
      if (widget.table == CatalogTable.members && key == null) {
        await widget.session.manageAccount({'action': 'create', ...values});
      } else if (widget.table == CatalogTable.movies) {
        await widget.session.repository.saveMovie(
          id: key?['id'] as int?,
          fields: values,
          directors: _directors,
          genres: _genres,
        );
      } else if (key == null) {
        if (widget.table == CatalogTable.profiles ||
            widget.table == CatalogTable.watchlist) {
          values['member_id'] = widget.session.memberId;
        }
        await widget.session.repository.create(widget.table, values);
      } else {
        await widget.session.repository.update(widget.table, key, values);
      }
      if (mounted) Navigator.pop(context, true);
    } on ValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = error.errors;
        _error = error.message;
      });
      _form.currentState!.validate();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.row == null ? 'Новая запись' : 'Редактирование'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in _fields)
                if (_relations.containsKey(field.key))
                  _relationField(field)
                else
                  TextFormField(
                    controller: _controllers[field.key],
                    obscureText: field.key == 'password',
                    decoration: InputDecoration(labelText: field.label),
                    keyboardType: field.numeric
                        ? TextInputType.number
                        : TextInputType.text,
                    validator: (value) => _validate(field, value),
                  ),
              if (widget.table == CatalogTable.movies) ...[
                _multiSelect('Режиссёры', _directorOptions, _directors),
                _multiSelect('Жанры', _genreOptions, _genres),
              ],
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Сохранить'),
      ),
    ],
  );
}

class _CatalogFilters extends StatefulWidget {
  const _CatalogFilters(this.initial, {required this.directors});
  final bool directors;
  final Map<String, String> initial;
  @override
  State<_CatalogFilters> createState() => _CatalogFiltersState();
}

class _CatalogFiltersState extends State<_CatalogFilters> {
  Map<String, String> get _labels => widget.directors
      ? const {
          'country': 'Страна',
          'birthYear': 'Год рождения',
          'film': 'Номер фильма',
        }
      : const {
          'year': 'Год выпуска',
          'studio': 'Номер студии',
          'rating': 'Минимальный рейтинг',
        };
  late final _controllers = {
    for (final key in _labels.keys)
      key: TextEditingController(text: widget.initial[key]),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Фильтры'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in _labels.entries)
              TextField(
                controller: _controllers[entry.key],
                keyboardType: entry.key == 'country'
                    ? TextInputType.text
                    : const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: entry.value),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () =>
            Navigator.pop(context, {for (final key in _labels.keys) key: ''}),
        child: const Text('Сбросить'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, {
          for (final key in _labels.keys)
            key: _controllers[key]!.text.trim().replaceAll(',', '.'),
        }),
        child: const Text('Применить'),
      ),
    ],
  );
}
