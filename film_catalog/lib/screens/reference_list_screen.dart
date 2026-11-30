import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/validators.dart';
import '../models/reference_entities.dart';
import '../state/movie_list_notifier.dart';
import '../state/reference_data_notifier.dart';

class ReferenceListScreen extends StatelessWidget {
  const ReferenceListScreen({required this.type, super.key});
  final String type;

  String get title => switch (type) {
    'genres' => 'Жанры',
    'studios' => 'Студии',
    _ => 'Зрители',
  };

  @override
  Widget build(BuildContext context) {
    final data = context.watch<ReferenceDataNotifier>();
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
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
              if (type == 'genres')
                ...data.genres
                    .where((item) => !item.isDeleted)
                    .map(
                      (genre) => _row(
                        context,
                        genre.name,
                        genre.description,
                        () => _openGenreEditor(context, genre),
                        () => data.deleteGenre(genre),
                      ),
                    ),
              if (type == 'studios')
                ...data.studios
                    .where((item) => !item.isDeleted)
                    .map(
                      (studio) => _row(
                        context,
                        studio.name,
                        '${studio.country} · ${studio.website}',
                        () => _openStudioEditor(context, studio),
                        () => _deleteStudio(context, studio),
                      ),
                    ),
              if (type == 'viewers')
                ...data.viewers
                    .where((item) => !item.isDeleted)
                    .map(
                      (viewer) => _row(
                        context,
                        viewer.name,
                        '${viewer.email} · билет ${viewer.card.number}',
                        () => context.go('/viewers/${viewer.id}'),
                        () => data.deleteViewer(viewer),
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
    Future<void> Function() delete,
  ) => Card(
    child: ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Wrap(
        children: [
          IconButton(
            tooltip: 'Изменить',
            onPressed: edit,
            icon: const Icon(Icons.edit),
          ),
          IconButton(
            tooltip: 'Удалить',
            onPressed: () async {
              await delete();
            },
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    ),
  );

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
    if (type == 'viewers') {
      context.go('/viewers/0');
      return;
    }
    if (type == 'genres') {
      await _openGenreEditor(context, null);
    } else {
      await _openStudioEditor(context, null);
    }
  }

  Future<void> _openGenreEditor(BuildContext context, Genre? value) async {
    final name = TextEditingController(text: value?.name ?? '');
    final description = TextEditingController(text: value?.description ?? '');
    final key = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(value == null ? 'Новый жанр' : 'Изменить жанр'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Название'),
                validator: V.combine([V.required(), V.length(min: 2, max: 80)]),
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
            onPressed: () {
              if (!key.currentState!.validate()) return;
              context.read<ReferenceDataNotifier>().saveGenre(
                Genre(
                  id: value?.id ?? 0,
                  name: name.text.trim(),
                  description: description.text.trim(),
                  deletedAt: value?.deletedAt,
                ),
              );
              Navigator.pop(context);
            },
            child: const Text('Сохранить'),
          ),
        ],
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
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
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
            onPressed: () {
              if (!key.currentState!.validate()) return;
              context.read<ReferenceDataNotifier>().saveStudio(
                Studio(
                  id: value?.id ?? 0,
                  name: name.text.trim(),
                  country: country.text.trim(),
                  website: website.text.trim(),
                  deletedAt: value?.deletedAt,
                ),
              );
              Navigator.pop(context);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    name.dispose();
    country.dispose();
    website.dispose();
  }
}
