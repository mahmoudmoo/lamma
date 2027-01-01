import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_results.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/trix/trix_texts.dart';

/// Who won a Trix match (TRIX_RULES §3.4): the podium, as in Estimation.
GameResults trixResults(AppLocalizations l10n, TableState table) {
  final view = trixView(table);
  String nameOf(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
  final ranking = view.ranking ?? _fallbackRanking(view);
  final winners = [
    for (final s in ranking)
      if (s.place == 1) s.seat,
  ];
  int lastRound(int seat) => view.history.lastOrNull?.scores[seat] ?? 0;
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
    ],
    rematchLabel: l10n.resultsRematch,
  );
}

/// Places from the totals, for a view that has none: tied totals share a place.
List<Standing> _fallbackRanking(TrixMatchView view) {
  final seats = [for (var s = 0; s < 4; s++) s]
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
