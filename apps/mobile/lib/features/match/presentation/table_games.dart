import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_table.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_table.dart';
import 'package:lamma/features/match/presentation/trix/trix_table.dart';

/// The table of each game: a [GameType] without one does not compile.
TableGame tableGameOf(GameType game) => switch (game) {
  GameType.estimation => const EstimationTable(),
  GameType.tarneeb => const TarneebTable(),
  GameType.trix => const TrixTable(),
};
