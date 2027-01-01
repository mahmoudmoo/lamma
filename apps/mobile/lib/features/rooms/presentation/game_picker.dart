import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';

/// Asks which game, in a sheet; null when closed without choosing.
Future<GameType?> showGamePicker(BuildContext context, {required String title}) =>
    showModalBottomSheet<GameType>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: LammaColors.ground,
      builder: (_) => _GamePicker(title: title),
    );

class _GamePicker extends StatelessWidget {
  const _GamePicker({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('game-picker'),
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 12),
            for (final game in GameType.values) ...[
              Material(
                color: LammaColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(LammaRadii.card),
                  side: const BorderSide(color: LammaColors.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: ValueKey('game-${game.wire}'),
                  leading: const Icon(Icons.style_outlined, color: LammaColors.felt),
                  title: Text(
                    gameName(l10n, game),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(switch (game) {
                    GameType.estimation => l10n.gameEstimationHint,
                    GameType.tarneeb => l10n.gameTarneebHint,
                    GameType.trix => l10n.gameTrixHint,
                  }),
                  onTap: () => Navigator.of(context).pop(game),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}
