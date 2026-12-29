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

/// "a", "a and b", "a, b and c" in the app's language.
String joinNames(AppLocalizations l10n, List<String> names) {
  if (names.length < 2) return names.join();
  final comma = l10n.localeName == 'ar' ? '، ' : ', ';
  final head = names.sublist(0, names.length - 1).join(comma);
  return l10n.resultsAnd(head, names.last);
}

/// Points with their sign: +25, −11, 0.
String signedPoints(int points) => switch (points) {
  > 0 => '+$points',
  < 0 => '\u2212${points.abs()}',
  _ => '0',
};

/// A total with a real minus sign: 12, −9.
String pointsText(int points) => points < 0 ? signedPoints(points) : '$points';

/// Green for points won (or none), red for points lost, on a light card.
Color pointsColor(int points) => points >= 0 ? LammaColors.success : const Color(0xFFA12A22);

/// m:ss, never below zero.
String clockText(Duration left) {
  final seconds = left.isNegative ? 0 : left.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
