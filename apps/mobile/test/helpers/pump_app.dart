import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/app.dart';
import 'package:lamma/app/startup.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// Provider overrides every test needs: in-memory preferences and a fake device locale (so a
/// test can pretend to run on an Arabic phone).
Future<List<Override>> baseOverrides({
  Locale deviceLocale = const Locale('en'),
  Map<String, Object> preferences = const {},
}) async {
  SharedPreferences.setMockInitialValues(preferences);
  final prefs = await SharedPreferences.getInstance();
  return [
    sharedPreferencesProvider.overrideWithValue(prefs),
    deviceLocalesProvider.overrideWithValue([deviceLocale]),
  ];
}

extension PumpApp on WidgetTester {
  /// Pumps the full app (router, theme, localization) and returns its provider container.
  ///
  /// The app runs against [backend] (a fresh empty one by default) and an in-memory keystore
  /// [store], so no test reaches the network. [holdStartup] keeps `appStartupProvider` pending so the app stays on the splash.
  Future<ProviderContainer> pumpLammaApp({
    Locale deviceLocale = const Locale('en'),
    Map<String, Object> preferences = const {},
    bool holdStartup = false,
    FakeBackend? backend,
    MemorySecureStore? store,
    List<Override> overrides = const [],
  }) async {
    // A phone-sized surface (Standards §11: 412×915).
    view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);

    final container = ProviderContainer(
      overrides: [
        ...await baseOverrides(deviceLocale: deviceLocale, preferences: preferences),
        ...(backend ?? FakeBackend()).overrides(store ?? MemorySecureStore()),
        if (holdStartup) appStartupProvider.overrideWith((ref) => Completer<void>().future),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    await pumpWidget(UncontrolledProviderScope(container: container, child: const LammaApp()));
    await pump();
    return container;
  }
}

/// The text direction in effect at [finder].
TextDirection directionAt(WidgetTester tester, Finder finder) =>
    Directionality.of(tester.element(finder));
