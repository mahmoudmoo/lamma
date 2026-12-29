import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/scripted_player.dart';
import 'support/table_steps.dart';
import 'support/test_app.dart';

/// LAM-61 journey, in the real app on Chrome against the real API and Postgres: a player opens a
/// room, fills it with three bots and plays a whole round from the table — calling (or passing),
/// estimating and playing every card — until the round is over. Its scores are on the table itself,
/// and the strip of earlier rounds has them too, with the deal checked (LAM-81).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('you and three bots play a full round', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final me = await ScriptedPlayer.signUp(
      email: 'table$stamp@lamma.example',
      username: 'table_${stamp % 100000000}',
      displayName: 'Table Player',
    );
    addTearDown(me.dispose);
    final store = MemorySecureStore();
    await store.write(RefreshTokenStorage.key, me.session.refreshToken);
    final app = await TestApp.launch(tester, store: store);
    await pumpUntilFound(tester, find.byKey(const Key('home-name')));

    // A room with three bots.
    await openRoom(tester, 'ESTIMATION');
    await pumpUntilFound(tester, find.text(l10n.lobbyTitle('Table Player')));
    await startWithBots(tester, l10n);
    expect(find.text(l10n.tableRound(1, 18)), findsOneWidget);
    final matchId = tester.widget<TableScreen>(find.byType(TableScreen)).matchId;

    TableState? table() => app.container.read(tableControllerProvider(matchId)).valueOrNull;

    // Play until the round is over: pass in the call phase (a bot calls, or the cards are
    // dealt again), take the first number the rules allow, and play the first legal card.
    var cardsPlayed = 0;
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    final result = find.byKey(const Key('round-over'));
    while (result.evaluate().isEmpty) {
      if (DateTime.now().isAfter(deadline)) {
        fail('The round is not over after 4 minutes. On screen: ${visibleTexts()}');
      }
      await tester.pump(const Duration(milliseconds: 200));
      final state = table();
      if (state == null || state.pending != null || !state.view.myTurn) continue;
      final legal = state.view.legal;
      switch (state.view.round.phase) {
        case RoundPhase.calling when find.byKey(const Key('call-pass')).evaluate().isNotEmpty:
          await tester.tap(find.byKey(const Key('call-pass')));
        case RoundPhase.estimating
            when find.byKey(const Key('estimate-panel')).evaluate().isNotEmpty:
          final tricks = legal.whereType<EstimateAction>().first.tricks;
          await tester.tap(find.byKey(Key('estimate-$tricks')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('estimate-submit')));
        case RoundPhase.playing:
          await playFirstLegalCard(tester, state.view);
          cardsPlayed++;
        case _:
          break; // the panel is still on its way, or nobody plays
      }
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Every card of the hand went down, and every seat has its points.
    expect(cardsPlayed, 13);
    for (var seat = 0; seat < 4; seat++) {
      expect(find.byKey(ValueKey('seat-score-$seat')), findsOneWidget);
    }
    final totals = (table()!.view as EstimationMatchView).totals;
    await tester.tap(find.byKey(const Key('score-strip-tab')));
    await pumpUntilFound(tester, find.byKey(const ValueKey('strip-round-1')));
    for (var seat = 0; seat < 4; seat++) {
      final shown = tester.widget<Text>(find.byKey(ValueKey('strip-total-$seat'))).data;
      expect(shown, pointsText(totals[seat]));
    }
    expect(find.byKey(const Key('deal-verified')), findsOneWidget);
  });
}
