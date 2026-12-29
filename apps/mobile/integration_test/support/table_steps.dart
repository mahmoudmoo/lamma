import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'pump_until.dart';

/// From Home: a new room of [game] (its wire name).
Future<void> openRoom(WidgetTester tester, String game) async {
  await tester.tap(find.byKey(const Key('home-new-room')));
  final choice = find.byKey(Key('game-$game'));
  await pumpUntilFound(tester, choice);
  await tester.pump(const Duration(milliseconds: 400)); // the sheet slides in
  await tester.tap(choice);
}

/// In the lobby: a bot in every other seat, then the match starts.
Future<void> startWithBots(WidgetTester tester, AppLocalizations l10n) async {
  for (final seat in [1, 2, 3]) {
    await tester.ensureVisible(find.byKey(ValueKey('seat-$seat')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ValueKey('seat-$seat')));
    await pumpUntilFound(tester, find.byKey(const Key('seat-add-bot')));
    await tester.pump(const Duration(milliseconds: 400)); // the sheet slides in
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
}

/// Plays the first legal card: a tap raises it, another plays it. On a slow machine the turn clock
/// can run out in between; the server has then played for the player and the card may be gone.
Future<void> playFirstLegalCard(WidgetTester tester, MatchView view) async {
  final card = view.legal.whereType<PlayCardAction>().first.card;
  final finder = find.byKey(ValueKey('hand-card-${card.id}'));
  if (finder.evaluate().isEmpty) return;
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 100));
  if (finder.evaluate().isNotEmpty) await tester.tap(finder);
}
