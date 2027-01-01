import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/trix_models.dart';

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
