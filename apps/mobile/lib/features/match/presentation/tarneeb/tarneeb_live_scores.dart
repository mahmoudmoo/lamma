import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_table.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_texts.dart';

/// Tarneeb: partners share a score, so both seats show the same number (TARNEEB_RULES §6).
class TarneebLiveScores extends LiveScores {
  const TarneebLiveScores();

  /// The totals are beside the players, so the top has what they do not: the round and the target,
  /// then, once a bid is bought, its trump and each team's tricks.
  @override
  Widget header(BuildContext context, TableState table, {bool inBar = false}) {
    final l10n = context.l10n;
    final view = tarneebView(table);
    if (view.round.contract != null) {
      // In the bar the strip has a width of its own, shrunk to fit as a whole.
      return inBar
          ? SizedBox(width: 330, child: _TeamTricks(table: table))
          : _TeamTricks(table: table);
    }
    final chips = [
      HeaderChip(key: const Key('table-round'), text: TextSpan(text: _roundAndTarget(l10n, view))),
      if (view.round.phase == RoundPhase.bidding)
        HeaderChip(
          text: TextSpan(text: l10n.tarneebBidding),
          foreground: TableLookScope.of(context).softText,
        ),
    ];
    if (inBar) return HeaderChips.inLine(chips);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: chips),
    );
  }

  @override
  double overlayTop(BuildContext context) => 74 + MediaQuery.textScalerOf(context).scale(58);

  @override
  int total(TableState table, int seat) => tarneebView(table).totals[teamOfSeat(seat)];

  @override
  int points(TableState table, int seat) =>
      tarneebView(table).history.last.outcome.scores[teamOfSeat(seat)];

  @override
  bool? made(TableState table, int seat) {
    final outcome = tarneebView(table).history.last.outcome;
    return outcome.buyer == seat ? outcome.made : null;
  }

  @override
  List<InlineSpan> said(AppLocalizations l10n, TableState table, int seat) => [
    if (const TarneebTable().seatBadge(l10n, table, seat) case final badge?) badge.text,
  ];

  @override
  SeatCount? count(AppLocalizations l10n, TableState table, int seat) {
    final round = tarneebView(table).round;
    final contract = round.contract;
    final buyer = round.buyer;
    if (contract == null || buyer == null) return null;
    if (round.phase != RoundPhase.playing && round.phase != RoundPhase.ended) return null;
    final team = teamOfSeat(seat);
    final won = round.teamTricks[team];
    // The other team bid nothing: only its tricks.
    if (team != teamOfSeat(buyer)) return SeatCount(won: won);
    return SeatCount(
      label:
          seat == buyer
              ? countLabel(l10n.seatCountBuyer, l10n, contract.trump)
              : TextSpan(text: l10n.seatCountBid),
      bid: '${contract.tricks}',
      won: won,
      target: contract.tricks,
    );
  }

  @override
  InlineSpan outcome(AppLocalizations l10n, TableState table) {
    final view = tarneebView(table);
    return outcomeSpan(
      l10n,
      table.players,
      view.history.last.outcome,
      mySeat: view.seat,
      onDark: true,
    );
  }

  @override
  ScoreGrid? grid(AppLocalizations l10n, TableState table) {
    final view = tarneebView(table);
    if (view.history.isEmpty) return null;
    final teams = [view.myTeam, view.otherTeam];
    String name(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
    return ScoreGrid(
      headings: [
        l10n.tarneebBidColumn,
        for (final team in teams) teamLabel(l10n, team, mySeat: view.seat),
      ],
      flex: const [15, 12, 12],
      rounds: [
        for (final record in view.history)
          ScoreGridRow(
            number: record.roundNumber,
            points: [for (final team in teams) record.outcome.scores[team]],
            // The bid first: a long name is what gets cut.
            bid: TextSpan(
              children: [
                callSpan(l10n, record.outcome.contract, iconSize: 13, onDark: true),
                TextSpan(text: ' · ${name(record.outcome.buyer)}'),
              ],
            ),
            bidLabel:
                '${name(record.outcome.buyer)} ${record.outcome.contract.tricks} '
                '${record.outcome.contract.trump.suit?.symbol ?? l10n.tableSans}',
          ),
      ],
      totals: [
        l10n.rulesSummaryTarget(view.houseRules.targetScore),
        for (final team in teams) pointsText(view.totals[team]),
      ],
    );
  }

  @override
  DeckReveal? lastDeal(TableState table) => tarneebView(table).history.lastOrNull?.reveal;
}

/// "Round 3 · to 31".
String _roundAndTarget(AppLocalizations l10n, TarneebMatchView view) =>
    '${l10n.historyRoundTitle(view.roundNumber)} · '
    '${l10n.rulesSummaryTarget(view.houseRules.targetScore)}';

/// Across the top in play: the round, the trump and who bought it, between the two teams' tricks.
class _TeamTricks extends StatelessWidget {
  const _TeamTricks({required this.table});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final view = tarneebView(table);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          key: const Key('team-strip'),
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: _team(context, view, view.myTeam)),
                const SizedBox(width: 6),
                Expanded(flex: 6, child: _contract(context, view)),
                const SizedBox(width: 6),
                Expanded(flex: 5, child: _team(context, view, view.otherTeam)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static BoxDecoration _box(Color color, [Color? border]) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(12),
    border: border == null ? null : Border.all(color: border, width: 1.5),
  );

  Widget _team(BuildContext context, TarneebMatchView view, int team) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final won = view.round.teamTricks[team];
    final buying = teamOfSeat(view.round.buyer!) == team;
    return Container(
      key: ValueKey('team-$team'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: _box(look.box, team == view.myTeam ? look.partner : null),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            teamLabel(l10n, team, mySeat: view.seat),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: look.partner),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              buying ? l10n.tarneebTookOf(won, view.round.contract!.tricks) : l10n.tarneebTook(won),
              key: ValueKey('team-tricks-$team'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: buying ? look.accent : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contract(BuildContext context, TarneebMatchView view) {
    final l10n = context.l10n;
    final contract = view.round.contract!;
    final buyer = view.round.buyer!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: _box(LammaColors.ground),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 13, color: LammaColors.ink, fontWeight: FontWeight.w600),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _roundAndTarget(l10n, view),
                key: const Key('table-round'),
                style: const TextStyle(fontSize: 12, color: LammaColors.muted),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                sentenceWith(l10n.tableTrump, trumpSpan(l10n, contract.trump, iconSize: 18)),
                key: const Key('table-trump'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
            Row(
              key: const Key('table-buyer'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    buyer == view.seat ? l10n.tableYou : seatName(l10n, table, buyer),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(' · ${contract.tricks}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
