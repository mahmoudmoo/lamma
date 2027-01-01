import 'package:flutter/material.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/trix/trix_layout.dart';
import 'package:lamma/features/match/presentation/trix/trix_live_scores.dart';
import 'package:lamma/features/match/presentation/trix/trix_panels.dart';
import 'package:lamma/features/match/presentation/trix/trix_results.dart';
import 'package:lamma/features/match/presentation/trix/trix_texts.dart';

/// Trix and Trix Complex at the shared table (LAM-95): a king picks each game of their kingdom,
/// the K♥ and queens can be doubled, and Trix lays the cards out in rows.
class TrixTable extends TableGame {
  const TrixTable();

  @override
  LiveScores get live => const TrixLiveScores();

  /// What a seat doubled, or where it finished in Trix.
  @override
  SeatBadge? seatBadge(AppLocalizations l10n, TableState table, int seat) {
    final round = trixView(table).round;
    final place = round.finished.indexOf(seat);
    if (place >= 0) return (text: TextSpan(text: l10n.trixOut(place + 1)), tone: SeatTone.leading);
    final doubled = [
      for (final double in round.doubles)
        if (double.seat == seat) double.card,
    ];
    if (doubled.isEmpty) return null;
    return (text: doubledSpan(l10n, doubled), tone: SeatTone.said);
  }

  /// On the felt under the hand: light suits, so a black suit shows on the dark felt.
  @override
  InlineSpan? myStatus(AppLocalizations l10n, TableState table) {
    final view = trixView(table);
    final round = view.round;
    final place = round.finished.indexOf(view.seat);
    if (place >= 0) return TextSpan(text: l10n.trixOut(place + 1));
    final doubled = [
      for (final double in round.doubles)
        if (double.seat == view.seat) double.card,
    ];
    return doubled.isEmpty
        ? null
        : doubledSpan(
          l10n,
          doubled,
          onDark: true,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
        );
  }

  /// TRIX_RULES §3 — the king of the kingdom.
  @override
  String? seatTag(AppLocalizations l10n, TableState table, int seat) =>
      seat == trixView(table).round.king ? l10n.trixKingTag : null;

  @override
  Widget? movePanel(BuildContext context, TableState table, ValueChanged<MatchAction> onAct) {
    final view = trixView(table);
    final round = view.round;
    switch (round.phase) {
      case RoundPhase.choosing:
        return ContractPanel(
          legal: view.legal,
          kingdom: view.kingdom,
          complex: view.houseRules.complex,
          played: round.played,
          pending: table.pending,
          onAction: onAct,
        );
      case RoundPhase.doubling:
        final game = round.trixContract;
        if (game == null) return null;
        return DoublePanel(
          key: ValueKey('double-${view.version}'),
          legal: view.legal,
          contract: game,
          pending: table.pending,
          onAction: onAct,
        );
      case RoundPhase.layout:
        final passOnly = view.legal.isNotEmpty && view.legal.every((a) => a is PassAction);
        return passOnly ? LayoutPassPanel(pending: table.pending, onAction: onAct) : null;
      case RoundPhase.dashCalling:
      case RoundPhase.calling:
      case RoundPhase.estimating:
      case RoundPhase.bidding:
      case RoundPhase.playing:
      case RoundPhase.redeal:
      case RoundPhase.ended:
        return null;
    }
  }

  @override
  Widget centre(BuildContext context, TableState table) {
    final l10n = context.l10n;
    final view = trixView(table);
    final round = view.round;
    if (round.phase == RoundPhase.layout) return TrixLayout(rows: round.rows);
    if (view.myTurn) return const SizedBox.shrink();
    const strong = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white);
    final game = round.trixContract;
    if (round.phase == RoundPhase.choosing || game == null) {
      final king = round.king == view.seat ? l10n.tableYou : seatName(l10n, table, round.king);
      return FeltBox(
        key: const Key('trix-choosing'),
        label: l10n.trixChooseHint(view.kingdom),
        children: [Text(l10n.trixChoosing(king), textAlign: TextAlign.center, style: strong)],
      );
    }
    return FeltBox(
      key: const Key('trix-doubling'),
      label: l10n.trixDoubling,
      children: [
        Text(trixContractName(l10n, game), textAlign: TextAlign.center, style: strong),
        for (final double in round.doubles)
          Text.rich(
            TextSpan(
              children: [
                cardsSpan(
                  [double.card],
                  iconSize: 14,
                  onDark: true,
                  style: strong.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                TextSpan(
                  text:
                      ' · ${double.seat == view.seat ? l10n.tableYou : seatName(l10n, table, double.seat)}',
                ),
              ],
            ),
            key: ValueKey('trix-doubled-${double.card.id}'),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: strong.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
          ),
      ],
    );
  }

  @override
  GameResults results(AppLocalizations l10n, TableState table) => trixResults(l10n, table);
}
