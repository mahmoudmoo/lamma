import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/trix/trix_table.dart';
import 'package:lamma/features/match/presentation/trix/trix_texts.dart';

/// The text of a header chip that stands out, for the ranks drawn inside it.
const _chipText = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: LammaColors.ink);

/// Trix: every seat has its own score, as in Estimation (TRIX_RULES §4).
class TrixLiveScores extends LiveScores {
  const TrixLiveScores();

  /// The round of the match, whose kingdom it is, and the game once the king has chosen it.
  @override
  Widget header(BuildContext context, TableState table, {bool inBar = false}) {
    final l10n = context.l10n;
    final view = trixView(table);
    final round = view.round;
    final game = round.trixContract;
    final look = TableLookScope.of(context);
    final chips = [
      HeaderChip(
        key: const Key('table-round'),
        text: TextSpan(text: l10n.trixRoundOf(view.roundNumber, view.houseRules.rounds)),
      ),
      HeaderChip(
        key: const Key('trix-kingdom'),
        text: TextSpan(
          text:
              round.king == view.seat
                  ? l10n.trixYourKingdom
                  : l10n.trixKingdomOf(seatName(l10n, table, round.king)),
        ),
        foreground: look.softText,
      ),
      if (game != null)
        HeaderChip(
          key: const Key('trix-game'),
          text: TextSpan(text: trixContractName(l10n, game)),
          background: LammaColors.ground,
          foreground: LammaColors.ink,
        ),
      // §6 — what was doubled and by whom, for everyone, all through the game (Jan 1: the seats
      // show tricks while cards are played, so a doubled queen had nowhere to show).
      if (round.doubles.isNotEmpty)
        HeaderChip(
          key: const Key('trix-doubles'),
          // One piece laid out as a row: several drawn suits in one line of mixed Arabic and
          // Latin text would be drawn out of order.
          text: WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: DefaultTextStyle.merge(
              style: _chipText,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${l10n.trixDoubled}: '),
                  for (final (i, double) in round.doubles.indexed) ...[
                    if (i > 0) const Text(' · '),
                    Text(
                      '${double.seat == view.seat ? l10n.tableYou : seatName(l10n, table, double.seat)} ',
                    ),
                    Text.rich(cardsSpan([double.card], iconSize: 14, style: _chipText)),
                  ],
                ],
              ),
            ),
          ),
          background: look.accent,
          foreground: LammaColors.ink,
        ),
    ];
    if (inBar) return HeaderChips.inLine(chips);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: chips),
    );
  }

  @override
  double overlayTop(BuildContext context) => 94;

  @override
  int total(TableState table, int seat) => trixView(table).totals[seat];

  @override
  int points(TableState table, int seat) => trixView(table).history.last.scores[seat];

  /// Nothing is bid in Trix.
  @override
  bool? made(TableState table, int seat) => null;

  @override
  List<InlineSpan> said(AppLocalizations l10n, TableState table, int seat) => [
    if (const TrixTable().seatBadge(l10n, table, seat) case final badge?) badge.text,
  ];

  /// Tricks taken so far, in a game played by tricks.
  @override
  SeatCount? count(AppLocalizations l10n, TableState table, int seat) {
    final round = trixView(table).round;
    final game = round.trixContract;
    if (game == null || !game.byTricks) return null;
    if (round.phase != RoundPhase.playing && round.phase != RoundPhase.ended) return null;
    return SeatCount(won: round.tricksWon[seat]);
  }

  @override
  InlineSpan outcome(AppLocalizations l10n, TableState table) {
    final view = trixView(table);
    final record = view.history.last;
    return TextSpan(
      text: l10n.trixOutcome(
        trixContractName(l10n, record.contract),
        signedPoints(record.scores[view.seat]),
      ),
    );
  }

  @override
  ScoreGrid? grid(AppLocalizations l10n, TableState table) {
    final view = trixView(table);
    if (view.history.isEmpty) return null;
    final seats = [for (var i = 0; i < 4; i++) (view.seat + i) % 4];
    String name(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
    return ScoreGrid(
      headings: [l10n.trixGameColumn, for (final seat in seats) name(seat)],
      flex: const [16, 10, 10, 10, 10],
      rounds: [
        for (final record in view.history)
          ScoreGridRow(
            number: record.roundNumber,
            points: [for (final seat in seats) record.scores[seat]],
            bid: TextSpan(
              text: '${trixContractName(l10n, record.contract)} · ${name(record.king)}',
            ),
            bidLabel: '${name(record.king)} ${trixContractName(l10n, record.contract)}',
          ),
      ],
      totals: [
        l10n.trixRoundOf(view.history.length, view.houseRules.rounds),
        for (final seat in seats) pointsText(view.totals[seat]),
      ],
    );
  }

  @override
  DeckReveal? lastDeal(TableState table) => trixView(table).history.lastOrNull?.reveal;
}
