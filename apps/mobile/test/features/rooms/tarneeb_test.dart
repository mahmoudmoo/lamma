import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';

/// LAM-75: the choice of game, the Tarneeb lobby and rules.
void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final lang = locale.languageCode;

    late FakeBackend backend;
    late Me nour;
    late Me sara;

    setUp(() {
      backend = FakeBackend();
      sara = backend.seed(
        email: 'sara@lamma.example',
        password: 'pw',
        username: 'sara',
        displayName: 'Sara',
      );
      nour = backend.seed(
        email: 'nour@lamma.example',
        password: 'pw',
        username: 'nour',
        displayName: 'Nour',
      );
      backend.friendsApi.befriend(nour, sara);
    });

    Future<ProviderContainer> signIn(WidgetTester tester) =>
        pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> tapKey(WidgetTester tester, String key) => tap(tester, find.byKey(Key(key)));

    /// Signs in, taps the card of [game] and returns the room's id.
    Future<String> openRoom(WidgetTester tester, {String game = 'TARNEEB'}) async {
      await signIn(tester);
      await tapKey(tester, 'home-play-$game');
      expect(find.byType(LobbyScreen), findsOneWidget);
      return backend.rooms.myRoom!.id;
    }

    Finder seat(int n) => find.byKey(ValueKey('seat-$n'));

    Finder inSeat(int n, String text) => find.descendant(of: seat(n), matching: find.text(text));

    /// The rules card can sit below the fold, where the list has not built it yet.
    Future<void> revealSummary(WidgetTester tester) => tester.scrollUntilVisible(
      find.byKey(const Key('lobby-rules-summary')),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    Offset at(WidgetTester tester, int n) => tester.getCenter(seat(n));

    group('Tarneeb rooms ($lang)', () {
      testWidgets('the app declares every game on its sockets', (tester) async {
        await signIn(tester);
        expect(find.text(l10n.homePickGame), findsOneWidget);
        expect(backend.rooms.socket!.auth['games'], ['ESTIMATION', 'TARNEEB', 'TRIX']);
      });

      testWidgets('Profile asks which game its rules are for; closing the question opens nothing', (
        tester,
      ) async {
        await signIn(tester);
        await tapKey(tester, 'nav-profile');
        await tapKey(tester, 'profile-house-rules');
        expect(find.byKey(const Key('game-picker')), findsOneWidget);
        expect(find.text(l10n.gameEstimation), findsOneWidget);
        expect(find.text(l10n.gameTarneeb), findsOneWidget);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('game-picker')), findsNothing);
        expect(find.byKey(const Key('rules-save')), findsNothing);
        expect(find.byType(ProfileScreen), findsOneWidget);
      });

      testWidgets('an Estimation room says so and keeps its grid of seats', (tester) async {
        await openRoom(tester, game: 'ESTIMATION');

        expect(find.byKey(const Key('lobby-game')), findsOneWidget);
        expect(find.text(l10n.gameEstimation), findsOneWidget);
        expect(find.byKey(const Key('lobby-teams')), findsNothing);
        expect(find.text(l10n.lobbyYourTeam), findsNothing);
        await revealSummary(tester);
        expect(find.text(rulesSummary18(l10n)), findsOneWidget);
      });

      testWidgets('a Tarneeb lobby shows the teams, partners facing each other', (tester) async {
        final roomId = await openRoom(tester);
        expect(backend.rooms.rooms[roomId]!.gameType, GameType.tarneeb);
        expect(find.text(l10n.gameTarneeb), findsOneWidget);
        expect(find.text(l10n.lobbyTeamsHint), findsOneWidget);
        expect(inSeat(0, l10n.lobbyYourTeam), findsOneWidget);
        expect(inSeat(2, l10n.lobbyYourTeam), findsOneWidget);
        expect(inSeat(1, l10n.lobbyOtherTeam), findsOneWidget);
        expect(inSeat(3, l10n.lobbyOtherTeam), findsOneWidget);

        // Me at the bottom, my partner across, the others at the sides; never mirrored. Play goes
        // counter-clockwise, so the next seat (1) sits on my right.
        expect(at(tester, 2).dy, lessThan(at(tester, 1).dy));
        expect(at(tester, 0).dy, greaterThan(at(tester, 1).dy));
        expect(at(tester, 0).dx, at(tester, 2).dx);
        expect(at(tester, 1).dx, greaterThan(at(tester, 3).dx));
      });

      testWidgets('changing seat changes partner; bots sit at either side', (tester) async {
        final roomId = await openRoom(tester);
        backend.rooms.joinAs(sara, roomId);
        await tester.pumpAndSettle();
        expect(inSeat(1, l10n.lobbyOtherTeam), findsOneWidget);
        expect(inSeat(1, 'Sara'), findsOneWidget);

        await tap(tester, seat(2));
        await tapKey(tester, 'seat-sit');

        // In seat 2 Sara (seat 1) is still an opponent, and seat 0 is now across.
        expect(inSeat(2, 'Nour · ${l10n.lobbyYou}'), findsOneWidget);
        expect(at(tester, 2).dy, greaterThan(at(tester, 0).dy));
        expect(inSeat(0, l10n.lobbyYourTeam), findsOneWidget);

        await tap(tester, seat(3));
        await tapKey(tester, 'seat-sit');

        // From seat 3 the partner is seat 1: Sara.
        expect(inSeat(1, l10n.lobbyYourTeam), findsOneWidget);
        expect(at(tester, 1).dy, lessThan(at(tester, 3).dy));

        await tap(tester, seat(0));
        await tapKey(tester, 'seat-add-bot');
        expect(inSeat(0, l10n.lobbyOtherTeam), findsOneWidget);
        expect(backend.rooms.rooms[roomId]!.seats[0], BotLevel.normal);
      });

      testWidgets('the host edits the Tarneeb rules and can keep them as default', (tester) async {
        final roomId = await openRoom(tester);
        await revealSummary(tester);
        expect(
          find.text('${l10n.rulesSummaryTarget(31)} · ${l10n.rulesSummaryMinBid(7)}'),
          findsOneWidget,
        );

        await tapKey(tester, 'lobby-rules');
        expect(find.byKey(const Key('rules-rounds-value')), findsNothing);
        expect(find.text(l10n.rulesTarneebNoSans), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('rules-target-preset-41')));
        await tap(tester, find.byKey(const ValueKey('rules-targetScore-plus')));
        await tap(tester, find.byKey(const ValueKey('rules-turn-45')));
        await tap(tester, find.byKey(const ValueKey('rules-minBid-minus')));
        await tap(tester, find.byKey(const ValueKey('rules-kabootMade-plus')));
        await tap(tester, find.byKey(const ValueKey('rules-kabootMissed-minus')));
        await tapKey(tester, 'rules-save-default');
        await tapKey(tester, 'rules-save');

        const expected = TarneebRules(
          targetScore: 42,
          minBid: 6,
          turnSeconds: 45,
          kabootMade: 27,
          kabootMissed: 25,
        );
        expect(backend.rooms.lobby(roomId).rules, expected);
        expect(backend.rules.tarneebDefaults[nour.id], expected);
        expect(backend.rules.defaults, isEmpty);
        expect(find.text(l10n.rulesHouse), findsOneWidget);

        await tapKey(tester, 'lobby-rules');
        await tapKey(tester, 'rules-reset');
        await tapKey(tester, 'rules-save');
        expect(backend.rooms.lobby(roomId).rules, TarneebRules.standard);
      });

      testWidgets('a guest reads the Tarneeb rules and cannot change them', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.rooms[saraRoom]!.rules = const TarneebRules(targetScore: 61);
        await signIn(tester);
        await tapKey(tester, 'home-join-code');
        await tester.enterText(find.byType(TextField), backend.rooms.rooms[saraRoom]!.code);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        await tapKey(tester, 'lobby-rules');

        expect(find.text(l10n.rulesHostOnly), findsOneWidget);
        expect(find.byKey(const Key('rules-save')), findsNothing);
        expect(find.byKey(const ValueKey('rules-targetScore-plus')), findsNothing);
        expect(find.byKey(const ValueKey('rules-target-preset-41')), findsNothing);
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('rules-targetScore-value'))).data,
          '61',
        );
      });

      testWidgets('invitations name their game, in the banner and in the list', (tester) async {
        await signIn(tester);
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.rooms[saraRoom]!.rules = TarneebRules.standard;

        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await tester.pumpAndSettle();

        final text = l10n.homeInviteFromGame('Sara', l10n.gameTarneeb);
        final banner = find.byKey(const Key('invite-banner'));
        expect(find.descendant(of: banner, matching: find.text(text)), findsOneWidget);
        await tapKey(tester, 'invite-banner-later');
        expect(find.text(text), findsOneWidget);
      });

      testWidgets('Profile keeps a default per game', (tester) async {
        await signIn(tester);
        await tapKey(tester, 'nav-profile');
        await tapKey(tester, 'profile-house-rules');
        await tapKey(tester, 'game-TARNEEB');
        await tap(tester, find.byKey(const ValueKey('rules-target-preset-41')));
        await tapKey(tester, 'rules-save');
        expect(backend.rules.tarneebDefaults[nour.id], const TarneebRules(targetScore: 41));
        expect(backend.rules.defaults, isEmpty);

        await tapKey(tester, 'profile-house-rules');
        await tapKey(tester, 'game-TARNEEB');
        await tapKey(tester, 'rules-reset');
        await tapKey(tester, 'rules-save');
        expect(backend.rules.tarneebDefaults, isEmpty);

        await tapKey(tester, 'profile-house-rules');
        await tapKey(tester, 'game-ESTIMATION');
        expect(find.byKey(const Key('rules-rounds-value')), findsOneWidget);
      });
    });
  }
}

/// The Estimation summary of the standard rules.
String rulesSummary18(AppLocalizations l10n) =>
    [l10n.rulesSummaryRounds(18), l10n.rulesSummaryMinCall(4), l10n.rulesSummaryDashOn].join(' · ');
