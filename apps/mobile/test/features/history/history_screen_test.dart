import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/history/domain/history_models.dart';
import 'package:lamma/features/history/presentation/history_screen.dart';
import 'package:lamma/features/history/presentation/match_detail_screen.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/minus_sign.dart';
import '../friends/friends_test_helpers.dart';
import '../match/match_fixtures.dart';

const _salt = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';
const _commitment = 'ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7';

MatchSummary summary(String id, {int place = 1, int total = 80, int day = 18}) => MatchSummary(
  id: id,
  endedAt: DateTime.utc(2026, 12, day, 20),
  players: samplePlayers(),
  standings: [
    Standing(0, total, place),
    const Standing(1, 30, 2),
    const Standing(2, 20, 3),
    const Standing(3, 10, 4),
  ],
  mySeat: 0,
  myPlace: place,
);

HistoryRound round(
  int number, {
  int? caller = 3,
  Bid? contract = const Bid(5, Trump.hearts),
  bool revealed = true,
  bool tampered = false,
  bool scored = true,
}) => HistoryRound(
  number: number,
  dealer: 0,
  commitment: _commitment,
  deckOrder: revealed ? [for (var i = 0; i < 52; i++) tampered ? 51 - i : i] : null,
  salt: revealed ? _salt : null,
  caller: caller,
  contract: contract,
  estimates: scored ? [3, null, 4, 5] : null,
  tricks: scored ? [3, 1, 4, 5] : null,
  scores: scored ? [13, -1, 14, 25] : null,
);

MatchDetail detail({List<Standing>? standings, List<HistoryRound> rounds = const []}) =>
    MatchDetail(
      id: 'm-1',
      roomId: 'room-1',
      startedAt: DateTime.utc(2026, 12, 18, 19),
      endedAt: standings == null ? null : DateTime.utc(2026, 12, 18, 20),
      players: samplePlayers(),
      standings: standings,
      mySeat: 0,
      rounds: rounds,
    );

MatchSummary tarneebSummary(String id, {int place = 1}) => MatchSummary(
  id: id,
  endedAt: DateTime.utc(2026, 12, 18, 20),
  players: samplePlayers(),
  standings: const [Standing(0, 33, 1), Standing(2, 33, 1), Standing(1, 8, 3), Standing(3, 8, 3)],
  mySeat: 0,
  myPlace: place,
  gameType: GameType.tarneeb,
);

/// A made bid, a missed one, a deal everyone passed and one never revealed, as the API sends them.
MatchDetail tarneebDetail() => MatchDetail.fromJson({
  'id': 'm-1',
  'roomId': 'room-1',
  'gameType': 'TARNEEB',
  'startedAt': '2026-12-18T19:00:00Z',
  'endedAt': '2026-12-18T20:00:00Z',
  'players': [
    for (final (seat, name) in const ['Mahmoud', null, 'Ahmed', 'Sara'].indexed)
      {
        'seat': seat,
        'user':
            name == null
                ? null
                : {'id': 'u-$seat', 'username': 'u$seat', 'displayName': name, 'avatarUrl': null},
        'botLevel': name == null ? 'NORMAL' : null,
      },
  ],
  'standings': [
    for (final (seat, total, place) in const [(0, 33, 1), (2, 33, 1), (1, 8, 3), (3, 8, 3)])
      {'seat': seat, 'total': total, 'place': place},
  ],
  'mySeat': 0,
  'rules': TarneebRules.standard.toJson(),
  'rounds': [
    for (final (number, buyer, tricks, scores) in const [
      (1, 0, [9, 4], [9, 0]),
      (2, 3, [7, 6], [7, -8]),
      (3, null, null, null),
      (4, null, null, null),
    ])
      {
        'number': number,
        'dealer': 3,
        'commitment': _commitment,
        'deckOrder': number == 4 ? null : [for (var i = 0; i < 52; i++) i],
        'salt': number == 4 ? null : _salt,
        'call': buyer == null ? null : {'buyer': buyer, 'contract': bid(8, 'spades')},
        'tricks': tricks,
        'scores': scores,
      },
  ],
});

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('History (${locale.languageCode})', () {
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

      /// Signs in and opens the history from the profile.
      Future<void> openHistory(WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        await tester.tap(find.byKey(const Key('nav-profile')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('profile-history')));
        await tester.pumpAndSettle();
        expect(find.byType(HistoryScreen), findsOneWidget);
      }

      testWidgets('lists finished matches and loads more on request', (tester) async {
        backend.match.history.addAll([
          summary('m-1'),
          summary('m-2', place: 3, total: -4, day: 17),
          summary('m-3', place: 2, day: 16),
        ]);
        await openHistory(tester);
        expect(find.byKey(const ValueKey('history-m-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('history-m-3')), findsNothing);
        expect(find.text(l10n.historyPlace(3)), findsOneWidget);
        expect(find.text('\u22124'), findsOneWidget);
        expectMinusFirst(tester, find.byKey(const ValueKey('history-m-2')));
        expect(find.text('Ahmed, Sara, ${l10n.tableBotName(1)}'), findsNothing);
        final comma = locale.languageCode == 'ar' ? '، ' : ', ';
        expect(find.text('${l10n.tableBotName(1)}${comma}Ahmed${comma}Sara'), findsNWidgets(2));

        await tester.tap(find.byKey(const Key('history-more')));
        await tester.pumpAndSettle();
        expect(backend.match.pagesAsked, [null, '2']);
        expect(find.byKey(const ValueKey('history-m-3')), findsOneWidget);
        expect(find.byKey(const Key('history-more')), findsNothing);
      });

      testWidgets('a page that fails to load more can be tried again', (tester) async {
        backend.match.history.addAll([summary('m-1'), summary('m-2'), summary('m-3')]);
        await openHistory(tester);
        backend.match.failNext = const AppFailure(code: AppErrorCode.network);
        await tester.tap(find.byKey(const Key('history-more')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.historyLoadFailed), findsOneWidget);
        expect(find.text(l10n.actionRetry), findsOneWidget);
        await tester.tap(find.byKey(const Key('history-more')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('history-m-3')), findsOneWidget);
      });

      testWidgets('no matches yet', (tester) async {
        await openHistory(tester);
        expect(find.byKey(const Key('history-empty')), findsOneWidget);
        expect(find.text(l10n.historyEmpty), findsOneWidget);
      });

      testWidgets('a failed load offers to try again', (tester) async {
        backend.match
          ..history.add(summary('m-1'))
          ..failNext = const AppFailure(code: AppErrorCode.network);
        await openHistory(tester);
        expect(find.text(l10n.historyLoadFailed), findsOneWidget);
        await tester.tap(find.byKey(const Key('history-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('history-m-1')), findsOneWidget);
      });

      testWidgets('a match round by round, and each deal checked against its code', (tester) async {
        backend.match
          ..history.add(summary('m-1'))
          ..details['m-1'] = detail(
            standings: const [
              Standing(3, 90, 1),
              Standing(0, 40, 2),
              Standing(2, 40, 2),
              Standing(1, -5, 4),
            ],
            rounds: [
              round(1),
              round(2, tampered: true),
              round(3, caller: null, contract: null),
              round(4, revealed: false, scored: false, caller: null, contract: null),
            ],
          );
        await openHistory(tester);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();
        expect(find.byType(MatchDetailScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('detail-standing-3')), findsOneWidget);
        expect(find.text('\u22125'), findsOneWidget);
        expectMinusFirst(tester, find.byKey(const ValueKey('detail-standing-1')));
        expect(find.text('+25'), findsWidgets);
        expect(find.text('–'), findsWidgets);

        await tester.tap(find.byKey(const ValueKey('check-deal-1')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableDealVerified), findsOneWidget);

        await tester.scrollUntilVisible(find.byKey(const ValueKey('check-deal-2')), 200);
        await tester.tap(find.byKey(const ValueKey('check-deal-2')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableDealFailed), findsOneWidget);

        await tester.scrollUntilVisible(find.text(l10n.historyAllPassed), 200);
        expect(find.text(l10n.historyAllPassed), findsOneWidget);

        await tester.scrollUntilVisible(find.text(l10n.historyNotRevealed), 200);
        expect(find.byKey(const ValueKey('check-deal-4')), findsNothing);
      });

      testWidgets('a Tarneeb match: won with whom, against whom', (tester) async {
        backend.match.history.addAll([tarneebSummary('m-1'), tarneebSummary('m-2', place: 3)]);
        await openHistory(tester);
        final others = l10n.resultsAnd(l10n.tableBotName(1), 'Sara');
        expect(find.text(l10n.historyWithAgainst('Ahmed', others)), findsNWidgets(2));
        expect(find.text(l10n.historyWon), findsOneWidget);
        expect(find.text(l10n.historyLost), findsOneWidget);
        expect(find.textContaining(l10n.gameTarneeb), findsNWidgets(2));
      });

      testWidgets('a Tarneeb match round by round, per team, each deal checked', (tester) async {
        backend.match
          ..history.add(tarneebSummary('m-1'))
          ..details['m-1'] = tarneebDetail();
        await openHistory(tester);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();

        // Two teams, the winners first.
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('detail-team-0'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('detail-team-1'))).dy),
        );
        expect(find.byKey(const ValueKey('detail-standing-0')), findsNothing);
        expect(find.text('33'), findsOneWidget);

        Finder inRound(int round, String text) =>
            find.descendant(of: find.byKey(ValueKey('round-$round')), matching: find.text(text));
        expect(inRound(1, '+9'), findsOneWidget);
        expect(find.textContaining(l10n.tarneebYouMade('8 \uFFFC')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('check-deal-1')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableDealVerified), findsOneWidget);

        await tester.scrollUntilVisible(find.byKey(const ValueKey('check-deal-2')), 200);
        expect(inRound(2, '−8'), findsOneWidget);
        expect(find.textContaining(l10n.tarneebMissed('Sara', '8 \uFFFC')), findsOneWidget);
        await tester.scrollUntilVisible(find.text(l10n.historyAllPassed), 200);
        await tester.scrollUntilVisible(find.text(l10n.historyNotRevealed), 200);
        expect(find.byKey(const ValueKey('check-deal-4')), findsNothing);

        await tester.scrollUntilVisible(find.byKey(const Key('rules-link')), -200);
        await tester.tap(find.byKey(const Key('rules-link')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('rules-targetScore-value'))).data,
          '31',
        );
      });

      testWidgets('a match that never reached its end', (tester) async {
        backend.match
          ..history.add(summary('m-1'))
          ..details['m-1'] = detail();
        await openHistory(tester);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('match-unfinished')), findsOneWidget);

        // Its rules can't be read: the link says so.
        await tester.tap(find.byKey(const Key('rules-link')));
        await tester.pump();
        expect(find.text(l10n.rulesUnknown), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 5));
      });

      testWidgets('the rules a match was played by', (tester) async {
        backend.match
          ..history.add(summary('m-1'))
          ..details['m-1'] = MatchDetail(
            id: 'm-1',
            roomId: 'room-1',
            startedAt: DateTime.utc(2026, 12, 18, 19),
            endedAt: null,
            players: samplePlayers(),
            standings: null,
            mySeat: 0,
            rounds: const [],
            rules: const RoomRules(rounds: 9, dashCall: false),
          );
        await openHistory(tester);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rules-link')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rules-sheet')), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('rules-rounds-value'))).data, '9');
        expect(find.text(l10n.rulesHouse), findsOneWidget);
        expect(find.byKey(const Key('rules-save')), findsNothing);
        expect(find.byKey(const Key('rules-maxDash-value')), findsNothing);
      });

      testWidgets('a match of a game this version does not have says to update', (tester) async {
        backend.match.history.add(summary('m-1'));
        await openHistory(tester);
        backend.match.failNext = const AppFailure(code: AppErrorCode.appUpdateRequired);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.errorAppUpdateRequired), findsOneWidget);
      });

      testWidgets('a match that fails to load can be tried again', (tester) async {
        backend.match
          ..history.add(summary('m-1'))
          ..details['m-1'] = detail();
        await openHistory(tester);
        backend.match.failNext = const AppFailure(code: AppErrorCode.network);
        await tester.tap(find.byKey(const ValueKey('history-m-1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('history-failed')), findsOneWidget);
        await tester.tap(find.byKey(const Key('history-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('match-detail')), findsOneWidget);
      });
    });
  }
}
