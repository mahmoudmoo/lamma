import 'package:flutter/widgets.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// Every scored round of the match in columns, for the strip at the top of the table.
@immutable
class ScoreGrid {
  const ScoreGrid({
    required this.headings,
    required this.flex,
    required this.rounds,
    required this.totals,
  });

  /// What each column after the round's number is: a seat, a team, the bid.
  final List<String> headings;

  /// How wide those columns are to each other; the round's number takes 10.
  final List<int> flex;
  final List<ScoreGridRow> rounds;

  /// One per heading, as text.
  final List<String> totals;
}

/// One scored round of a [ScoreGrid].
@immutable
class ScoreGridRow {
  const ScoreGridRow({required this.number, required this.points, this.bid, this.bidLabel});

  final int number;

  /// The points of each score column.
  final List<int> points;

  /// What was bid and by whom, in the first column of a game that has one.
  final InlineSpan? bid;

  /// [bid] for a screen reader.
  final String? bidLabel;
}

/// What a seat bid and what it has won so far, in big numbers while the cards are played (LAM-93).
@immutable
class SeatCount {
  const SeatCount({required this.won, this.label, this.bid, this.target});

  /// Over the bid: "Bid", or "Call" with the trump for the caller. Null with no [bid].
  final InlineSpan? label;

  /// The number bid, or a word for it ("Dash"); null for a seat that bid nothing (Tarneeb's other
  /// team).
  final String? bid;

  /// Tricks won so far.
  final int won;

  /// How many tricks the bid needs, one dot each; null or 0 for none.
  final int? target;
}

/// "Call ♥": a word over a count, with the trump drawn after it.
InlineSpan countLabel(String word, AppLocalizations l10n, Trump trump) => TextSpan(
  children: [TextSpan(text: '$word '), trumpSpan(l10n, trump, iconSize: 12, onDark: true)],
);

/// What a game says about its scores while the cards are on the table: a number beside every
/// player instead of a result screen after each round.
abstract class LiveScores {
  const LiveScores();

  /// Under the bar at the top: the round and its trump.
  ///
  /// [inBar]: up in the bar of a phone held sideways, where it is shrunk to fit: one line, at a
  /// width of its own (Dec 30).
  Widget header(BuildContext context, TableState table, {bool inBar = false});

  /// How far below the top the voice card and short messages float: under [header].
  double overlayTop(BuildContext context);

  /// The total beside [seat]: the player's own, or their team's.
  int total(TableState table, int seat);

  /// [seat]'s points in the last scored round.
  int points(TableState table, int seat);

  /// Whether [seat] took what it said in the last scored round; null when it said nothing.
  bool? made(TableState table, int seat);

  /// What [seat] said and what it took, one line each so a narrow seat shows both whole.
  List<InlineSpan> said(AppLocalizations l10n, TableState table, int seat);

  /// What [seat] bid and has won, once the cards are being played; null before, and for a game
  /// without bids.
  SeatCount? count(AppLocalizations l10n, TableState table, int seat) => null;

  /// How the last scored round went, in one sentence.
  InlineSpan outcome(AppLocalizations l10n, TableState table);

  /// Every scored round; null before the first.
  ScoreGrid? grid(AppLocalizations l10n, TableState table);

  /// The last scored round's deal, revealed so it can be checked; null before the first.
  DeckReveal? lastDeal(TableState table);
}
