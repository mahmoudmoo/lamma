import 'package:flutter/widgets.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// The Trix view of a table that plays Trix.
TrixMatchView trixView(TableState table) => table.view as TrixMatchView;

/// A Trix game's name as players say it.
String trixContractName(AppLocalizations l10n, TrixContract game) => switch (game) {
  TrixContract.king => l10n.trixKing,
  TrixContract.queens => l10n.trixQueens,
  TrixContract.diamonds => l10n.trixDiamonds,
  TrixContract.tricks => l10n.trixTricks,
  TrixContract.trix => l10n.trixTrix,
  TrixContract.complex => l10n.trixComplex,
};

/// What a Trix game costs or pays, in a few words (TRIX_RULES §4).
String trixContractHint(AppLocalizations l10n, TrixContract game) => switch (game) {
  TrixContract.king => l10n.trixKingHint,
  TrixContract.queens => l10n.trixQueensHint,
  TrixContract.diamonds => l10n.trixDiamondsHint,
  TrixContract.tricks => l10n.trixTricksHint,
  TrixContract.trix => l10n.trixTrixHint,
  TrixContract.complex => l10n.trixComplexHint,
};

/// The games of a kingdom, in the order the king sees them.
List<TrixContract> kingdomGames({required bool complex}) =>
    complex
        ? const [TrixContract.complex, TrixContract.trix]
        : const [
          TrixContract.king,
          TrixContract.queens,
          TrixContract.diamonds,
          TrixContract.tricks,
          TrixContract.trix,
        ];

/// Cards as their rank and a drawn suit, "Q♠ K♥": the suit is drawn, never a font glyph, so every
/// phone shows which queen it is. Each card is one left-to-right piece, so Arabic around it keeps
/// its order. [style] is the rank's; without it the rank takes the surrounding default text style.
InlineSpan cardsSpan(
  List<PlayingCard> cards, {
  double iconSize = 13,
  bool onDark = false,
  TextStyle? style,
}) => TextSpan(
  children: [
    for (final (i, card) in cards.indexed) ...[
      if (i > 0) const TextSpan(text: ' '),
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Row(
          key: ValueKey('card-label-${card.id}'),
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            Text(card.rankLabel, style: style),
            SuitIcon(card.suit, size: iconSize, color: suitColorFor(card.suit, onDark: onDark)),
          ],
        ),
      ),
    ],
  ],
);

/// "Doubled Q♠": what a seat doubled, with the suit of each card drawn.
InlineSpan doubledSpan(
  AppLocalizations l10n,
  List<PlayingCard> cards, {
  double iconSize = 13,
  bool onDark = false,
  TextStyle? style,
}) => TextSpan(
  children: [
    TextSpan(text: '${l10n.trixDoubled} '),
    cardsSpan(cards, iconSize: iconSize, onDark: onDark, style: style),
  ],
);
