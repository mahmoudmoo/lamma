import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_texts.dart';

/// Which team won a Tarneeb match (TARNEEB_RULES §7), how its last round went, and two of the
/// player's team's own numbers.
GameResults tarneebResults(AppLocalizations l10n, TableState table) {
  final view = tarneebView(table);
  final mine = view.myTeam;
  final won = view.totals[mine] > view.totals[view.otherTeam];
  final last = view.history.lastOrNull?.outcome;
  return (
    won: won,
    title: won ? l10n.tarneebYourTeamWon : l10n.tarneebOtherTeamWon,
    body: [
      _TeamResult(table: table, team: won ? mine : view.otherTeam, winner: true),
      const SizedBox(height: 10),
      _TeamResult(table: table, team: won ? view.otherTeam : mine, winner: false),
      if (last != null) ...[
        const SizedBox(height: 18),
        Builder(
          builder:
              (context) => Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${l10n.tarneebLastRound}: '),
                    outcomeSpan(l10n, table.players, last, mySeat: view.seat, onDark: true),
                  ],
                ),
                key: const Key('results-last-round'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: TableLookScope.of(context).softText),
              ),
        ),
        const SizedBox(height: 14),
        _Stats(view: view),
      ],
    ],
    rematchLabel: l10n.tarneebRematch,
  );
}

class _TeamResult extends StatelessWidget {
  const _TeamResult({required this.table, required this.team, required this.winner});

  final TableState table;
  final int team;
  final bool winner;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = tarneebView(table);
    final ink = winner ? LammaColors.ink : Colors.white;
    final look = TableLookScope.of(context);
    return Container(
      key: ValueKey('team-result-$team'),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: winner ? look.accent : look.box,
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Row(
        children: [
          TeamAvatars(players: table.players, team: team, mySeat: view.seat, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teamLabel(l10n, team, mySeat: view.seat),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink),
                ),
                Text(
                  teamNames(l10n, table.players, team, mySeat: view.seat),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FinalScore(
            before: view.totals[team] - (view.history.lastOrNull?.outcome.scores[team] ?? 0),
            total: view.totals[team],
            builder:
                (context, shown) => Text(
                  pointsText(shown),
                  key: ValueKey('team-result-total-$team'),
                  semanticsLabel: pointsText(view.totals[team]),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: ink),
                ),
          ),
        ],
      ),
    );
  }
}

/// The team's best round, and how many of the bids it bought it made.
class _Stats extends StatelessWidget {
  const _Stats({required this.view});

  final TarneebMatchView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mine = view.myTeam;
    final best = view.history.reduce(
      (a, b) => b.outcome.scores[mine] > a.outcome.scores[mine] ? b : a,
    );
    final bought = view.history.where((r) => r.outcome.buyingTeam == mine);
    final made = bought.where((r) => r.outcome.made).length;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: StatCard(
              key: const Key('results-best-round'),
              label: l10n.tarneebBestRound,
              value: l10n.resultsBestRoundValue(
                best.roundNumber,
                ltrIsolate(signedPoints(best.outcome.scores[mine])),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StatCard(
              key: const Key('results-made-it'),
              label: l10n.tarneebBidsMade,
              value:
                  bought.isEmpty
                      ? l10n.tarneebNeverBought
                      : l10n.resultsMadeItValue(made, bought.length),
            ),
          ),
        ],
      ),
    );
  }
}
