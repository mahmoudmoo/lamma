import 'package:lamma/l10n/gen/app_localizations.dart';

/// The card games a room can play (`GameTypeSchema` in `packages/shared`).
enum GameType {
  estimation('ESTIMATION'),
  tarneeb('TARNEEB'),
  trix('TRIX');

  const GameType(this.wire);

  final String wire;

  /// A payload without a game is from before there was a second one: Estimation.
  static GameType parse(Object? value) {
    if (value == null) return estimation;
    return values.firstWhere(
      (game) => game.wire == value,
      orElse: () => throw FormatException('Unknown game: $value'),
    );
  }
}

/// The games the app tells the API it can show (`x-lamma-games`, `auth.games`): every one it has
/// a table for. The API refuses the others, and reads silence as Estimation only (LAM-74).
const List<GameType> declaredGames = GameType.values;

/// The game's name as players say it.
String gameName(AppLocalizations l10n, GameType game) => switch (game) {
  GameType.estimation => l10n.gameEstimation,
  GameType.tarneeb => l10n.gameTarneeb,
  GameType.trix => l10n.gameTrix,
};
