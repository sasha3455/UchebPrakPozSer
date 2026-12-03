import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/validators.dart';
import '../core/api_exceptions.dart';
import '../models/reference_entities.dart';
import '../state/reference_data_notifier.dart';

class ViewerDetailScreen extends StatefulWidget {
  const ViewerDetailScreen({required this.id, super.key});
  final int id;
  @override
  State<ViewerDetailScreen> createState() => _ViewerDetailScreenState();
}

class _ViewerDetailScreenState extends State<ViewerDetailScreen> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _card = TextEditingController();
  final _issued = TextEditingController();
  final _expires = TextEditingController();
  Viewer? _viewer;
  bool _loading = true;
  String? _loadError;
  bool _dirty = false;
  bool _saving = false;
  Map<String, String> _serverErrors = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final refs = context.read<ReferenceDataNotifier>();
    await refs.load();
    if (!mounted) return;
    if (refs.error != null) {
      setState(() {
        _loading = false;
        _loadError = refs.error;
      });
      return;
    }
    _viewer = refs.viewers.where((item) => item.id == widget.id).firstOrNull;
    final value = _viewer;
    if (value != null) {
      _name.text = value.name;
      _email.text = value.email;
      _phone.text = value.phone;
      _card.text = value.card.number;
      _issued.text = _date(value.card.issuedAt);
      _expires.text = _date(value.card.expiresAt);
    } else {
      _issued.text = '2026-01-01';
      _expires.text = '2028-01-01';
    }
    setState(() => _loading = false);
  }

  String _date(DateTime date) => date.toIso8601String().substring(0, 10);

  Future<void> _save() async {
    if (_saving) return;
    _serverErrors = {};
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final notifier = context.read<ReferenceDataNotifier>();
    try {
      final error = await notifier.saveViewer(
        Viewer(
          id: _viewer?.id ?? 0,
          name: _name.text.trim(),
          email: _email.text.trim(),
          phone: _phone.text.trim(),
          card: ViewerCard(
            number: _card.text.trim(),
            issuedAt: DateTime.parse(_issued.text),
            expiresAt: DateTime.parse(_expires.text),
          ),
          deletedAt: _viewer?.deletedAt,
        ),
      );
      if (error != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error)));
        return;
      }
      if (mounted) context.go('/viewers');
    } on ValidationException catch (error) {
      if (!mounted) return;
      setState(() => _serverErrors = error.errors);
      _key.currentState!.validate();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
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
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.id == 0 ? 'Новый зритель' : 'Карточка зрителя'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _key,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onChanged: () {
                  if (!_dirty) setState(() => _dirty = true);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Имя'),
                      validator: V.combine([
                        V.required(),
                        V.length(min: 2, max: 120),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (value) =>
                          _serverErrors['email'] ?? V.email()(value),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phone,
                      decoration: const InputDecoration(labelText: 'Телефон'),
                      validator: V.combine([
                        V.required(),
                        V.length(min: 5, max: 30),
                      ]),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Читательский билет',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _card,
                      decoration: const InputDecoration(
                        labelText: 'Номер билета',
                      ),
                      validator: (value) =>
                          _serverErrors['card'] ??
                          V.combine([V.required(), V.length(min: 3, max: 30)])(
                            value,
                          ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _issued,
                      decoration: const InputDecoration(
                        labelText: 'Дата выдачи YYYY-MM-DD',
                      ),
                      validator: _dateValidator,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _expires,
                      decoration: const InputDecoration(
                        labelText: 'Дата окончания YYYY-MM-DD',
                      ),
                      validator: _dateValidator,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save),
                      label: Text(_saving ? 'Сохранение…' : 'Сохранить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _dateValidator(String? value) =>
      DateTime.tryParse(value ?? '') == null ? 'Введите дату' : null;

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
    _email.dispose();
    _phone.dispose();
    _card.dispose();
    _issued.dispose();
    _expires.dispose();
    super.dispose();
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
