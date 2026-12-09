import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/validators.dart';
import '../core/api_exceptions.dart';
import '../state/auth_notifier.dart';
import '../models/reference_entities.dart';
import '../state/movie_list_notifier.dart';
import '../state/reference_data_notifier.dart';

class ReferenceListScreen extends StatefulWidget {
  const ReferenceListScreen({required this.type, super.key});
  final String type;

  @override
  State<ReferenceListScreen> createState() => _ReferenceListScreenState();
}

class _ReferenceListScreenState extends State<ReferenceListScreen> {
  bool _showDeleted = false;
  final Set<int> _selected = {};

  String get title => switch (widget.type) {
    'genres' => 'Жанры',
    'studios' => 'Студии',
    _ => 'Зрители',
  };

  @override
  Widget build(BuildContext context) {
    final data = context.watch<ReferenceDataNotifier>();
    if (data.loading && data.genres.isEmpty && data.studios.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data.error != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(data.error!),
              FilledButton(
                onPressed: () => data.load(force: true),
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (context.watch<AuthNotifier>().canPurge)
            IconButton(
              tooltip: _showDeleted ? 'Скрыть удалённые' : 'Показать удалённые',
              onPressed: () => setState(() => _showDeleted = !_showDeleted),
              icon: Icon(
                _showDeleted ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          IconButton(
            tooltip: 'Добавить',
            onPressed: () => _openEditor(context),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (_selected.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => _deleteSelected(context),
                  icon: const Icon(Icons.delete_sweep),
                  label: Text('Удалить выбранные (${_selected.length})'),
                ),
              if (widget.type == 'genres')
                ...data.genres
                    .where((item) => _showDeleted || !item.isDeleted)
                    .map(
                      (genre) => _row(
                        context,
                        genre.name,
                        genre.description,
                        () => _openGenreEditor(context, genre),
                        () => data.deleteGenre(genre),
                        id: genre.id,
                        deleted: genre.isDeleted,
                      ),
                    ),
              if (widget.type == 'studios')
                ...data.studios
                    .where((item) => _showDeleted || !item.isDeleted)
                    .map(
                      (studio) => _row(
                        context,
                        studio.name,
                        '${studio.country} · ${studio.website}',
                        () => _openStudioEditor(context, studio),
                        () => _deleteStudio(context, studio),
                        id: studio.id,
                        deleted: studio.isDeleted,
                      ),
                    ),
              if (widget.type == 'viewers')
                ...data.viewers
                    .where((item) => _showDeleted || !item.isDeleted)
                    .map(
                      (viewer) => _row(
                        context,
                        viewer.name,
                        '${viewer.email} · билет ${viewer.card.number}',
                        () => context.go('/viewers/${viewer.id}'),
                        () => data.deleteViewer(viewer),
                        id: viewer.id,
                        deleted: viewer.isDeleted,
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String title,
    String subtitle,
    VoidCallback edit,
    Future<void> Function() delete, {
    required int id,
    required bool deleted,
  }) => Card(
    child: ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Wrap(
        children: [
          if (!deleted)
            Checkbox(
              value: _selected.contains(id),
              onChanged: (_) => setState(
                () => _selected.contains(id)
                    ? _selected.remove(id)
                    : _selected.add(id),
              ),
            ),
          IconButton(
            tooltip: 'Изменить',
            onPressed: edit,
            icon: const Icon(Icons.edit),
          ),
          if (!deleted || context.watch<AuthNotifier>().canPurge)
            IconButton(
              tooltip: deleted ? 'Восстановить' : 'Удалить',
              onPressed: () async {
                try {
                  if (deleted) {
                    await context.read<ReferenceDataNotifier>().restore(
                      widget.type,
                      id,
                    );
                  } else {
                    await delete();
                  }
                } on ApiException catch (error) {
                  if (context.mounted) _showError(context, error.message);
                }
              },
              icon: Icon(deleted ? Icons.restore : Icons.delete_outline),
            ),
          if (context.watch<AuthNotifier>().canPurge)
            IconButton(
              tooltip: 'Удалить навсегда',
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Удалить запись навсегда?'),
                    content: Text(
                      '«$title» будет удалена без возможности восстановления.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Отмена'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Удалить'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  await context.read<ReferenceDataNotifier>().hardDelete(
                    widget.type,
                    id,
                  );
                } on ApiException catch (error) {
                  if (context.mounted) _showError(context, error.message);
                }
              },
              icon: const Icon(Icons.delete_forever),
            ),
        ],
      ),
    ),
  );

  void _showError(BuildContext context, String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _deleteSelected(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить выбранные записи?'),
        content: Text('Будет скрыто записей: ${_selected.length}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<ReferenceDataNotifier>().deleteMany(
        widget.type,
        _selected.toList(),
      );
      if (mounted) setState(_selected.clear);
    } on ApiException catch (error) {
      if (context.mounted) _showError(context, error.message);
    }
  }

  Future<void> _deleteStudio(BuildContext context, Studio studio) async {
    final linked = context
        .read<MovieListNotifier>()
        .result
        .items
        .where(
          (movie) => movie.studioId == studio.id || movie.studio == studio.name,
        )
        .length;
    final error = await context.read<ReferenceDataNotifier>().deleteStudio(
      studio,
      linked,
    );
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _openEditor(BuildContext context) async {
    if (widget.type == 'viewers') {
      context.go('/viewers/0');
      return;
    }
    if (widget.type == 'genres') {
      await _openGenreEditor(context, null);
    } else {
      await _openStudioEditor(context, null);
    }
  }

  Future<void> _openGenreEditor(BuildContext context, Genre? value) async {
    final name = TextEditingController(text: value?.name ?? '');
    final description = TextEditingController(text: value?.description ?? '');
    final key = GlobalKey<FormState>();
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(value == null ? 'Новый жанр' : 'Изменить жанр'),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Название'),
                  validator: V.combine([
                    V.required(),
                    V.length(min: 2, max: 80),
                  ]),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: description,
                  decoration: const InputDecoration(labelText: 'Описание'),
                  validator: V.required(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!key.currentState!.validate()) return;
                      update(() => saving = true);
                      try {
                        await context.read<ReferenceDataNotifier>().saveGenre(
                          Genre(
                            id: value?.id ?? 0,
                            name: name.text.trim(),
                            description: description.text.trim(),
                            deletedAt: value?.deletedAt,
                          ),
                        );
                        if (context.mounted) Navigator.pop(context);
                      } on ApiException catch (error) {
                        if (context.mounted) _showError(context, error.message);
                      } finally {
                        if (context.mounted) update(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Сохранение…' : 'Сохранить'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
  }

  Future<void> _openStudioEditor(BuildContext context, Studio? value) async {
    final name = TextEditingController(text: value?.name ?? '');
    final country = TextEditingController(text: value?.country ?? '');
    final website = TextEditingController(text: value?.website ?? '');
    final key = GlobalKey<FormState>();
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(value == null ? 'Новая студия' : 'Изменить студию'),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Название'),
                  validator: V.combine([
                    V.required(),
                    V.length(min: 2, max: 120),
                  ]),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: country,
                  decoration: const InputDecoration(labelText: 'Страна'),
                  validator: V.required(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: website,
                  decoration: const InputDecoration(labelText: 'Сайт'),
                  validator: V.required(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!key.currentState!.validate()) return;
                      update(() => saving = true);
                      try {
                        await context.read<ReferenceDataNotifier>().saveStudio(
                          Studio(
                            id: value?.id ?? 0,
                            name: name.text.trim(),
                            country: country.text.trim(),
                            website: website.text.trim(),
                            deletedAt: value?.deletedAt,
                          ),
                        );
                        if (context.mounted) Navigator.pop(context);
                      } on ApiException catch (error) {
                        if (context.mounted) _showError(context, error.message);
                      } finally {
                        if (context.mounted) update(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Сохранение…' : 'Сохранить'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    country.dispose();
    website.dispose();
  }
}
