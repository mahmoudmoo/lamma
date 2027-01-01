import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_texts.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// Estimation: every seat has its own score (GAME_RULES §6).
class EstimationLiveScores extends LiveScores {
  const EstimationLiveScores();

  @override
  Widget header(BuildContext context, TableState table, {bool inBar = false}) {
    final l10n = context.l10n;
    final view = estimationView(table);
    final round = view.round;
    final contract = round.contract;
    final calling = round.phase.isCalling || round.phase == RoundPhase.redeal;
    final balance = balanceText(l10n, round);
    final look = TableLookScope.of(context);
    final chips = [
      HeaderChip(
        key: const Key('table-round'),
        text: TextSpan(
          text:
              calling
                  ? l10n.tableRound(view.roundNumber, view.rules.rounds)
                  : l10n.tableRoundShort(view.roundNumber, view.rules.rounds),
        ),
      ),
      if (calling)
        HeaderChip(text: TextSpan(text: l10n.tableCalling), foreground: look.softText)
      else if (contract != null)
        HeaderChip(
          key: const Key('table-trump'),
          text: sentenceWith(l10n.tableTrump, trumpSpan(l10n, contract.trump, iconSize: 16)),
          background: LammaColors.ground,
          foreground: LammaColors.ink,
        ),
      if (!calling && balance != null)
        HeaderChip(
          key: const Key('table-balance'),
          text: TextSpan(text: balance),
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
  int total(TableState table, int seat) => estimationView(table).totals[seat];

  @override
  int points(TableState table, int seat) => estimationView(table).history.last.scores[seat].total;

  @override
  bool made(TableState table, int seat) => estimationView(table).history.last.scores[seat].made;

  @override
  List<InlineSpan> said(AppLocalizations l10n, TableState table, int seat) {
    final round = estimationView(table).round;
    final status = round.seats[seat];
    final contract = round.contract;
    final estimate = status.estimate;
    final caller = round.caller == seat && contract != null;
    final played =
        !round.phase.isCalling &&
        round.phase != RoundPhase.redeal &&
        (status.dashCall || caller || estimate != null);
    // One fact so far: the call, a pass, or nothing yet.
    if (!played) {
      final only = seatBadgeText(l10n, round, seat);
      return [if (only != null) only];
    }
    return [
      if (status.dashCall)
        TextSpan(text: l10n.tableDashCall)
      else if (caller)
        sentenceWith(l10n.seatCaller, callSpan(l10n, contract, iconSize: 13, onDark: true))
      else if (estimate == 0)
        TextSpan(text: l10n.tableDash)
      else if (estimate == contract?.tricks)
        TextSpan(text: l10n.seatWith(estimate!))
      else
        TextSpan(text: l10n.seatSaid(estimate!)),
      TextSpan(text: l10n.tarneebTook(round.tricksWon[seat])),
    ];
  }

  @override
  SeatCount? count(AppLocalizations l10n, TableState table, int seat) {
    final round = estimationView(table).round;
    final contract = round.contract;
    if (contract == null) return null;
    if (round.phase != RoundPhase.playing && round.phase != RoundPhase.ended) return null;
    final status = round.seats[seat];
    final won = round.tricksWon[seat];
    if (status.dashCall) {
      return SeatCount(label: TextSpan(text: l10n.seatCountBid), bid: l10n.tableDashCall, won: won);
    }
    if (round.caller == seat) {
      return SeatCount(
        label: countLabel(l10n.seatCountCall, l10n, contract.trump),
        bid: '${contract.tricks}',
        won: won,
        target: contract.tricks,
      );
    }
    final estimate = status.estimate;
    if (estimate == null) return null;
    if (estimate == 0) {
      return SeatCount(label: TextSpan(text: l10n.seatCountBid), bid: l10n.tableDash, won: won);
    }
    return SeatCount(
      label: TextSpan(text: l10n.seatCountBid),
      bid: '$estimate',
      won: won,
      target: estimate,
    );
  }

  @override
  InlineSpan outcome(AppLocalizations l10n, TableState table) {
    final view = estimationView(table);
    final record = view.history.last;
    final caller = record.caller;
    final contract = view.round.contract;
    final name = seatName(l10n, table, caller);
    if (contract == null) return TextSpan(text: l10n.tableRoundResult);
    return sentenceWith(
      (call) => switch ((caller == view.seat, record.scores[caller].made)) {
        (true, true) => l10n.estimationYouMade(call),
        (true, false) => l10n.estimationYouMissed(call),
        (false, true) => l10n.estimationMade(name, call),
        (false, false) => l10n.estimationMissed(name, call),
      },
      callSpan(l10n, contract, iconSize: 14, onDark: true),
    );
  }

  @override
  ScoreGrid? grid(AppLocalizations l10n, TableState table) {
    final view = estimationView(table);
    if (view.history.isEmpty) return null;
    // The player first, then the others clockwise from them.
    final seats = [for (var i = 0; i < 4; i++) (view.seat + i) % 4];
    return ScoreGrid(
      headings: [
        for (final seat in seats) seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat),
      ],
      flex: const [10, 10, 10, 10],
      rounds: [
        for (final record in view.history)
          ScoreGridRow(
            number: record.roundNumber,
            points: [for (final seat in seats) record.scores[seat].total],
          ),
      ],
      totals: [for (final seat in seats) pointsText(view.totals[seat])],
    );
  }

  @override
  DeckReveal? lastDeal(TableState table) => estimationView(table).history.lastOrNull?.reveal;
}
