import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/scripted_player.dart';
import 'support/test_app.dart';

/// LAM-61 journey, in the real app on Chrome against the real API and Postgres: a player opens a
/// room, fills it with three bots and plays a whole round from the table — calling (or passing),
/// estimating and playing every card — until the round's result shows with its deal checked.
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
    await tester.tap(find.byKey(const Key('home-new-room')));
    await pumpUntilFound(tester, find.text(l10n.lobbyTitle('Table Player')));
    for (final seat in [1, 2, 3]) {
      await tester.ensureVisible(find.byKey(ValueKey('seat-$seat')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(ValueKey('seat-$seat')));
      await pumpUntilFound(tester, find.byKey(const Key('seat-add-bot')));
      await tester.tap(find.byKey(const Key('seat-add-bot')));
      await pumpUntilFound(
        tester,
        find.descendant(
          of: find.byKey(ValueKey('seat-$seat')),
          matching: find.text(l10n.lobbyBotNormal),
        ),
      );
    }
    await pumpUntilFound(
      tester,
      find.byWidgetPredicate(
        (widget) =>
            widget is FilledButton &&
            widget.key == const Key('lobby-start') &&
            widget.onPressed != null,
      ),
    );
    await tester.tap(find.byKey(const Key('lobby-start')));
    await pumpUntilFound(tester, find.byKey(const Key('table-round')));
    expect(find.text(l10n.tableRound(1, 18)), findsOneWidget);
    final matchId = tester.widget<TableScreen>(find.byType(TableScreen)).matchId;

    TableState? table() => app.container.read(tableControllerProvider(matchId)).valueOrNull;

    // Play until the round's result shows: pass in the call phase (a bot calls, or the cards are
    // dealt again), take the first number the rules allow, and play the first legal card.
    var cardsPlayed = 0;
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    while (find.byKey(const Key('round-score')).evaluate().isEmpty) {
      if (DateTime.now().isAfter(deadline)) {
        fail('No round result after 4 minutes. On screen: ${visibleTexts()}');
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
          final card = legal.whereType<PlayCardAction>().first.card;
          final finder = find.byKey(ValueKey('hand-card-${card.id}'));
          await tester.tap(finder);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(finder);
          cardsPlayed++;
        case RoundPhase.calling || RoundPhase.estimating || RoundPhase.redeal || RoundPhase.ended:
          break;
      }
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Every card of the hand went down, and the result explains the round.
    expect(cardsPlayed, 13);
    expect(find.text(l10n.tableRoundResult), findsOneWidget);
    for (var seat = 0; seat < 4; seat++) {
      expect(find.byKey(ValueKey('round-score-row-$seat')), findsOneWidget);
    }
    expect(find.byKey(const Key('deal-verified')), findsOneWidget);
  });
}
