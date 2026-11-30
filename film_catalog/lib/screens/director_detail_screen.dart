import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/validators.dart';
import '../models/director.dart';
import '../state/director_list_notifier.dart';

class DirectorDetailScreen extends StatefulWidget {
  const DirectorDetailScreen({required this.id, super.key});
  final int id;
  @override
  State<DirectorDetailScreen> createState() => _DirectorDetailScreenState();
}

class _DirectorDetailScreenState extends State<DirectorDetailScreen> {
  Director? _director;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _country = TextEditingController();
  final _birthYear = TextEditingController();
  final _bio = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final director = widget.id == 0
        ? null
        : await context.read<DirectorListNotifier>().findById(widget.id);
    if (!mounted) return;
    _director = director;
    if (director != null) {
      _name.text = director.name;
      _country.text = director.country;
      _birthYear.text = '${director.birthYear}';
      _bio.text = director.bio;
    } else {
      _birthYear.text = '1970';
    }
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final notifier = context.read<DirectorListNotifier>();
    await notifier.save(
      Director(
        id: _director?.id ?? 0,
        name: _name.text.trim(),
        country: _country.text.trim(),
        birthYear: int.parse(_birthYear.text),
        bio: _bio.text.trim(),
        deletedAt: _director?.deletedAt,
      ),
    );
    if (mounted) context.go('/directors');
  }

  Future<void> _hardDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить навсегда?'),
        content: Text('Запись «${_director?.name}» будет удалена.'),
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
      final notifier = context.read<DirectorListNotifier>();
      await notifier.hardDelete(_director!.id);
      if (mounted) context.go('/directors');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.id == 0 ? 'Новый режиссёр' : 'Карточка режиссёра'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: () {
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Имя и фамилия',
                      ),
                      validator: V.combine([
                        V.required('Введите имя'),
                        V.length(min: 2, max: 120),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _country,
                      decoration: const InputDecoration(labelText: 'Страна'),
                      validator: V.combine([
                        V.required('Введите страну'),
                        V.length(min: 2, max: 80),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _birthYear,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Год рождения',
                      ),
                      validator: V.integer(min: 1880, max: 2100),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _bio,
                      minLines: 4,
                      maxLines: 7,
                      decoration: const InputDecoration(labelText: 'Биография'),
                      validator: V.combine([
                        V.required('Добавьте биографию'),
                        V.length(min: 10, max: 1000),
                      ]),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save),
                      label: Text(_saving ? 'Сохранение…' : 'Сохранить'),
                    ),
                    if (_director != null) ...[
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
    _name.dispose();
    _country.dispose();
    _birthYear.dispose();
    _bio.dispose();
    super.dispose();
  }
}
