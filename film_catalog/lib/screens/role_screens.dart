import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_exceptions.dart';
import '../models/app_user.dart';
import '../state/auth_notifier.dart';

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});
  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _rows = null;
      _error = null;
    });
    try {
      final response = await guard(() => context.read<Dio>().get('/loans'));
      if (mounted) {
        setState(
          () => _rows = (response.data as List)
              .map((item) => (item as Map).cast<String, dynamic>())
              .toList(),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _change(int id, String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await guard(() => context.read<Dio>().post('/loans/$id/$action'));
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issue() async {
    final users = await guard(() => context.read<Dio>().get('/users'));
    // User management is admin only. Librarians can issue using the viewer id.
    if (!mounted) return;
    final available = (users.data as List).cast<Map>();
    final movie = TextEditingController();
    var selected = available.isEmpty ? null : available.first['id'] as int;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Выдать фильм'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: movie,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'ID фильма'),
              ),
              DropdownButton<int>(
                value: selected,
                items: [
                  for (final user in available)
                    DropdownMenuItem(
                      value: user['id'] as int,
                      child: Text('${user['name']}'),
                    ),
                ],
                onChanged: (value) => update(() => selected = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: selected == null
                  ? null
                  : () async {
                      try {
                        await guard(
                          () => context.read<Dio>().post(
                            '/loans',
                            data: {
                              'movieId': int.tryParse(movie.text),
                              'userId': selected,
                            },
                          ),
                        );
                        if (context.mounted) Navigator.pop(context);
                        await _load();
                      } on ApiException catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(error.message)),
                          );
                        }
                      }
                    },
              child: const Text('Оформить'),
            ),
          ],
        ),
      ),
    );
    movie.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthNotifier>();
    return Scaffold(
      appBar: AppBar(
        title: Text(auth.canManageCatalog ? 'Выдачи фильмов' : 'Мои выдачи'),
        actions: [
          if (auth.canManageCatalog)
            IconButton(
              onPressed: _issue,
              icon: const Icon(Icons.add),
              tooltip: 'Оформить выдачу',
            ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('Повторить'),
                  ),
                ],
              ),
            )
          : _rows == null
          ? const Center(child: CircularProgressIndicator())
          : _rows!.isEmpty
          ? const Center(child: Text('Выдач пока нет'))
          : ListView(
              children: [
                for (final row in _rows!)
                  Card(
                    child: ListTile(
                      title: Text(
                        'Фильм №${row['movieId']} · зритель №${row['userId']}',
                      ),
                      subtitle: Text(
                        row['closedAt'] == null
                            ? 'Вернуть до ${row['dueAt']}'
                            : 'Выдача закрыта',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (row['closedAt'] == null && row['renewed'] != true)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _change(row['id'] as int, 'renew'),
                              child: const Text('Продлить'),
                            ),
                          if (row['closedAt'] == null && auth.canManageCatalog)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _change(row['id'] as int, 'close'),
                              child: const Text('Закрыть'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Map<String, dynamic>>? _users;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await guard(() => context.read<Dio>().get('/users'));
      if (mounted) {
        setState(
          () => _users = (response.data as List)
              .map((item) => (item as Map).cast<String, dynamic>())
              .toList(),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _setRole(int id, Role role) async {
    try {
      await guard(
        () => context.read<Dio>().put('/users/$id', data: {'role': role.name}),
      );
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Пользователи и роли')),
    body: _error != null
        ? Center(child: Text(_error!))
        : _users == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            children: [
              for (final user in _users!)
                ListTile(
                  title: Text('${user['name']} (${user['username']})'),
                  trailing: DropdownButton<Role>(
                    value: Role.values.byName(user['role'] as String),
                    items: [
                      for (final role in Role.values)
                        DropdownMenuItem(value: role, child: Text(role.label)),
                    ],
                    onChanged: (value) {
                      if (value != null) _setRole(user['id'] as int, value);
                    },
                  ),
                ),
            ],
          ),
  );
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await guard(() => context.read<Dio>().get('/stats'));
      if (mounted) {
        setState(() => _data = (response.data as Map).cast<String, dynamic>());
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Статистика')),
    body: _error != null
        ? Center(child: Text(_error!))
        : _data == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            children: [
              for (final entry in _data!.entries)
                ListTile(
                  title: Text(entry.key),
                  trailing: Text('${entry.value}'),
                ),
            ],
          ),
  );
}
