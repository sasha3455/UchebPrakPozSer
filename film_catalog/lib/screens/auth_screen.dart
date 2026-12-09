import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api_exceptions.dart';
import '../state/auth_notifier.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({required this.register, this.from, super.key});
  final bool register;
  final String? from;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _key = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _errors = {};

  String? _passwordError(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Введите пароль';
    if (!widget.register) return null;
    if (text.length < 8) return 'Минимум 8 символов';
    if (!RegExp(r'\d').hasMatch(text)) return 'Добавьте цифру';
    if (!RegExp(r'[^\w\s]').hasMatch(text)) {
      return 'Добавьте специальный символ';
    }
    return _errors['password'];
  }

  Future<void> _submit() async {
    if (_busy || !_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final auth = context.read<AuthNotifier>();
      if (widget.register) {
        await auth.register(
          _username.text.trim(),
          _name.text.trim(),
          _password.text,
        );
        if (mounted) context.go('/login?registered=true');
      } else {
        await auth.login(_username.text.trim(), _password.text);
        if (mounted) {
          context.go(widget.from?.startsWith('/') == true ? widget.from! : '/');
        }
      }
    } on ValidationException catch (error) {
      if (mounted) {
        setState(() {
          _errors = error.errors;
          _error = error.message;
        });
      }
      _key.currentState?.validate();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.register ? 'Регистрация' : 'Вход')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _key,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.register
                      ? 'Создать аккаунт зрителя'
                      : 'Каталог культовых фильмов',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _username,
                  onChanged: (_) => setState(() {
                    _errors.remove('username');
                    _error = null;
                  }),
                  decoration: const InputDecoration(labelText: 'Логин'),
                  validator: (value) =>
                      _errors['username'] ??
                      (value == null || value.trim().length < 3
                          ? 'Минимум 3 символа'
                          : null),
                ),
                if (widget.register) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _name,
                    onChanged: (_) => setState(() {
                      _errors.remove('name');
                      _error = null;
                    }),
                    decoration: const InputDecoration(labelText: 'Имя'),
                    validator: (value) =>
                        _errors['name'] ??
                        (value == null || value.trim().isEmpty
                            ? 'Введите имя'
                            : null),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  onChanged: (_) => setState(() {
                    _errors.remove('password');
                    _error = null;
                  }),
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Пароль'),
                  validator: _passwordError,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (!widget.register &&
                    context.watch<AuthNotifier>().notice != null) ...[
                  const SizedBox(height: 12),
                  Text(context.watch<AuthNotifier>().notice!),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? 'Подождите…'
                        : widget.register
                        ? 'Зарегистрироваться'
                        : 'Войти',
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      context.go(widget.register ? '/login' : '/register'),
                  child: Text(
                    widget.register
                        ? 'Уже есть аккаунт? Войти'
                        : 'Создать аккаунт',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }
}

class ForbiddenScreen extends StatelessWidget {
  const ForbiddenScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Доступ запрещён')),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.block, size: 60),
          const SizedBox(height: 12),
          const Text('У вашей роли нет прав для этой страницы.'),
          TextButton(
            onPressed: () => context.go('/'),
            child: const Text('На главную'),
          ),
        ],
      ),
    ),
  );
}
