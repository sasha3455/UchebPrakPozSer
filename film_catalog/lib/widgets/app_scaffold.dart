import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/breakpoints.dart';
import '../state/auth_notifier.dart';
import '../models/app_user.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  static const _destinations = [
    (
      icon: Icons.movie_outlined,
      selected: Icons.movie,
      label: 'Фильмы',
      path: '/movies',
    ),
    (
      icon: Icons.videocam_outlined,
      selected: Icons.videocam,
      label: 'Режиссёры',
      path: '/directors',
    ),
    (
      icon: Icons.category_outlined,
      selected: Icons.category,
      label: 'Жанры',
      path: '/genres',
    ),
    (
      icon: Icons.business_outlined,
      selected: Icons.business,
      label: 'Студии',
      path: '/studios',
    ),
    (
      icon: Icons.people_outline,
      selected: Icons.people,
      label: 'Зрители',
      path: '/viewers',
    ),
    (
      icon: Icons.history,
      selected: Icons.history,
      label: 'Выдачи',
      path: '/loans',
    ),
    (
      icon: Icons.history,
      selected: Icons.history,
      label: 'Мои выдачи',
      path: '/my-loans',
    ),
    (
      icon: Icons.manage_accounts_outlined,
      selected: Icons.manage_accounts,
      label: 'Пользователи',
      path: '/users',
    ),
    (
      icon: Icons.bar_chart_outlined,
      selected: Icons.bar_chart,
      label: 'Статистика',
      path: '/stats',
    ),
  ];

  List<({IconData icon, IconData selected, String label, String path})>
  _visible(AuthNotifier auth) => _destinations.where((item) {
    if (item.path == '/genres' ||
        item.path == '/studios' ||
        item.path == '/viewers') {
      return auth.canManageCatalog;
    }
    if (item.path == '/users' || item.path == '/stats') {
      return auth.canManageUsers;
    }
    if (item.path == '/my-loans') return auth.user?.role == Role.reader;
    if (item.path == '/loans') return auth.user?.role == Role.librarian;
    return true;
  }).toList();

  int _selectedIndex(
    List<({IconData icon, IconData selected, String label, String path})>
    destinations,
  ) {
    final index = destinations.indexWhere(
      (item) => location.startsWith(item.path),
    );
    return index < 0 ? 0 : index;
  }

  void _navigate(BuildContext context, String path) => context.go(path);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthNotifier>();
    final destinations = _visible(auth);
    final size = screenSizeOf(context);
    if (size == ScreenSize.compact) {
      return Scaffold(
        appBar: AppBar(
          title: Text(auth.user?.name ?? 'Каталог'),
          actions: [
            if (auth.isAuthenticated)
              IconButton(
                onPressed: () => auth.logout(),
                icon: const Icon(Icons.logout),
                tooltip: 'Выйти',
              ),
          ],
        ),
        drawer: Drawer(
          child: ListView(
            children: [
              for (final item in destinations)
                ListTile(
                  leading: Icon(item.icon),
                  title: Text(item.label),
                  onTap: () {
                    Navigator.pop(context);
                    _navigate(context, item.path);
                  },
                ),
            ],
          ),
        ),
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex(destinations.take(3).toList()),
          onDestinationSelected: (index) =>
              _navigate(context, destinations[index].path),
          destinations: [
            for (final d in destinations.take(3))
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selected),
                label: d.label,
              ),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            scrollable: true,
            selectedIndex: _selectedIndex(destinations),
            onDestinationSelected: (index) =>
                _navigate(context, destinations[index].path),
            extended: size == ScreenSize.expanded,
            labelType: size == ScreenSize.expanded
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  Icon(
                    Icons.local_movies,
                    color: Theme.of(context).colorScheme.primary,
                    size: 32,
                  ),
                  Text(auth.user?.name ?? ''),
                  Text(auth.user?.role.label ?? ''),
                  if (auth.isAuthenticated)
                    IconButton(
                      onPressed: () => auth.logout(),
                      icon: const Icon(Icons.logout),
                      tooltip: 'Выйти',
                    ),
                ],
              ),
            ),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selected),
                  label: Text(d.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
