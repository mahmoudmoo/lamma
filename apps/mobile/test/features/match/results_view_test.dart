import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fonts.dart';
import '../../helpers/minus_sign.dart';
import '../friends/friends_test_helpers.dart';
import 'match_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Results (${locale.languageCode})', () {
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

      List<Map<String, Object?>> standings(List<(int, int, int)> rows) => [
        for (final (seat, total, place) in rows) {'seat': seat, 'total': total, 'place': place},
      ];

      Map<String, Object?> ended({
        required List<Map<String, Object?>> ranking,
        List<Object?>? history,
      }) => viewJson(
        status: 'ENDED',
        phase: 'ENDED',
        turn: null,
        totals: [
          for (var s = 0; s < 4; s++) ranking.firstWhere((r) => r['seat'] == s)['total']! as int,
        ],
        ranking: ranking,
        history: history ?? const [],
      );

      /// Signs in (as [email]) and opens the finished match, played in [roomId].
      Future<void> openResults(
        WidgetTester tester,
        Map<String, Object?> view, {
        String roomId = 'room-x',
        String email = 'mahmoud@lamma.example',
      }) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        backend.match.open(matchId, samplePlayers(), view, roomId: roomId);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: email,
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
        expect(find.byType(ResultsView), findsOneWidget);
      }

      final twoRounds = [
        roundRecord(roundNumber: 1),
        roundRecord(
          roundNumber: 2,
          scores: [
            seatScore(0, 'estimator', 2, 3, [row('missed', -1)]),
            seatScore(1, 'caller', 6, 6, [row('exact', 16), row('caller', 10)]),
            seatScore(2, 'estimator', 3, 3, [row('exact', 13)]),
            seatScore(3, 'with', 1, 1, [row('exact', 11)]),
          ],
        ),
      ];

      testWidgets('Dec 31: the player sees their place and the rating and coins it earned', (
        tester,
      ) async {
        await openResults(
          tester,
          ended(ranking: standings([(0, 24, 1), (3, 10, 2), (2, 9, 3), (1, 49, 4)])),
        );
        expect(
          find.text(l10n.resultsReward(l10n.placeKing, ltrIsolate('+3'), ltrIsolate('+10'))),
          findsOneWidget,
        );
      });

      testWidgets('Dec 31: the Koz loses rating and earns no coins', (tester) async {
        await openResults(
          tester,
          ended(ranking: standings([(1, 24, 1), (3, 10, 2), (2, 9, 3), (0, -5, 4)])),
        );
        expect(
          find.text(
            l10n.resultsReward(l10n.placeKoz, ltrIsolate(signedPoints(-3)), ltrIsolate('0')),
          ),
          findsOneWidget,
        );
      });

      testWidgets('the player won: the podium, their best round and how often they made it', (
        tester,
      ) async {
        await openResults(
          tester,
          ended(
            ranking: standings([(0, 24, 1), (3, 10, 2), (2, 9, 3), (1, 49, 4)]),
            history: twoRounds,
          ),
        );
        expect(find.text(l10n.resultsOver(2)), findsOneWidget);
        expect(find.text(l10n.resultsYouWon), findsOneWidget);
        expect(find.text(l10n.resultsNameTotal(l10n.tableYou, ltrIsolate('24'))), findsOneWidget);
        expect(find.text(l10n.resultsNameTotal('Sara', ltrIsolate('10'))), findsOneWidget);
        // Second at the start, first in the middle, third at the end, fourth under them.
        final first = tester.getCenter(find.byKey(const ValueKey('standing-0'))).dx;
        final second = tester.getCenter(find.byKey(const ValueKey('standing-3'))).dx;
        final third = tester.getCenter(find.byKey(const ValueKey('standing-2'))).dx;
        final rtl = locale.languageCode == 'ar';
        expect(rtl ? second > first && first > third : second < first && first < third, isTrue);
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('standing-1'))).dy,
          greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('standing-0'))).dy - 1),
        );
        expect(find.text(l10n.resultsBestRoundValue(1, ltrIsolate('+25'))), findsOneWidget);
        expect(find.text(l10n.resultsMadeItValue(1, 2)), findsOneWidget);
        // Not in the room any more: only the way home.
        expect(find.byKey(const Key('results-rematch')), findsNothing);
        expect(find.byKey(const Key('results-back-to-room')), findsNothing);
        await tester.tap(find.byKey(const Key('match-back-home')));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('a negative total has its minus sign before the number, everywhere', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await openResults(
          tester,
          ended(ranking: standings([(3, 24, 1), (0, -1, 2), (1, -12, 3), (2, -30, 4)])),
        );
        // After an Arabic name, a bare minus sign would be drawn after its number.
        for (final (seat, name, total) in [
          (0, l10n.tableYou, '1'),
          (1, l10n.tableBotName(1), '12'),
        ]) {
          final sentence = l10n.resultsNameTotal(name, ltrIsolate('\u2212$total'));
          expect(find.text(sentence), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp(RegExp.escape(sentence))), findsOneWidget);
          expectMinusFirst(tester, find.byKey(ValueKey('standing-$seat')));
        }
        expect(find.text('\u221230'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('\u221230')), findsOneWidget);
        expectMinusFirst(tester, find.byKey(const ValueKey('standing-2')));
        expect(find.textContaining('-'), findsNothing, reason: 'a hyphen is not a minus sign');
        handle.dispose();
      });

      testWidgets('someone else won', (tester) async {
        await openResults(
          tester,
          ended(ranking: standings([(3, 90, 1), (0, 40, 2), (2, 30, 3), (1, 10, 4)])),
        );
        expect(find.text(l10n.resultsWon('Sara')), findsOneWidget);
        expect(find.byKey(const Key('results-best-round')), findsNothing);
      });

      testWidgets('a tie for first names everyone who shares it', (tester) async {
        await openResults(
          tester,
          ended(ranking: standings([(0, 60, 1), (2, 60, 1), (3, 60, 1), (1, 10, 4)])),
        );
        final comma = locale.languageCode == 'ar' ? '، ' : ', ';
        expect(
          find.text(l10n.resultsTie(l10n.resultsAnd('${l10n.tableYou}${comma}Ahmed', 'Sara'))),
          findsOneWidget,
        );
        expect(joinNames(l10n, ['A']), 'A');
        expect(joinNames(l10n, ['A', 'B']), l10n.resultsAnd('A', 'B'));
      });

      testWidgets('the host asks for a rematch and waits in the lobby', (tester) async {
        final guest = backend.seed(
          email: 'sara@lamma.example',
          password: 'pw',
          displayName: 'Sara',
        );
        final roomId = backend.rooms.openRoomAs(me);
        backend.rooms
          ..joinAs(guest, roomId)
          ..finishMatch(roomId);
        await openResults(
          tester,
          ended(ranking: standings([(0, 24, 1), (3, 10, 2), (2, 9, 3), (1, 4, 4)])),
          roomId: roomId,
        );
        expect(find.byKey(const Key('results-back-to-room')), findsNothing);
        await tester.tap(find.byKey(const Key('results-rematch')));
        await tester.pump();
        await tester.pump();
        expect(backend.rooms.received.last.$1, 'room:rematch');
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.byKey(const Key('lobby-rematch')), findsOneWidget);
      });

      testWidgets('a refused rematch says why and stays on the results', (tester) async {
        final roomId = backend.rooms.openRoomAs(me);
        backend.rooms.finishMatch(roomId);
        await openResults(
          tester,
          ended(ranking: standings([(0, 24, 1), (3, 10, 2), (2, 9, 3), (1, 4, 4)])),
          roomId: roomId,
        );
        backend.rooms.failNext = AppErrorCode.notHost;
        await tester.tap(find.byKey(const Key('results-rematch')));
        await tester.pumpAndSettle();
        expect(find.byType(ResultsView), findsOneWidget);
        expect(find.text(l10n.roomErrorNotHost), findsOneWidget);
      });

      testWidgets('a guest sees the rematch waiting and goes back to the room', (tester) async {
        final host = backend.seed(email: 'sara@lamma.example', password: 'pw', displayName: 'Sara');
        final roomId = backend.rooms.openRoomAs(host);
        backend.rooms
          ..joinAs(me, roomId)
          ..finishMatch(roomId);
        await openResults(
          tester,
          ended(ranking: standings([(3, 90, 1), (0, 40, 2), (2, 30, 3), (1, 10, 4)])),
          roomId: roomId,
        );
        expect(find.byKey(const Key('results-rematch')), findsNothing);
        expect(find.byKey(const Key('results-rematch-wait')), findsNothing);
        backend.rooms.rematchAs(host);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('results-rematch-wait')), findsOneWidget);
        await tester.tap(find.byKey(const Key('results-back-to-room')));
        await tester.pump();
        await tester.pump();
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.byKey(const Key('lobby-rematch')), findsOneWidget);
      });

      testWidgets('when the next match starts, the results open it', (tester) async {
        final host = backend.seed(email: 'sara@lamma.example', password: 'pw', displayName: 'Sara');
        final roomId = backend.rooms.openRoomAs(host);
        backend.rooms
          ..joinAs(me, roomId)
          ..finishMatch(roomId);
        await openResults(
          tester,
          ended(ranking: standings([(3, 90, 1), (0, 40, 2), (2, 30, 3), (1, 10, 4)])),
          roomId: roomId,
        );
        backend.rooms.socket!.serverSends('match:starting', {
          'roomId': roomId,
          'matchId': 'match-next',
        });
        await tester.pumpAndSettle();
        expect(tester.widget<TableScreen>(find.byType(TableScreen)).matchId, 'match-next');
      });
    });
  }
}
