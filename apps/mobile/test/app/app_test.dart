import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/history/presentation/history_screen.dart';
import 'package:lamma/features/history/presentation/match_detail_screen.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/features/startup/presentation/splash_screen.dart';

import '../features/match/match_fixtures.dart';
import '../helpers/fake_backend.dart';
import '../helpers/pump_app.dart';

void main() {
  group('boot', () {
    testWidgets('boots to the splash in English, left to right', (tester) async {
      await tester.pumpLammaApp(holdStartup: true);

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Lamma'), findsWidgets);
      expect(find.textContaining('Estimation and Tarneeb with your friends'), findsOneWidget);
      expect(directionAt(tester, find.byType(SplashScreen)), TextDirection.ltr);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('boots to the splash in Arabic, right to left', (tester) async {
      await tester.pumpLammaApp(deviceLocale: const Locale('ar', 'EG'), holdStartup: true);

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('لمّة'), findsWidgets);
      expect(find.textContaining('استيميشن وطرنيب مع صحابك'), findsOneWidget);
      expect(directionAt(tester, find.byType(SplashScreen)), TextDirection.rtl);
      expect(find.bySemanticsLabel('جاري التحميل'), findsOneWidget);
    });

    testWidgets('leaves the splash for sign-in once startup completes', (tester) async {
      await tester.pumpLammaApp();
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });
  });

  group('language switch', () {
    testWidgets('flips to Arabic (RTL), persists, and flips back', (tester) async {
      final container = await tester.pumpLammaApp();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('language-switch')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'دخول'), findsOneWidget);
      expect(directionAt(tester, find.byType(SignInScreen)), TextDirection.rtl);
      expect(container.read(sharedPreferencesProvider).getString(localePreferenceKey), 'ar');

      await tester.tap(find.byKey(const Key('language-switch')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(directionAt(tester, find.byType(SignInScreen)), TextDirection.ltr);
    });

    testWidgets('a saved language wins over the device language', (tester) async {
      await tester.pumpLammaApp(
        deviceLocale: const Locale('ar'),
        preferences: {localePreferenceKey: 'en'},
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });
  });

  group('opened on a room or a match (a browser refresh)', () {
    /// Starts the app on [location], signed in when [signedIn].
    Future<(ProviderContainer, FakeBackend)> openAt(
      WidgetTester tester,
      String location, {
      bool signedIn = true,
      void Function(FakeBackend backend)? prepare,
    }) async {
      final backend =
          FakeBackend()
            ..seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
      prepare?.call(backend);
      final store = MemorySecureStore();
      if (signedIn) store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
      tester.platformDispatcher.defaultRouteNameTestValue = location;
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final container = await tester.pumpLammaApp(backend: backend, store: store);
      await tester.pumpAndSettle();
      return (container, backend);
    }

    testWidgets('a match comes back to its table', (tester) async {
      await openAt(
        tester,
        AppRoutes.match(matchId),
        prepare: (backend) => backend.match.open(matchId, samplePlayers(), viewJson()),
      );
      expect(tester.widget<TableScreen>(find.byType(TableScreen)).matchId, matchId);
      expect(find.byKey(const Key('table-round')), findsOneWidget);
    });

    testWidgets('a match that is gone says so and leads home', (tester) async {
      await openAt(
        tester,
        AppRoutes.match(matchId),
        prepare: (backend) => backend.match.refuseJoin = 'MATCH_NOT_FOUND',
      );
      expect(find.byKey(const Key('table-load-failed')), findsOneWidget);
      await tester.tap(find.byKey(const Key('table-back-home')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a match that ended meanwhile opens in the history, which leads home', (
      tester,
    ) async {
      await openAt(
        tester,
        AppRoutes.match(matchId),
        prepare: (backend) {
          backend.match
            ..open(matchId, samplePlayers(), viewJson())
            ..views.remove(matchId)
            ..endedAt = DateTime.utc(2026, 12, 30);
        },
      );
      expect(find.byType(TableScreen), findsNothing);
      expect(tester.widget<MatchDetailScreen>(find.byType(MatchDetailScreen)).matchId, matchId);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(HistoryScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a room comes back to its lobby', (tester) async {
      late String roomId;
      await openAt(
        tester,
        '/room/room-1',
        prepare: (backend) => roomId = backend.rooms.openRoomAs(backend.currentUser),
      );
      expect(roomId, 'room-1');
      expect(find.byType(LobbyScreen), findsOneWidget);
      expect(find.byKey(const Key('lobby-game')), findsOneWidget);
    });

    testWidgets('signed out, sign-in shows, and whoever signs in starts at Home', (tester) async {
      await openAt(tester, AppRoutes.match(matchId), signedIn: false);
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.enterText(find.byKey(const Key('email-field')), 'nour@lamma.example');
      await tester.enterText(find.byKey(const Key('password-field')), 'pw-12345678');
      await tester.tap(find.byKey(const Key('submit-button')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('another page starts at Home as before', (tester) async {
      await openAt(tester, AppRoutes.profile);
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('signed-in routes', () {
    testWidgets('the Home button of an unknown page leads home', (tester) async {
      final backend =
          FakeBackend()
            ..seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
      final store = MemorySecureStore();
      store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
      final container = await tester.pumpLammaApp(backend: backend, store: store);
      await tester.pumpAndSettle();
      container.read(routerProvider).go('/nowhere');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets(
        'the bottom bar reaches every tab, and rooms and matches open on top (${locale.languageCode})',
        (tester) async {
          final backend =
              FakeBackend()
                ..seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
          final store = MemorySecureStore();
          store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
          final container = await tester.pumpLammaApp(
            deviceLocale: locale,
            backend: backend,
            store: store,
          );
          await tester.pumpAndSettle();
          final ar = locale.languageCode == 'ar';

          expect(find.byType(HomeScreen), findsOneWidget);
          await tester.tap(find.byKey(const Key('nav-friends')));
          await tester.pumpAndSettle();
          expect(find.byType(FriendsScreen), findsOneWidget);
          await tester.tap(find.byKey(const Key('nav-profile')));
          await tester.pumpAndSettle();
          expect(find.byType(ProfileScreen), findsOneWidget);
          await tester.tap(find.byKey(const Key('nav-home')));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);

          // The first tab sits at the start edge: right in Arabic, left in English.
          final homeX = tester.getCenter(find.byKey(const Key('nav-home'))).dx;
          expect(ar ? homeX > 206 : homeX < 206, isTrue);

          final router = container.read(routerProvider)..go(AppRoutes.room('demo'));
          await tester.pumpAndSettle();
          // Not a member of this room: the lobby says so and offers the way back.
          expect(find.byType(LobbyScreen), findsOneWidget);
          expect(find.byKey(const Key('lobby-load-failed')), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          router.go(AppRoutes.match('demo'));
          await tester.pumpAndSettle();
          // A match the player has no seat at: the table says so and offers the way back.
          expect(find.byType(TableScreen), findsOneWidget);
          expect(find.byKey(const Key('table-load-failed')), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          expect(find.byType(NavigationBar), findsNothing, reason: 'the table is full screen');
        },
      );
    }
  });
}
