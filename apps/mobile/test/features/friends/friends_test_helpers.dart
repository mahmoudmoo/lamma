import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';

/// Pumps the app signed in as [email] (an account seeded in [backend]) and lets it settle on Home.
Future<ProviderContainer> pumpSignedIn(
  WidgetTester tester, {
  required FakeBackend backend,
  required String email,
  Locale locale = const Locale('en'),
  List<Override> overrides = const [],
}) async {
  final store = MemorySecureStore();
  store.values[RefreshTokenStorage.key] = backend.issueRefreshToken(email: email);
  final container = await tester.pumpLammaApp(
    deviceLocale: locale,
    backend: backend,
    store: store,
    overrides: overrides,
  );
  await tester.pumpAndSettle();
  return container;
}

/// Opens the Friends tab from the bottom bar.
Future<void> openFriends(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-friends')));
  await tester.pumpAndSettle();
}

/// Switches the Friends screen to [tab] (`friends`, `requests` or `search`).
Future<void> openTab(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(Key('tab-$tab')));
  await tester.pumpAndSettle();
}
