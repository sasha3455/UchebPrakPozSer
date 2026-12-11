import 'screens/supabase_catalog_app.dart';
import 'state/supabase_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router.dart';
import 'core/api_client.dart';
import 'core/config.dart';
import 'repositories/auth_api.dart';
import 'state/auth_notifier.dart';
import 'widgets/inactivity_watcher.dart';
import 'repositories/in_memory_director_repository.dart';
import 'repositories/api_director_repository.dart';
import 'repositories/in_memory_movie_repository.dart';
import 'repositories/api_movie_repository.dart';
import 'repositories/director_repository.dart';
import 'repositories/movie_repository.dart';
import 'repositories/reference_repository.dart';
import 'state/director_list_notifier.dart';
import 'state/movie_list_notifier.dart';
import 'state/reference_data_notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('HASH_URLS')) usePathUrlStrategy();
  final prefs = await SharedPreferences.getInstance();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty) {
    final session = SupabaseSession(supabaseUrl, supabaseKey, prefs);
    try {
      await session.restore();
    } catch (error) {
      debugPrint('Не удалось восстановить сессию: $error');
    }
    runApp(SupabaseCatalogApp(session));
    return;
  }

  final auth = AuthNotifier(prefs, AuthApi(apiBaseUrl));
  if (useApi) await auth.restore();
  final dio = buildDio(auth: useApi ? auth : null);
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider.value(value: dio),
        Provider<ReferenceRepository>(
          create: (context) => ReferenceRepository(
            prefs,
            dio: useApi ? context.read() : null,
            auth: useApi ? auth : null,
          ),
        ),
        Provider<MovieRepository>(
          create: (context) => useApi
              ? ApiMovieRepository(context.read())
              : InMemoryMovieRepository(prefs),
        ),
        Provider<DirectorRepository>(
          create: (context) => useApi
              ? ApiDirectorRepository(context.read())
              : InMemoryDirectorRepository(prefs),
        ),
        ChangeNotifierProvider<ReferenceDataNotifier>(
          create: (context) =>
              ReferenceDataNotifier(context.read<ReferenceRepository>())
                ..load(),
        ),
        ChangeNotifierProvider<MovieListNotifier>(
          create: (context) =>
              MovieListNotifier(context.read<MovieRepository>())..load(),
        ),
        ChangeNotifierProvider<DirectorListNotifier>(
          create: (context) =>
              DirectorListNotifier(context.read<DirectorRepository>())
                ..initialize(),
        ),
      ],
      child: const FilmCatalogApp(),
    ),
  );
}

class FilmCatalogApp extends StatefulWidget {
  const FilmCatalogApp({super.key});

  @override
  State<FilmCatalogApp> createState() => _FilmCatalogAppState();
}

class _FilmCatalogAppState extends State<FilmCatalogApp> {
  late final router = createRouter(context.read<AuthNotifier>());

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Каталог культовых фильмов',
    debugShowCheckedModeBanner: false,
    routerConfig: router,
    builder: (context, child) =>
        InactivityWatcher(auth: context.read<AuthNotifier>(), child: child!),
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      useMaterial3: true,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      dataTableTheme: const DataTableThemeData(dividerThickness: .5),
    ),
  );
}
