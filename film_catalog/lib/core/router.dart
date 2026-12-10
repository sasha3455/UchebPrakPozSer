import 'package:go_router/go_router.dart';

import '../screens/director_detail_screen.dart';
import '../screens/auth_screen.dart';
import '../screens/role_screens.dart';
import '../screens/director_list_screen.dart';
import '../screens/home_screen.dart';
import '../screens/movie_detail_screen.dart';
import '../screens/movie_list_screen.dart';
import '../screens/not_found_screen.dart';
import '../screens/reference_list_screen.dart';
import '../screens/viewer_detail_screen.dart';
import '../widgets/app_scaffold.dart';
import '../state/auth_notifier.dart';
import '../models/app_user.dart';
import 'config.dart';

GoRouter createRouter(AuthNotifier auth) => GoRouter(
  refreshListenable: auth,
  initialLocation: '/',
  redirect: (context, state) {
    if (!useApi) {
      return const {
            '/login',
            '/register',
            '/users',
            '/stats',
            '/loans',
            '/my-loans',
          }.contains(state.uri.path)
          ? '/'
          : null;
    }
    final path = state.uri.path;
    final isPublic = path == '/login' || path == '/register';
    if (!auth.isAuthenticated && !isPublic) {
      return '/login?from=${Uri.encodeComponent(state.uri.toString())}';
    }
    if (auth.isAuthenticated && isPublic) {
      final from = state.uri.queryParameters['from'];
      if (path == '/login' &&
          from != null &&
          from.startsWith('/') &&
          !from.startsWith('/login') &&
          !from.startsWith('/register')) {
        return from;
      }
      return '/';
    }
    if (!auth.isAuthenticated) return null;
    if (path == '/forbidden') return null;
    return canOpenPath(auth.displayRole, path) ? null : '/forbidden';
  },
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) =>
          AuthScreen(register: false, from: state.uri.queryParameters['from']),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const AuthScreen(register: true),
    ),
    GoRoute(
      path: '/forbidden',
      builder: (context, state) => const ForbiddenScreen(),
    ),
    ShellRoute(
      builder: (context, state, child) =>
          AppScaffold(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
        GoRoute(
          path: '/loans',
          builder: (context, state) => const LoansScreen(),
        ),
        GoRoute(
          path: '/my-loans',
          builder: (context, state) => const LoansScreen(),
        ),
        GoRoute(
          path: '/users',
          builder: (context, state) => const UsersScreen(),
        ),
        GoRoute(
          path: '/stats',
          builder: (context, state) => const StatsScreen(),
        ),
        GoRoute(
          path: '/movies',
          builder: (context, state) => MovieListScreen(uri: state.uri),
          routes: [
            GoRoute(
              path: ':id',
              builder: (context, state) => MovieDetailScreen(
                id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/directors',
          builder: (context, state) => DirectorListScreen(uri: state.uri),
          routes: [
            GoRoute(
              path: ':id',
              builder: (context, state) => DirectorDetailScreen(
                id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/genres',
          builder: (context, state) =>
              const ReferenceListScreen(type: 'genres'),
        ),
        GoRoute(
          path: '/studios',
          builder: (context, state) =>
              const ReferenceListScreen(type: 'studios'),
        ),
        GoRoute(
          path: '/viewers',
          builder: (context, state) =>
              const ReferenceListScreen(type: 'viewers'),
          routes: [
            GoRoute(
              path: ':id',
              builder: (context, state) => ViewerDetailScreen(
                id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) =>
      NotFoundScreen(location: state.uri.toString()),
);
