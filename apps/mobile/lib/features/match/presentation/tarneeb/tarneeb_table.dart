import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/score_views.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/tarneeb/bid_panel.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_live_scores.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_scores.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_texts.dart';

/// Tarneeb at the shared table (LAM-76): two teams, one bid with its trump, and a score per team.
class TarneebTable extends TableGame {
  const TarneebTable();

  @override
  LiveScores get live => const TarneebLiveScores();

  /// Under the header and the team strip, whose three lines grow with the player's text size.
  @override
  double overlayTop(BuildContext context) => 80 + MediaQuery.textScalerOf(context).scale(58);

  @override
  List<Widget> headerChips(BuildContext context, TableState table) => [
    HeaderChip(
      key: const Key('table-round'),
      text: TextSpan(text: context.l10n.historyRoundTitle(table.view.roundNumber)),
    ),
  ];

  @override
  Widget strip(BuildContext context, TableState table) => TeamStrip(table: table);

  /// A bid or a pass in the bidding; in play only the Buyer has one, their bid in gold: tricks
  /// count for the team, and the strip names the Buyer.
  @override
  SeatBadge? seatBadge(AppLocalizations l10n, TableState table, int seat) {
    final round = tarneebView(table).round;
    final contract = round.contract;
    if (round.buyer == seat && contract != null) {
      return (text: callSpan(l10n, contract, iconSize: 13), tone: SeatTone.leading);
    }
    if (contract != null) return null;
    final status = round.seats[seat];
    if (status.passed) {
      return (text: TextSpan(text: l10n.tablePassed), tone: SeatTone.quiet);
    }
    final bid = status.lastBid;
    return bid == null
        ? null
        : (
          text: callSpan(l10n, bid, iconSize: 13),
          tone: round.highestBidder == seat ? SeatTone.leading : SeatTone.said,
        );
  }

  @override
  InlineSpan? myStatus(AppLocalizations l10n, TableState table) {
    final view = tarneebView(table);
    final round = view.round;
    final contract = round.contract;
    if (contract != null) {
      return round.buyer == view.seat
          ? sentenceWith(l10n.tarneebBuyer, callSpan(l10n, contract, onDark: true))
          : null;
    }
    final mine = round.seats[view.seat];
    if (mine.passed) return TextSpan(text: l10n.tablePassed);
    final bid = mine.lastBid;
    return bid == null ? null : callSpan(l10n, bid, onDark: true);
  }

  /// TARNEEB_RULES §1 — the seat opposite plays with the player.
  @override
  String? seatTag(AppLocalizations l10n, TableState table, int seat) =>
      seat == partnerOf(table.view.seat) ? l10n.tarneebPartner : null;

  @override
  Widget? movePanel(BuildContext context, TableState table, ValueChanged<MatchAction> onAct) {
    final view = tarneebView(table);
    final round = view.round;
    if (round.phase != RoundPhase.bidding) return null;
    final bidder = round.highestBidder;
    return BidPanel(
      legal: view.legal,
      minBid: view.houseRules.minBid,
      highestBid: round.highestBid,
      highestBidder: bidder == null ? null : _bidderName(context.l10n, table, bidder),
      pending: table.pending,
      onAction: onAct,
    );
  }

  static String _bidderName(AppLocalizations l10n, TableState table, int seat) =>
      seat == partnerOf(table.view.seat) ? l10n.tarneebPartner : seatName(l10n, table, seat);

  /// The highest bid. On the player's own turn the panel says it, and the felt is short of room.
  @override
  Widget centre(BuildContext context, TableState table) {
    if (table.view.myTurn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final round = tarneebView(table).round;
    final bid = round.highestBid;
    final bidder = round.highestBidder;
    const strong = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white);
    return FeltBox(
      key: const Key('bid-box'),
      label: l10n.tarneebHighestBid,
      children:
          bid == null || bidder == null
              ? [Text(l10n.tarneebNoBidYet, textAlign: TextAlign.center, style: strong)]
              : [
                Text.rich(
                  callSpan(l10n, bid, iconSize: 22, onDark: true),
                  style: strong.copyWith(fontSize: 24),
                ),
                Text(
                  bidder == table.view.seat ? l10n.tableYou : _bidderName(l10n, table, bidder),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: strong.copyWith(fontSize: 14),
                ),
              ],
    );
  }

  @override
  Widget roundScore(TableState table, {required int secondsLeft}) =>
      tarneebRoundScore(table, secondsLeft: secondsLeft);

  @override
  Future<void> showScores(BuildContext context, TableState table) =>
      showScoreSheet(context, table: tarneebScoreTable(context.l10n, table));

  @override
  GameResults results(AppLocalizations l10n, TableState table) => tarneebResults(l10n, table);
}

/// Across the top of the table: each team's total against the target and, in play, the trump, who
/// bought it for how many, and each team's tricks.
class TeamStrip extends StatelessWidget {
  const TeamStrip({required this.table, super.key});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final view = tarneebView(table);
    return Padding(
      key: const Key('team-strip'),
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: _team(context, view, view.myTeam)),
            const SizedBox(width: 6),
            Expanded(flex: 5, child: _contract(context, view)),
            const SizedBox(width: 6),
            Expanded(flex: 5, child: _team(context, view, view.otherTeam)),
          ],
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
    final round = view.round;
    final contract = round.contract;
    final buyer = round.buyer;
    final won = round.teamTricks[team];
    final mine = team == view.myTeam;
    final buying = buyer != null && teamOfSeat(buyer) == team;
    final look = TableLookScope.of(context);
    return Container(
      key: ValueKey('team-$team'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: _box(look.box, mine ? look.partner : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            teamLabel(l10n, team, mySeat: view.seat),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: look.partner),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: pointsText(view.totals[team])),
                TextSpan(
                  text: ' / ${view.houseRules.targetScore}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            key: ValueKey('team-total-$team'),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.25),
          ),
          if (contract != null)
            Text(
              buying ? l10n.tarneebTookOf(won, contract.tricks) : l10n.tarneebTook(won),
              key: ValueKey('team-tricks-$team'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: buying ? look.accent : Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  Widget _contract(BuildContext context, TarneebMatchView view) {
    final l10n = context.l10n;
    final contract = view.round.contract;
    final buyer = view.round.buyer;
    if (contract == null || buyer == null) {
      return Container(
        alignment: Alignment.center,
        decoration: _box(TableLookScope.of(context).box),
        child: Text(
          l10n.tarneebBidding,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      );
    }
    final name = buyer == view.seat ? l10n.tableYou : seatName(l10n, table, buyer);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: _box(LammaColors.ground),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: LammaColors.ink),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text.rich(
              sentenceWith(l10n.tableTrump, trumpSpan(l10n, contract.trump, iconSize: 20)),
              key: const Key('table-trump'),
              maxLines: 1,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Row(
              key: const Key('table-buyer'),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  ' · ${contract.tricks}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
