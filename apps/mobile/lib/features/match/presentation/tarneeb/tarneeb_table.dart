import 'package:flutter/material.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/tarneeb/bid_panel.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_live_scores.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_results.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_texts.dart';

/// Tarneeb at the shared table (LAM-76): two teams, one bid with its trump, and a score per team.
class TarneebTable extends TableGame {
  const TarneebTable();

  @override
  LiveScores get live => const TarneebLiveScores();

  /// A bid or a pass in the bidding; in play only the Buyer has one, their bid in gold: tricks
  /// count for the team, and the header names the Buyer.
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
  GameResults results(AppLocalizations l10n, TableState table) => tarneebResults(l10n, table);
}
