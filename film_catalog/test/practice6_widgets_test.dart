import 'package:film_catalog/core/breakpoints.dart';
import 'package:film_catalog/repositories/auth_api.dart';
import 'package:film_catalog/screens/auth_screen.dart';
import 'package:film_catalog/screens/home_screen.dart';
import 'package:film_catalog/state/auth_notifier.dart';
import 'package:film_catalog/state/load_status.dart';
import 'package:film_catalog/widgets/load_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Widget state(LoadStatus status, {VoidCallback? retry}) => MaterialApp(
    home: Scaffold(
      body: LoadStateView(
        status: status,
        error: 'Сервер недоступен',
        onRetry: retry ?? () {},
        emptyLabel: 'Фильмы не найдены',
        child: Builder(
          builder: (context) =>
              LoadStateView.empty(context, 'Фильмы не найдены', () {}),
        ),
      ),
    ),
  );

  testWidgets('loading shows a progress indicator', (tester) async {
    await tester.pumpWidget(state(LoadStatus.loading));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('empty result shows an explanation', (tester) async {
    await tester.pumpWidget(state(LoadStatus.success));
    expect(find.text('Фильмы не найдены'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('error shows explanation and retry invokes loading', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      state(LoadStatus.error, retry: () => retried = true),
    );
    expect(find.text('Сервер недоступен'), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    expect(retried, isTrue);
  });

  testWidgets('registration validates password as it is entered', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AuthScreen(register: true)),
    );
    await tester.enterText(find.byType(TextFormField).last, 'Password1');
    await tester.pump();
    expect(find.text('Добавьте специальный символ'), findsOneWidget);
  });

  testWidgets('guest has no user administration button', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthNotifier(
      await SharedPreferences.getInstance(),
      AuthApi('https://example.test/api'),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    expect(find.text('Пользователи и роли'), findsNothing);
  });

  testWidgets('layout responds to viewport changes', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final (width, expected) in [
      (360.0, ScreenSize.compact),
      (768.0, ScreenSize.medium),
      (1280.0, ScreenSize.expanded),
      (1920.0, ScreenSize.expanded),
    ]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(builder: (context) => Text(screenSizeOf(context).name)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(expected.name), findsOneWidget);
    }
  });
}
