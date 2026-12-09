import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../state/auth_notifier.dart';
import '../models/app_user.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthNotifier>();
    return Scaffold(
      appBar: AppBar(title: const Text('Культовое кино')),
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.local_movies,
                    size: 76,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Каталог культовых фильмов',
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    'Здравствуйте, ${auth.user?.name ?? 'гость'} · ${auth.user?.role.label ?? ''}',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Учебный Flutter Web-проект с поиском, фильтрами, сортировкой, URL-навигацией и адаптивными списками.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: () => context.go('/movies'),
                    icon: const Icon(Icons.movie),
                    label: const Text('Открыть каталог фильмов'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/directors'),
                    icon: const Icon(Icons.videocam),
                    label: const Text('Список режиссёров'),
                  ),
                  const SizedBox(height: 12),
                  if (auth.user?.role != Role.admin && auth.isAuthenticated)
                    OutlinedButton.icon(
                      onPressed: () => context.go(
                        auth.user?.role == Role.reader ? '/my-loans' : '/loans',
                      ),
                      icon: const Icon(Icons.history),
                      label: Text(
                        auth.canManageCatalog
                            ? 'Управление выдачами'
                            : 'Мои выдачи',
                      ),
                    ),
                  if (auth.canManageCatalog) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: () => context.go('/movies/0'),
                      child: const Text('Добавить фильм'),
                    ),
                  ],
                  if (auth.canManageUsers) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: () => context.go('/users'),
                      child: const Text('Пользователи и роли'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => context.go('/stats'),
                      child: const Text('Статистика'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
