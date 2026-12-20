import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/app.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/core/storage/secure_store.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_secure_store.dart';

/// Launches the real [LammaApp] for a journey. Everything is real (router, theme, Dio talking to
/// the API at `API_URL`, the production auth interceptor and socket token) except what a test must control: the
/// device language, the preferences store and the keystore, which start empty so journeys never
/// see each other's state.
///
/// `API_URL` is injected with `--dart-define` by `pnpm mobile:integration`; the app reads it
/// through `Env.apiUrl`, exactly like a production build.
class TestApp {
  TestApp._(this.tester, this.container);

  final WidgetTester tester;
  final ProviderContainer container;

  static Future<TestApp> launch(
    WidgetTester tester, {
    Locale deviceLocale = const Locale('en'),
    SecureStore? store,
    List<Override> overrides = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        deviceLocalesProvider.overrideWithValue([deviceLocale]),
        secureStoreProvider.overrideWithValue(store ?? MemorySecureStore()),
        authInterceptorsOverride,
        ...overrides,
        // Same as main.dart: without it the sockets connect with no token and the server drops them.
        accessTokenReaderOverride,
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const LammaApp()),
    );
    await tester.pumpAndSettle();
    return TestApp._(tester, container);
  }
}
