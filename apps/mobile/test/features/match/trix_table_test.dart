import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fonts.dart';
import '../friends/friends_test_helpers.dart';
import 'match_fixtures.dart';
import 'trix_fixtures.dart';

/// LAM-95: the Trix table. Seat 0 is the player; a bot (1), Ahmed (2) and Sara (3) play too.
void main() {
  setUpAll(loadAppFonts);

  test('a view reads its kingdom, game, doubles, rows and scored rounds', () {
    final view =
        MatchView.fromJson(
              trixView(
                complex: true,
                phase: 'LAYOUT',
                contract: 'TRIX',
                played: const ['COMPLEX'],
                doubles: [
                  {'seat': 2, 'card': kingOfHeartsId},
                ],
                rows: const [
                  {'low': 9, 'high': 12},
                  null,
                  null,
                  null,
                ],
                finished: const [3],
                legal: [pass()],
              ),
            )
            as TrixMatchView;
    expect(view.houseRules, const TrixRules(complex: true));
    expect(view.houseRules.rounds, 8);
    expect(view.round.phase, RoundPhase.layout);
    expect(view.round.trixContract, TrixContract.trix);
    expect(view.round.contract, isNull);
    expect(view.round.played, [TrixContract.complex]);
    expect(view.round.doubles.single.card, kingOfHearts);
    expect(view.round.rows.first?.low, 9);
    expect(view.round.finished, [3]);
    expect(view.history.single.contract, TrixContract.queens);
    expect(view.legal, const [PassAction()]);
    for (final action in [
      const ChooseContractAction(TrixContract.king),
      const DoubleAction([PlayingCard(37), PlayingCard(10)]),
    ]) {
      final back = MatchAction.fromJson(action.toJson());
      expect(back, action);
      expect(back.hashCode, action.hashCode);
    }
    expect(() => TrixContract.parse('SANS'), throwsFormatException);
  });

  test('rules read and write the wire, with their match length', () {
    const rules = TrixRules(complex: true, doubling: false, turnSeconds: 45);
    expect(TrixRules.fromJson(rules.toJson()), rules);
    expect(TrixRules.fromJson(null), TrixRules.standard);
    expect(
      TrixRules.fromEngineConfig(const {'complex': false, 'turnTimeoutMs': 15000}).turnSeconds,
      15,
    );
    expect(TrixRules.standard.rounds, 20);
    expect(rules.copyWith(complex: false).isStandard, isFalse);
    expect(GameRules.standardFor(rules.gameType), TrixRules.standard);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Trix table (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);
      late FakeBackend backend;

      setUp(() {
        backend =
            FakeBackend()..seed(
              email: 'mahmoud@lamma.example',
              password: 'pw',
              username: 'mahmoud',
              displayName: 'Mahmoud',
            );
      });

      Future<void> openTable(
        WidgetTester tester,
        Map<String, Object?> view, {
        Size size = const Size(412, 915),
      }) async {
        addTearDown(tester.view.reset);
        backend.match.open(matchId, samplePlayers(), view, roomId: 'room-x');
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
      }

      /// Lets a sent move's wait for an answer run out, so no timer is left.
      Future<void> letMovesTimeOut(WidgetTester tester) async {
        await tester.pump(TableController.answerTimeout);
        await tester.pump(const Duration(seconds: 4));
      }

      testWidgets('the king picks a game the kingdom has left', (tester) async {
        await openTable(
          tester,
          trixView(
            legal: [
              for (final game in ['KING', 'DIAMONDS', 'TRICKS', 'TRIX']) chooseGame(game),
            ],
          ),
        );
        expect(find.byKey(const Key('trix-contract-panel')), findsOneWidget);
        expect(find.text(l10n.trixChooseTitle), findsOneWidget);
        final queens = find.byKey(const Key('trix-game-QUEENS'));
        expect(tester.widget<OutlinedButton>(queens).onPressed, isNull, reason: 'played');
        expect(
          find.descendant(of: queens, matching: find.text(l10n.trixPlayedGame)),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('trix-game-TRIX')));
        await tester.pump();
        expect(backend.match.moves.single['action'], chooseGame('TRIX'));
        await letMovesTimeOut(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Complex offers its two games, and the others wait for the king', (tester) async {
        await openTable(tester, trixView(complex: true, played: const [], turn: 2, king: 2));
        expect(find.byKey(const Key('trix-contract-panel')), findsNothing);
        expect(find.byKey(const Key('trix-choosing')), findsOneWidget);
        expect(find.text(l10n.trixChoosing('Ahmed')), findsOneWidget);
        expect(find.text(l10n.trixKingdomOf('Ahmed')), findsOneWidget);
      });

      testWidgets('a player doubles the K♥ they chose, or nothing', (tester) async {
        await openTable(
          tester,
          trixView(
            phase: 'DOUBLING',
            contract: 'KING',
            played: const [],
            legal: [
              doubleCards(const []),
              doubleCards(const [kingOfHeartsId]),
            ],
          ),
        );
        expect(find.byKey(const Key('trix-double-panel')), findsOneWidget);
        final doubleButton = find.byKey(const Key('trix-double'));
        expect(tester.widget<FilledButton>(doubleButton).onPressed, isNull);
        await tester.tap(find.byKey(const ValueKey('trix-double-card-$kingOfHeartsId')));
        await tester.pump();
        await tester.tap(doubleButton);
        await tester.pump();
        expect(backend.match.moves.single['action'], doubleCards(const [kingOfHeartsId]));
        await letMovesTimeOut(tester);
      });

      testWidgets('"No double" answers with no card', (tester) async {
        await openTable(
          tester,
          trixView(
            phase: 'DOUBLING',
            contract: 'QUEENS',
            played: const [],
            legal: [
              doubleCards(const []),
              doubleCards(const [36]),
              doubleCards(const [49]),
              doubleCards(const [36, 49]),
            ],
          ),
        );
        expect(find.byType(PlayingCardView), findsWidgets);
        await tester.tap(find.byKey(const Key('trix-no-double')));
        await tester.pump();
        expect(backend.match.moves.single['action'], doubleCards(const []));
        await letMovesTimeOut(tester);
      });

      testWidgets('in Trix the rows are on the felt and a card that fits is played', (
        tester,
      ) async {
        await openTable(
          tester,
          trixView(
            phase: 'LAYOUT',
            contract: 'TRIX',
            played: const [],
            rows: const [
              {'low': 11, 'high': 11},
              null,
              null,
              null,
            ],
            legal: [play(card(10, 'c'))],
          ),
        );
        expect(find.byKey(const Key('trix-layout')), findsOneWidget);
        expect(find.byKey(const Key('trix-pass-panel')), findsNothing);
        // Tap to raise, tap again to play, where the card shows: its left edge.
        final ten = find.byKey(ValueKey('hand-card-${card(10, 'c')}'));
        for (var i = 0; i < 2; i++) {
          await tester.tapAt(tester.getTopLeft(ten) + const Offset(8, 40));
          await tester.pump();
        }
        expect(backend.match.moves.single['action'], play(card(10, 'c')));
        await letMovesTimeOut(tester);
      });

      testWidgets('with no card that fits, the player passes', (tester) async {
        await openTable(
          tester,
          trixView(phase: 'LAYOUT', contract: 'TRIX', played: const [], legal: [pass()]),
        );
        await tester.tap(find.byKey(const Key('trix-pass')));
        await tester.pump();
        expect(backend.match.moves.single['action'], pass());
        await letMovesTimeOut(tester);
      });

      testWidgets('the doubled cards and the finishers show on the seats', (tester) async {
        await openTable(
          tester,
          trixView(phase: 'LAYOUT', contract: 'TRIX', turn: 1, king: 2, finished: const [3]),
        );
        expect(find.text(l10n.trixOut(1)), findsWidgets);
        expect(find.text(l10n.trixKingTag), findsWidgets);
      });

      testWidgets('everyone sees which queen was doubled, and by whom, its suit drawn', (
        tester,
      ) async {
        await openTable(
          tester,
          trixView(
            phase: 'PLAYING',
            contract: 'QUEENS',
            turn: 1,
            doubles: [
              {'seat': 2, 'card': 49},
              {'seat': 0, 'card': 36},
            ],
          ),
        );
        final suits = tester
            .widgetList<SuitIcon>(
              find.descendant(
                of: find.byKey(const Key('trix-doubles')),
                matching: find.byType(SuitIcon),
              ),
            )
            .map((icon) => icon.suit);
        expect(suits, [Suit.spades, Suit.hearts]);
        expect(find.textContaining(l10n.trixDoubled, findRichText: true), findsWidgets);
      });

      testWidgets('the results put the best total first', (tester) async {
        await openTable(
          tester,
          trixView(
            status: 'ENDED',
            phase: 'ENDED',
            turn: null,
            totals: const [320, -40, 100, 10],
            ranking: [
              {'seat': 0, 'total': 320, 'place': 1},
              {'seat': 2, 'total': 100, 'place': 2},
              {'seat': 3, 'total': 10, 'place': 3},
              {'seat': 1, 'total': -40, 'place': 4},
            ],
          ),
        );
        await tester.pumpAndSettle(const Duration(seconds: 5));
        expect(find.byType(ResultsView), findsOneWidget);
        expect(find.text(l10n.resultsYouWon), findsOneWidget);
      });
    });
  }
}
