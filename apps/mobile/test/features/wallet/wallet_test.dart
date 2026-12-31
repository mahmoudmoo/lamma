import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';

/// Dec 31 (Mahmoud): a rating and coins earned by playing, shown on Home, and a shop that sells
/// table looks for coins.
void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Wallet (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);
      late FakeBackend backend;
      late Me me;

      setUp(() {
        backend = FakeBackend();
        me = backend.seed(
          email: 'mahmoud@lamma.example',
          password: 'pw',
          username: 'mahmoud',
          displayName: 'Mahmoud',
        );
      });

      Future<void> signIn(WidgetTester tester) => pumpSignedIn(
        tester,
        backend: backend,
        email: 'mahmoud@lamma.example',
        locale: locale,
      ).then((_) => tester.pumpAndSettle());

      testWidgets('Home shows the rating and the coins; the coins open the shop', (tester) async {
        backend.wallet
          ..rating[me.id] = -3
          ..coins[me.id] = 12;
        await signIn(tester);
        expect(
          find.descendant(
            of: find.byKey(const Key('home-rating')),
            matching: find.text(signedPoints(-3)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: find.byKey(const Key('home-coins')), matching: find.text('12')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('home-coins')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lookYourCoins(12)), findsOneWidget);
      });

      testWidgets(
        'a look is bought once for its coins, then chosen; too dear says what is missing',
        (tester) async {
          backend.wallet
            ..coins[me.id] = 60
            ..owned[me.id] = {};
          final container = await pumpSignedIn(
            tester,
            backend: backend,
            email: 'mahmoud@lamma.example',
            locale: locale,
          );
          container.read(routerProvider).go(AppRoutes.tableLook);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('look-price-coffee-shop')), findsOneWidget);
          expect(find.byKey(const ValueKey('look-price-classic-felt')), findsNothing);

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('look-royal-palace')),
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.tap(find.byKey(const ValueKey('look-royal-palace')));
          await tester.pumpAndSettle();
          expect(find.text(l10n.lookNeedCoins(40)), findsOneWidget);
          expect(find.byKey(const Key('look-buy')), findsNothing);
          await tester.tap(find.text(l10n.actionCancel));
          await tester.pumpAndSettle();

          await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('look-coffee-shop')));
          await tester.pumpAndSettle();
          expect(find.text(l10n.lookBuyBody(50, 60)), findsOneWidget);
          await tester.tap(find.byKey(const Key('look-buy')));
          await tester.pumpAndSettle();
          expect(backend.wallet.coins[me.id], 10);
          expect(container.read(tableLookProvider), same(TableLook.byId('coffee-shop')));
          expect(find.byKey(const ValueKey('look-price-coffee-shop')), findsNothing);
          expect(find.text(l10n.lookYourCoins(10)), findsOneWidget);
        },
      );

      testWidgets('a look picked before the shop, and not bought, shows as the classic felt', (
        tester,
      ) async {
        backend.wallet.owned[me.id] = {};
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        await container.read(sharedPreferencesProvider).setString(tableLookPreferenceKey, 'neon');
        container.invalidate(tableLookProvider);
        await tester.pumpAndSettle();
        expect(container.read(tableLookProvider), same(TableLook.classicFelt));
      });
    });
  }
}
