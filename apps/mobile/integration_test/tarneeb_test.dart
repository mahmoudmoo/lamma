import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/scripted_player.dart';
import 'support/table_steps.dart';
import 'support/test_app.dart';

/// LAM-76 journey, in the real app on Chrome against the real API and Postgres: a player and three
/// bots play a whole Tarneeb match from the table, to the team that won it, and then read it back
/// round by round in the history.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('you and three bots play a full Tarneeb match', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final me = await ScriptedPlayer.signUp(
      email: 'tarneeb$stamp@lamma.example',
      username: 'tarneeb_${stamp % 100000000}',
      displayName: 'Tarneeb Player',
    );
    addTearDown(me.dispose);
    // Their own default rules: the lowest target, so the match takes a few rounds, not twenty.
    const rules = TarneebRules(targetScore: TarneebRules.minTargetScore);
    await me.rules.saveDefault(rules);
    final store = MemorySecureStore();
    await store.write(RefreshTokenStorage.key, me.session.refreshToken);
    final app = await TestApp.launch(tester, store: store);
    await pumpUntilFound(tester, find.byKey(const Key('home-name')));

    await openRoom(tester, 'TARNEEB');
    await pumpUntilFound(tester, find.byKey(const Key('lobby-teams')));
    await startWithBots(tester, l10n);
    final matchId = tester.widget<TableScreen>(find.byType(TableScreen)).matchId;
    expect(find.text(l10n.tarneebPartner), findsOneWidget);

    TableState? table() => app.container.read(tableControllerProvider(matchId)).valueOrNull;

    // Bid the lowest bid allowed when the partner has not bid, else pass; play the first legal card.
    var bids = 0;
    var roundScores = 0;
    var scoreOnScreen = false;
    final deadline = DateTime.now().add(const Duration(minutes: 12));
    while (find.byKey(const Key('match-over')).evaluate().isEmpty) {
      if (DateTime.now().isAfter(deadline)) {
        fail('The match did not end in 12 minutes. On screen: ${visibleTexts()}');
      }
      await tester.pump(const Duration(milliseconds: 150));
      final scored = find.byKey(const Key('round-score')).evaluate().isNotEmpty;
      if (scored && !scoreOnScreen) {
        roundScores++;
        for (final team in [0, 1]) {
          expect(find.byKey(ValueKey('round-score-team-$team')), findsOneWidget);
        }
      }
      scoreOnScreen = scored;
      final state = table();
      if (state == null || state.pending != null || !state.view.myTurn) continue;
      final view = state.view as TarneebMatchView;
      switch (view.round.phase) {
        case RoundPhase.bidding when find.byKey(const Key('bid-panel')).evaluate().isNotEmpty:
          final canBid = view.legal.any((move) => move is BidAction);
          final bid = canBid && view.round.seats[partnerOf(view.seat)].lastBid == null;
          await tester.tap(find.byKey(Key(bid ? 'bid-submit' : 'bid-pass')));
          if (bid) bids++;
        case RoundPhase.playing:
          await playFirstLegalCard(tester, view);
        case _:
          break; // the panel is still on its way, or nobody plays
      }
      await tester.pump(const Duration(milliseconds: 150));
    }

    // One team reached the target and is named the winner; every earlier round showed its score.
    final last = table()!.view as TarneebMatchView;
    expect(bids, greaterThan(0));
    expect(roundScores, last.history.length - 1);
    final mine = last.totals[last.myTeam];
    final others = last.totals[last.otherTeam];
    expect(mine > others ? mine : others, greaterThanOrEqualTo(rules.targetScore));
    expect(
      find.text(mine > others ? l10n.tarneebYourTeamWon : l10n.tarneebOtherTeamWon),
      findsOneWidget,
    );

    // The same match in the history: both teams, and its first deal checked.
    app.container.read(routerProvider).go('/history/$matchId');
    await pumpUntilFound(tester, find.byKey(const ValueKey('detail-team-0')));
    expect(find.byKey(const ValueKey('detail-team-1')), findsOneWidget);
    final check = find.byKey(const ValueKey('check-deal-1'));
    await tester.scrollUntilVisible(check, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(check);
    await pumpUntilFound(tester, find.text(l10n.tableDealVerified));
  });
}
