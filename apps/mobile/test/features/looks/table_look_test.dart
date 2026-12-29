import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/looks/presentation/look_picker_screen.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fonts.dart';
import '../../helpers/pump_app.dart';
import '../friends/friends_test_helpers.dart';
import '../match/match_fixtures.dart';
import '../match/tarneeb_fixtures.dart';

const _email = 'mahmoud@lamma.example';

/// A second look, so choosing has something to choose; it also counts how often it is painted.
TableLook _countingLook(void Function() onPaint) => TableLook(
  id: 'counting',
  name: (l10n) => 'Counting',
  background: (canvas, size, safe) => onPaint(),
  table: const Color(0xFF101020),
  cardBack: TableLook.classicFelt.cardBack,
  box: const Color(0xFF202040),
  boxLight: TableLook.classicFelt.boxLight,
  accent: TableLook.classicFelt.accent,
  accentOnTable: TableLook.classicFelt.accentOnTable,
  softText: TableLook.classicFelt.softText,
  label: TableLook.classicFelt.label,
  partner: TableLook.classicFelt.partner,
  outline: TableLook.classicFelt.outline,
  auto: TableLook.classicFelt.auto,
  onAuto: TableLook.classicFelt.onAuto,
);

class _FixedLook extends TableLookController {
  _FixedLook(this.look);

  final TableLook look;

  @override
  TableLook build() => look;
}

void main() {
  setUpAll(loadAppFonts);

  final flagOn = newLookEnabledProvider.overrideWithValue(true);

  /// The table of each game, in play.
  final tables = <String, Map<String, Object?> Function({int version, DateTime? deadline})>{
    'Estimation':
        ({version = 1, deadline}) => viewJson(
          version: version,
          deadline: deadline,
          phase: 'PLAYING',
          caller: 3,
          contract: bid(5, 'hearts'),
          seats: [for (var i = 0; i < 4; i++) seatStatus(estimate: 3)],
          totalEstimate: 14,
          balance: 'over',
          turn: 2,
        ),
    'Tarneeb':
        ({version = 1, deadline}) => tarneebView(
          version: version,
          deadline: deadline,
          phase: 'PLAYING',
          buyer: 0,
          contract: bid(8, 'spades'),
          turn: 2,
        ),
  };

  Future<ProviderContainer> signIn(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    FakeBackend? backend,
    List<Override> overrides = const [],
  }) {
    final server =
        (backend ?? FakeBackend())
          ..seed(email: _email, password: 'pw', username: 'mahmoud', displayName: 'Mahmoud');
    return pumpSignedIn(
      tester,
      backend: server,
      email: _email,
      locale: locale,
      overrides: overrides,
    );
  }

  Future<ProviderContainer> openTable(
    WidgetTester tester,
    Map<String, Object?> view, {
    Locale locale = const Locale('en'),
    Size size = const Size(412, 915),
    FakeBackend? backend,
    List<Override> overrides = const [],
  }) async {
    final server = backend ?? FakeBackend();
    server.match.open(matchId, samplePlayers(), view);
    final container = await signIn(tester, locale: locale, backend: server, overrides: overrides);
    tester.view.physicalSize = size;
    container.read(routerProvider).go(AppRoutes.match(matchId));
    await tester.pumpAndSettle();
    expect(find.byType(TableScreen), findsOneWidget);
    return container;
  }

  /// The look the table around [key] draws itself in.
  TableLook lookAt(WidgetTester tester, Key key) =>
      TableLookScope.of(tester.element(find.byKey(key)));

  Color? tableColour(WidgetTester tester) =>
      tester
          .widget<Scaffold>(
            find.descendant(of: find.byType(TableScreen), matching: find.byType(Scaffold)),
          )
          .backgroundColor;

  group('the choice', () {
    Future<ProviderContainer> container({
      required bool enabled,
      Map<String, Object> preferences = const {},
    }) async {
      final container = ProviderContainer(
        overrides: [
          ...await baseOverrides(preferences: preferences),
          newLookEnabledProvider.overrideWithValue(enabled),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('this build keeps the original table unless it was built with the flag', () async {
      final container = ProviderContainer(
        overrides: await baseOverrides(preferences: {tableLookPreferenceKey: 'classic-felt'}),
      );
      addTearDown(container.dispose);
      expect(container.read(newLookEnabledProvider), isFalse);
      expect(container.read(tableLookProvider), same(TableLook.original));
    });

    test('starts with the classic felt, and an unknown saved look falls back to it', () async {
      final fresh = await container(enabled: true);
      expect(fresh.read(tableLookProvider), same(TableLook.classicFelt));
      final unknown = await container(
        enabled: true,
        preferences: {tableLookPreferenceKey: 'from-a-newer-app'},
      );
      expect(unknown.read(tableLookProvider), same(TableLook.classicFelt));
      expect(TableLook.byId('classic-felt'), same(TableLook.classicFelt));
    });

    test('applies at once and is remembered on the device', () async {
      final picked = await container(enabled: true);
      final look = _countingLook(() {});
      final saving = picked.read(tableLookProvider.notifier).choose(look);
      expect(picked.read(tableLookProvider), same(look));
      await saving;
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString(tableLookPreferenceKey), 'counting');
    });
  });

  group('flag off', () {
    testWidgets('nothing offers a look, and its page does not exist', (tester) async {
      final container = await signIn(tester);
      container.read(routerProvider).go(AppRoutes.profile);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile-language')), findsOneWidget);
      expect(find.byKey(const Key('profile-table-look')), findsNothing);
      container.read(routerProvider).go(AppRoutes.tableLook);
      await tester.pumpAndSettle();
      expect(find.byType(LookPickerScreen), findsNothing);
    });

    for (final MapEntry(key: game, value: view) in tables.entries) {
      testWidgets('the $game table is the plain green one', (tester) async {
        await openTable(tester, view());
        expect(tableColour(tester), LammaColors.felt);
        expect(find.byType(LookBackground), findsNothing);
        expect(find.byKey(const Key('table-look')), findsNothing);
        expect(lookAt(tester, const Key('table-turn')), same(TableLook.original));
      });
    }
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('flag on (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);

      testWidgets('Profile names the look and opens the picker; back returns', (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await signIn(tester, locale: locale, overrides: [flagOn]);
        container.read(routerProvider).go(AppRoutes.profile);
        await tester.pumpAndSettle();
        final row = find.byKey(const Key('profile-table-look'));
        expect(find.descendant(of: row, matching: find.text(l10n.lookClassicFelt)), findsOneWidget);
        await tester.tap(row);
        await tester.pumpAndSettle();

        final picker = find.byType(LookPickerScreen);
        expect(picker, findsOneWidget);
        expect(
          directionAt(tester, find.text(l10n.lookOnlyYou)),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        // One thumbnail per look, drawn in that look and named in this language.
        final page = find.descendant(of: picker, matching: find.byType(Scrollable));
        for (final look in TableLook.choices) {
          final card = find.byKey(ValueKey('look-${look.id}'));
          await tester.scrollUntilVisible(card, 200, scrollable: page);
          expect(find.descendant(of: card, matching: find.text(look.name(l10n))), findsOneWidget);
          final thumbnail = find.descendant(of: card, matching: find.byType(LookBackground));
          expect(TableLookScope.of(tester.element(thumbnail)), same(look));
        }
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('look-classic-felt')),
          -200,
          scrollable: page,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('look-selected')), findsOneWidget);
        // A screen reader hears one choice, not the drawing inside it.
        expect(
          tester.getSemantics(find.bySemanticsLabel(l10n.lookClassicFelt)),
          containsSemantics(
            label: l10n.lookClassicFelt,
            isButton: true,
            isSelected: true,
            isInMutuallyExclusiveGroup: true,
            isFocusable: true,
            hasTapAction: true,
          ),
        );
        expect(find.bySemanticsLabel('A ♠'), findsNothing);
        semantics.dispose();

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(row, findsOneWidget);
      });

      testWidgets('a tap in the picker chooses and saves', (tester) async {
        final other = _countingLook(() {});
        final container = await signIn(
          tester,
          locale: locale,
          overrides: [flagOn, tableLookProvider.overrideWith(() => _FixedLook(other))],
        );
        container.read(routerProvider).go(AppRoutes.tableLook);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('look-selected')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('look-classic-felt')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('look-selected')), findsOneWidget);
        expect(container.read(tableLookProvider), same(TableLook.classicFelt));
        final preferences = await SharedPreferences.getInstance();
        expect(preferences.getString(tableLookPreferenceKey), 'classic-felt');

        // Opened by its address, there is no page to go back to.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      for (final MapEntry(key: game, value: view) in tables.entries) {
        for (final size in const [Size(360, 800), Size(412, 915)]) {
          testWidgets('$game at ${size.width.toInt()} px in every look', (tester) async {
            final container = await openTable(
              tester,
              view(),
              locale: locale,
              size: size,
              overrides: [flagOn],
            );
            for (final look in TableLook.choices) {
              await container.read(tableLookProvider.notifier).choose(look);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: look.id);
              expect(lookAt(tester, const Key('table-turn')), same(look));
              expect(tester.getSize(find.byType(LookBackground)), size);
            }
          });

          testWidgets('$game at ${size.width.toInt()} px: the look, and the button to change it', (
            tester,
          ) async {
            final backend = FakeBackend();
            final container = await openTable(
              tester,
              view(),
              locale: locale,
              size: size,
              backend: backend,
              overrides: [flagOn],
            );
            expect(tester.takeException(), isNull);
            expect(lookAt(tester, const Key('table-turn')), same(TableLook.classicFelt));
            final background = find.byType(LookBackground);
            expect(tester.getSize(background), size);

            final button = find.byKey(const Key('table-look'));
            expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
            expect(find.byTooltip(l10n.lookTitle), findsOneWidget);
            for (var seat = 1; seat < 4; seat++) {
              expect(
                tester.getRect(button).overlaps(tester.getRect(find.byKey(ValueKey('seat-$seat')))),
                isFalse,
              );
            }
            final sent = backend.match.socket!.emitted.length;
            await tester.tap(button);
            await tester.pumpAndSettle();
            expect(find.byType(LookPickerScreen), findsOneWidget);

            // The table behind changes at once, and the server hears nothing about it.
            final other = _countingLook(() {});
            await container.read(tableLookProvider.notifier).choose(other);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            expect(lookAt(tester, const Key('table-turn')), same(other));
            expect(backend.match.socket!.emitted, hasLength(sent));
          });
        }
      }
    });
  }

  for (final MapEntry(key: game, value: view) in tables.entries) {
    testWidgets('$game: turn ticks and new views do not paint the table again', (tester) async {
      var painted = 0;
      final backend = FakeBackend();
      await openTable(
        tester,
        view(deadline: clock.now().add(const Duration(seconds: 30))),
        backend: backend,
        overrides: [
          flagOn,
          tableLookProvider.overrideWith(() => _FixedLook(_countingLook(() => painted++))),
        ],
      );
      expect(painted, 1);
      for (var second = 0; second < 5; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      backend.match.sendView(view(version: 2));
      await tester.pumpAndSettle();
      expect(painted, 1);

      // The chat's keyboard shortens the page, not the table.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(painted, 1);
      tester.view.resetViewInsets();

      // Another size needs another picture.
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      expect(painted, 2);
    });
  }

  // The player's own call leaves the felt the least room.
  for (final (game, view) in [
    ('Estimation', viewJson(legal: [pass(), dashCall(), ...callsAbove(4, 'clubs')])),
    ('Tarneeb', tarneebView(legal: [pass(), ...bidsAbove()])),
  ]) {
    testWidgets('$game: the look button stays clear of the seats while bidding at 360 px', (
      tester,
    ) async {
      await openTable(tester, view, size: const Size(360, 800), overrides: [flagOn]);
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.byKey(const Key('table-look')));
      for (var seat = 1; seat < 4; seat++) {
        final other = tester.getRect(find.byKey(ValueKey('seat-$seat')));
        expect(button.overlaps(other), isFalse, reason: 'seat $seat: $button on $other');
      }
      await tester.tap(find.byKey(const Key('table-look')));
      await tester.pumpAndSettle();
      expect(find.byType(LookPickerScreen), findsOneWidget);
    });
  }

  testWidgets('the results are on the same table', (tester) async {
    await openTable(
      tester,
      tarneebView(
        status: 'ENDED',
        phase: 'ENDED',
        turn: null,
        totals: const [31, 12],
        history: [tarneebRecord()],
        ranking: teamRanking(const [31, 12]),
      ),
      overrides: [flagOn],
    );
    expect(find.byType(LookBackground), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('results-title'))).style!.color,
      TableLook.classicFelt.accentOnTable,
    );
  });

  test('the names differ in both languages', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final l10n = lookupAppLocalizations(locale);
      final names = {for (final look in TableLook.choices) look.name(l10n)};
      expect(names, hasLength(TableLook.choices.length));
    }
  });

  test(
    'every look has its own card back, which fills a card and leaves its corners round',
    () async {
      final seen = <String, Uint8List>{};
      for (final look in TableLook.choices) {
        final recorder = ui.PictureRecorder();
        look.cardBack(Canvas(recorder), const Size(56, 82));
        final image = await recorder.endRecording().toImage(56, 82);
        final bytes = (await image.toByteData())!;
        image.dispose();
        int alphaAt(int x, int y) => bytes.getUint8((y * 56 + x) * 4 + 3);
        expect(alphaAt(0, 0), 0, reason: look.id);
        expect(alphaAt(28, 41), 255, reason: look.id);
        expect(alphaAt(28, 2), 255, reason: look.id);
        final pixels = bytes.buffer.asUint8List();
        for (final MapEntry(key: other, value: back) in seen.entries) {
          expect(listEquals(pixels, back), isFalse, reason: '${look.id} looks like $other');
        }
        seen[look.id] = pixels;
      }
    },
  );
}
