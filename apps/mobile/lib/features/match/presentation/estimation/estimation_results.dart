import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_texts.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// Who won an Estimation match: the podium and two of the player's own numbers.
GameResults estimationResults(AppLocalizations l10n, TableState table) {
  final view = estimationView(table);
  String nameOf(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
  final ranking = view.ranking ?? _fallbackRanking(view);
  final winners = [
    for (final s in ranking)
      if (s.place == 1) s.seat,
  ];
  // What the seat's total grew by in the last round.
  int lastRound(int seat) =>
      view.history.lastOrNull?.scores.firstWhere((score) => score.seat == seat).total ?? 0;
  return (
    won: winners.contains(view.seat),
    title:
        winners.length == 1 && winners.single == view.seat
            ? l10n.resultsYouWon
            : winners.length == 1
            ? l10n.resultsWon(nameOf(winners.single))
            : l10n.resultsTie(joinNames(l10n, [for (final seat in winners) nameOf(seat)])),
    body: [
      Podium(table: table, ranking: ranking, nameOf: nameOf, lastRound: lastRound),
      if (ranking.length > 3)
        for (final standing in ranking.skip(3))
          LowerPlace(
            table: table,
            standing: standing,
            name: nameOf(standing.seat),
            lastRound: lastRound(standing.seat),
          ),
      if (view.history.isNotEmpty) ...[const SizedBox(height: 18), _Stats(view: view)],
    ],
    rematchLabel: l10n.resultsRematch,
  );
}

/// Places from the totals, for a view that has none: tied totals share a place (1, 1, 3, 4).
List<Standing> _fallbackRanking(EstimationMatchView view) {
  final seats = [for (var s = 0; s < view.totals.length; s++) s]
    ..sort((a, b) => view.totals[b].compareTo(view.totals[a]));
  return [
    for (final seat in seats)
      Standing(
        seat,
        view.totals[seat],
        1 + seats.where((s) => view.totals[s] > view.totals[seat]).length,
      ),
  ];
}

/// The first three places on steps: first in the middle, second at the start, third at the end.
class Podium extends StatelessWidget {
  const Podium({
    required this.table,
    required this.ranking,
    required this.nameOf,
    required this.lastRound,
    super.key,
  });

  final TableState table;
  final List<Standing> ranking;
  final String Function(int seat) nameOf;
  final int Function(int seat) lastRound;

  static const _heights = [150.0, 110.0, 80.0];

  @override
  Widget build(BuildContext context) {
    final steps = [if (ranking.length > 1) 1, 0, if (ranking.length > 2) 2];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final index in steps)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: _Step(
                table: table,
                standing: ranking[index],
                name: nameOf(ranking[index].seat),
                lastRound: lastRound(ranking[index].seat),
                height: _heights[index],
              ),
            ),
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.table,
    required this.standing,
    required this.name,
    required this.lastRound,
    required this.height,
  });

  final TableState table;
  final Standing standing;
  final String name;
  final int lastRound;
  final double height;

  @override
  Widget build(BuildContext context) {
    final first = standing.place == 1;
    final size = first ? 64.0 : 54.0;
    final look = TableLookScope.of(context);
    return Column(
      key: ValueKey('standing-${standing.seat}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: first ? Border.all(color: look.accentOnTable, width: 3) : null,
          ),
          child: PlayerAvatar(player: table.playerAt(standing.seat), name: name, size: size),
        ),
        const SizedBox(height: 6),
        PaperClear(
          child: FinalScore(
            before: standing.total - lastRound,
            total: standing.total,
            builder:
                (context, shown) => Text(
                  context.l10n.resultsNameTotal(name, ltrIsolate(pointsText(shown))),
                  semanticsLabel: context.l10n.resultsNameTotal(
                    name,
                    ltrIsolate(pointsText(standing.total)),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: height,
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            color: first ? look.accent : look.boxLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Text(
            '${standing.place}',
            style: TextStyle(
              fontSize: first ? 34 : 28,
              fontWeight: FontWeight.w700,
              color: first ? LammaColors.ink : look.softText,
            ),
          ),
        ),
      ],
    );
  }
}

/// Fourth place, under the podium.
class LowerPlace extends StatelessWidget {
  const LowerPlace({
    required this.table,
    required this.standing,
    required this.name,
    required this.lastRound,
    super.key,
  });

  final TableState table;
  final Standing standing;
  final String name;
  final int lastRound;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('standing-${standing.seat}'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: TableLookScope.of(context).box,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Row(
        children: [
          PlayerAvatar(player: table.playerAt(standing.seat), name: name, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text('${standing.place} · $name', style: const TextStyle(fontSize: 14))),
          FinalScore(
            before: standing.total - lastRound,
            total: standing.total,
            builder:
                (context, shown) => Text(
                  pointsText(shown),
                  semanticsLabel: pointsText(standing.total),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
          ),
        ],
      ),
    );
  }
}

/// The player's best round and how often they took exactly what they said.
class _Stats extends StatelessWidget {
  const _Stats({required this.view});

  final EstimationMatchView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    SeatScore mine(RoundRecord record) => record.scores.firstWhere((s) => s.seat == view.seat);
    final best = view.history.reduce((a, b) => mine(b).total > mine(a).total ? b : a);
    final made = view.history.where((record) => mine(record).made).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: StatCard(
            key: const Key('results-best-round'),
            label: l10n.resultsBestRound,
            value: l10n.resultsBestRoundValue(
              best.roundNumber,
              ltrIsolate(signedPoints(mine(best).total)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatCard(
            key: const Key('results-made-it'),
            label: l10n.resultsMadeIt,
            value: l10n.resultsMadeItValue(made, view.history.length),
          ),
        ),
      ],
    );
  }
}
