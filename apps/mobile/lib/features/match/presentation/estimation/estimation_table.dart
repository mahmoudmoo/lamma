import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_live_scores.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_panels.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_results.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_scores.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_texts.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/score_views.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// Estimation at the shared table (`m-table-call`, `m-table-play`): calls, estimates, and a score
/// per seat.
class EstimationTable extends TableGame {
  const EstimationTable();

  @override
  LiveScores get live => const EstimationLiveScores();

  @override
  List<Widget> headerChips(BuildContext context, TableState table) {
    final l10n = context.l10n;
    final view = estimationView(table);
    final round = view.round;
    final contract = round.contract;
    final calling = round.phase == RoundPhase.calling || round.phase == RoundPhase.redeal;
    final balance = balanceText(l10n, round);
    final look = TableLookScope.of(context);
    return [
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
  }

  @override
  SeatBadge? seatBadge(AppLocalizations l10n, TableState table, int seat) {
    final round = estimationView(table).round;
    final text = seatBadgeText(l10n, round, seat);
    if (text == null) return null;
    if (round.phase != RoundPhase.calling) {
      return (text: text, tone: SeatTone.quiet);
    }
    final status = round.seats[seat];
    final called = status.lastCall != null && !status.passed;
    return (text: text, tone: called ? SeatTone.leading : SeatTone.said);
  }

  @override
  Widget? movePanel(BuildContext context, TableState table, ValueChanged<MatchAction> onAct) {
    final view = estimationView(table);
    final round = view.round;
    final contract = round.contract;
    final caller = round.caller;
    if (round.phase == RoundPhase.calling) {
      return CallPanel(
        legal: view.legal,
        highestCall: round.highestCall,
        minCall: _minCall(view),
        pending: table.pending,
        onAction: onAct,
      );
    }
    if (round.phase == RoundPhase.estimating && contract != null && caller != null) {
      return EstimatePanel(
        legal: view.legal,
        callerName: seatName(context.l10n, table, caller),
        contract: contract,
        pending: table.pending,
        onAction: onAct,
      );
    }
    return null;
  }

  static int _minCall(EstimationMatchView view) {
    final calls = view.legal.whereType<CallAction>().map((c) => c.tricks);
    return calls.isEmpty ? 4 : calls.reduce((a, b) => a < b ? a : b);
  }

  @override
  Widget centre(BuildContext context, TableState table) => CallBox(table: table);

  @override
  Widget roundScore(TableState table, {required int secondsLeft}) =>
      estimationRoundScore(table, secondsLeft: secondsLeft);

  @override
  Future<void> showScores(BuildContext context, TableState table) =>
      showScoreSheet(context, table: estimationScoreTable(context.l10n, table));

  @override
  GameResults results(AppLocalizations l10n, TableState table) => estimationResults(l10n, table);
}

/// The centre of the felt in the call and estimation phases: the highest call so far.
class CallBox extends StatelessWidget {
  const CallBox({required this.table, super.key});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final round = estimationView(table).round;
    final highest = round.highestCall ?? round.contract;
    final who = round.highestCaller ?? round.caller;
    return FeltBox(
      key: const Key('call-box'),
      label: l10n.tableHighestCall,
      children: [
        if (highest == null || who == null)
          Text(
            l10n.tableNoCallYet,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
          )
        else
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${seatName(l10n, table, who)} · '),
                callSpan(l10n, highest, iconSize: 20, onDark: true),
              ],
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
          ),
      ],
    );
  }
}
