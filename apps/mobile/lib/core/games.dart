import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

/// The card games a room can play (`GameTypeSchema` in `packages/shared`).
enum GameType {
  estimation('ESTIMATION'),
  tarneeb('TARNEEB');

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

/// Whether this build offers Tarneeb: `--dart-define=TARNEEB=true`, off in every released build
/// until Tarneeb has a table (LAM-76 removes this flag). Off, the app shows and sends exactly what
/// it did when Estimation was its only game.
final tarneebEnabledProvider = Provider<bool>((ref) => const bool.fromEnvironment('TARNEEB'));

/// The games the app tells the API it can show (`x-lamma-games`, `auth.games`). Empty says
/// nothing, which the API reads as Estimation only.
final declaredGamesProvider = Provider<List<GameType>>(
  (ref) => ref.watch(tarneebEnabledProvider) ? GameType.values : const [],
);

/// The game's name as players say it.
String gameName(AppLocalizations l10n, GameType game) => switch (game) {
  GameType.estimation => l10n.gameEstimation,
  GameType.tarneeb => l10n.gameTarneeb,
};

/// The line under the brand: it names the games the app offers.
String appTagline(AppLocalizations l10n, {required bool tarneeb}) =>
    tarneeb ? l10n.appTaglineGames : l10n.appTagline;
