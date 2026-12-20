import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

/// Stands in for a call inside a translated sentence, so the suit can be drawn as an icon.
const _slot = '\u{E000}';

/// [build] with a marker where a call goes, then the sentence with [insert] in its place.
InlineSpan sentenceWith(String Function(String slot) build, InlineSpan insert) {
  final parts = build(_slot).split(_slot);
  return TextSpan(
    children: [
      for (var i = 0; i < parts.length; i++) ...[if (i > 0) insert, TextSpan(text: parts[i])],
    ],
  );
}

/// "5 ♠" or "5 Sans": the number, then the trump as a drawn suit or its name.
InlineSpan callSpan(AppLocalizations l10n, Bid bid, {double iconSize = 15, bool onDark = false}) =>
    TextSpan(
      children: [
        TextSpan(text: '${bid.tricks} '),
        trumpSpan(l10n, bid.trump, iconSize: iconSize, onDark: onDark),
      ],
    );

/// The trump as a drawn suit (light colours on the felt when [onDark]) or the word Sans.
InlineSpan trumpSpan(
  AppLocalizations l10n,
  Trump trump, {
  double iconSize = 15,
  bool onDark = false,
}) {
  final suit = trump.suit;
  if (suit == null) return TextSpan(text: l10n.tableSans);
  return WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: SuitIcon(suit, size: iconSize, color: suitColorFor(suit, onDark: onDark)),
  );
}

/// Suit colours: red and ink on white; a light red and white on the felt.
Color suitColorFor(Suit suit, {bool onDark = false}) =>
    suit.isRed
        ? (onDark ? const Color(0xFFFF8A80) : LammaColors.redSuit)
        : (onDark ? Colors.white : LammaColors.ink);

/// A seat's name at the table: the player's display name, "Bot 2" for the second bot, or
/// "Player" for an account that is gone.
String seatName(AppLocalizations l10n, TableState table, int seat) =>
    playerName(l10n, table.players, seat);

/// [seatName] for a list of the four seats, such as a past match's.
String playerName(AppLocalizations l10n, List<MatchPlayer> players, int seat) {
  final player = players.firstWhere((p) => p.seat == seat, orElse: () => MatchPlayer(seat: seat));
  if (player.isBot) {
    final number = players.where((p) => p.isBot && p.seat <= seat).length;
    return l10n.tableBotName(number);
  }
  return player.displayName ?? l10n.tablePlayer;
}

/// Points with their sign: +25, −11, 0.
String signedPoints(int points) => switch (points) {
  > 0 => '+$points',
  < 0 => '\u2212${points.abs()}',
  _ => '0',
};

/// m:ss, never below zero.
String clockText(Duration left) {
  final seconds = left.isNegative ? 0 : left.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// What a seat's badge says: its call in the call phase, its number and tricks after.
InlineSpan? seatBadge(AppLocalizations l10n, RoundView round, int seat) {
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
