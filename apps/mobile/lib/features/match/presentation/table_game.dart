import 'package:flutter/material.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';

/// How strongly a seat's badge stands out; the table's look gives each tone its colours.
enum SeatTone {
  /// What a seat took, or that it passed.
  quiet,

  /// What a seat said that no longer leads.
  said,

  /// The highest call so far, or the contract.
  leading,
}

/// What a seat's badge says, and how strongly.
typedef SeatBadge = ({InlineSpan text, SeatTone tone});

/// The part of the match results that depends on the game; `won`: the player is among the winners.
typedef GameResults = ({bool won, String title, List<Widget> body, String rematchLabel});

/// What one game adds to the shared table. The table itself (seats, hand, trick, timer, voice,
/// chat, stickers, leaving, reconnecting, rematch) is the same in every game; a new game
/// implements this and joins `tableGameOf`.
abstract class TableGame {
  const TableGame();

  /// The scores beside the players and the strip of earlier rounds (M8, behind the new look's flag).
  LiveScores get live;

  /// How far below the top the voice card and short messages float: under whatever the game shows
  /// at the top.
  double overlayTop(BuildContext context) => 64;

  /// The chips beside the leave button: the round, the trump…
  List<Widget> headerChips(BuildContext context, TableState table);

  /// A line under the header, across the table.
  Widget? strip(BuildContext context, TableState table) => null;

  /// What [seat] said or took, under its name.
  SeatBadge? seatBadge(AppLocalizations l10n, TableState table, int seat);

  /// What the player said or took, on the felt under their hand.
  InlineSpan? myStatus(AppLocalizations l10n, TableState table) =>
      seatBadge(l10n, table, table.view.seat)?.text;

  /// What [seat] is to the player ("Partner"), on its picture.
  String? seatTag(AppLocalizations l10n, TableState table, int seat) => null;

  /// The choices of the player's own turn, when it is more than playing a card.
  Widget? movePanel(BuildContext context, TableState table, ValueChanged<MatchAction> onAct);

  /// The middle of the felt before the cards are played.
  Widget centre(BuildContext context, TableState table);

  /// The result of the round just scored.
  Widget roundScore(TableState table, {required int secondsLeft});

  /// Opens the score sheet.
  Future<void> showScores(BuildContext context, TableState table);

  /// Who won, and by what.
  GameResults results(AppLocalizations l10n, TableState table);
}
