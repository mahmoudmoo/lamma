import 'package:flutter/material.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

/// The table's view of an Estimation match.
EstimationMatchView estimationView(TableState table) => table.view as EstimationMatchView;

/// "Round 3 of 18 · Trump ♠ · Over +1": the round being scored, as the score sheet's first line.
InlineSpan roundSummary(AppLocalizations l10n, TableState table, int roundNumber) {
  final view = estimationView(table);
  final round = view.round;
  final contract = round.contract;
  final balance = balanceText(l10n, round);
  return TextSpan(
    children: [
      TextSpan(text: l10n.tableRound(roundNumber, view.rules.rounds)),
      if (contract != null) ...[
        const TextSpan(text: ' · '),
        sentenceWith(l10n.tableTrump, trumpSpan(l10n, contract.trump, iconSize: 13)),
      ],
      if (balance != null) TextSpan(text: ' · $balance'),
    ],
  );
}

/// "Over +1", "Under −2" or "Exactly 13", once estimation is over.
String? balanceText(AppLocalizations l10n, EstimationRoundView round) {
  final total = round.totalEstimate;
  if (total == null || round.balance == null) return null;
  return switch (round.balance!) {
    Balance.over => l10n.tableOver(total - 13),
    Balance.under => l10n.tableUnder(13 - total),
    Balance.exact => l10n.tableExact,
  };
}

/// What a seat's badge says: its call in the call phase, its number and tricks after.
InlineSpan? seatBadgeText(AppLocalizations l10n, EstimationRoundView round, int seat) {
  final status = round.seats[seat];
  final won = round.tricksWon[seat];
  if (round.phase == RoundPhase.calling || round.phase == RoundPhase.redeal) {
    if (status.dashCall) return TextSpan(text: l10n.tableDashCall);
    if (status.passed) return TextSpan(text: l10n.tablePassed);
    final call = status.lastCall;
    return call == null ? null : callSpan(l10n, call, iconSize: 13);
  }
  final contract = round.contract;
  if (status.dashCall) return TextSpan(text: l10n.tableBadgeDashCall(won));
  if (round.caller == seat && contract != null) {
    return sentenceWith(
      (slot) => l10n.tableBadgeCaller(slot, won),
      callSpan(l10n, contract, iconSize: 13, onDark: true),
    );
  }
  final estimate = status.estimate;
  if (estimate == null) return TextSpan(text: l10n.tableBadgeWaiting);
  if (estimate == 0) return TextSpan(text: l10n.tableBadgeDash(won));
  if (contract != null && estimate == contract.tricks) {
    return TextSpan(text: l10n.tableBadgeWith(estimate, won));
  }
  return TextSpan(text: l10n.tableBadgeSaid(estimate, won));
}

/// One scoring row in words, with its points (and ×2 on a big call).
String scoreRowText(AppLocalizations l10n, SeatScore score, ScoreRow row) {
  final points =
      row.multiplier > 1
          ? '${signedPoints(row.points)} (×${row.multiplier})'
          : signedPoints(row.points);
  return switch (row.kind) {
    'exact' => l10n.tableScoreExact(points),
    'missed' => l10n.tableScoreMissed((score.tricks - score.estimate).abs(), points),
    'caller' => l10n.tableScoreCaller(points),
    'with' => l10n.tableScoreWith(points),
    'dash' => l10n.tableScoreDash(points),
    'dashCall' => l10n.tableScoreDashCall(points),
    'onlyWinner' => l10n.tableScoreOnlyWinner(points),
    'onlyLoser' => l10n.tableScoreOnlyLoser(points),
    _ => points,
  };
}
