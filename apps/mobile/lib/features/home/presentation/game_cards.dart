import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/home/presentation/game_drawing.dart';

/// Every game of the app as a card to tap: three in a row (Jan 1, with Trix), so Home stays as short
/// as it was with two. A fourth game wraps to a second row, centred.
class GameCards extends StatelessWidget {
  const GameCards({
    required this.onPlay,
    this.games = GameType.values,
    this.opening,
    this.enabled = true,
    super.key,
  });

  final List<GameType> games;

  final ValueChanged<GameType> onPlay;

  /// The game whose room is being opened: its card shows progress.
  final GameType? opening;

  /// False while a room is being opened, by a card or by a code.
  final bool enabled;

  static const _gap = 14.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = math.min(games.length, 3);
        final width = (constraints.maxWidth - _gap * (columns - 1)) / columns;
        return Column(
          children: [
            for (var row = 0; row < games.length; row += columns) ...[
              if (row > 0) const SizedBox(height: _gap),
              // Cards in a row are as tall as the tallest, so their buttons line up.
              IntrinsicHeight(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, game) in games.skip(row).take(columns).indexed) ...[
                      if (i > 0) const SizedBox(width: _gap),
                      SizedBox(
                        width: width,
                        child: _GameCard(
                          game: game,
                          // Three in a row on a phone: smaller text, so a card stays a card.
                          compact: width < 150,
                          opening: opening == game,
                          onPlay: enabled ? () => onPlay(game) : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One game. The whole card is a single button, also to screen readers; the gold shape at the bottom
/// is what shows it.
class _GameCard extends StatefulWidget {
  const _GameCard({
    required this.game,
    required this.opening,
    required this.onPlay,
    this.compact = false,
  });

  final GameType game;
  final bool compact;
  final bool opening;
  final VoidCallback? onPlay;

  @override
  State<_GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<_GameCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final game = widget.game;
    final name = gameName(l10n, game);
    final hint = switch (game) {
      GameType.estimation => l10n.homeEstimationHint,
      GameType.tarneeb => l10n.homeTarneebHint,
      GameType.trix => l10n.homeTrixHint,
    };
    final enabled = widget.onPlay != null;
    final lit = enabled && (_hovered || _focused);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: l10n.homePlayGame(name, hint),
      child: Material(
        color: LammaColors.ground,
        elevation: lit ? 10 : 5,
        shadowColor: Colors.black,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: lit ? LammaColors.gold : const Color(0xFFD9CDB2),
            width: lit ? 3 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('home-play-${game.wire}'),
          onTap: widget.onPlay,
          // The gold edge marks the card; the default grey would dull its text.
          hoverColor: Colors.transparent,
          focusColor: LammaColors.gold.withValues(alpha: 0.12),
          onHover: (hovered) => setState(() => _hovered = hovered),
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: ExcludeSemantics(
            child: Padding(
              padding:
                  widget.compact
                      ? const EdgeInsets.fromLTRB(6, 12, 6, 8)
                      : const EdgeInsets.fromLTRB(12, 18, 12, 12),
              child: Column(
                children: [
                  GameDrawing(game),
                  SizedBox(height: widget.compact ? 8 : 14),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: widget.compact ? 16 : 19,
                      fontWeight: FontWeight.w700,
                      color: LammaColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    textAlign: TextAlign.center,
                    maxLines: widget.compact ? 2 : null,
                    overflow: widget.compact ? TextOverflow.ellipsis : null,
                    style: TextStyle(
                      fontSize: widget.compact ? 12 : 14,
                      height: 1.3,
                      color: LammaColors.muted,
                    ),
                  ),
                  SizedBox(height: widget.compact ? 8 : 12),
                  const Spacer(),
                  _PlayButton(enabled: enabled || widget.opening, opening: widget.opening),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.enabled, required this.opening});

  final bool enabled;
  final bool opening;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LammaRadii.control),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors:
              enabled
                  ? const [Color(0xFFF3BF5C), LammaColors.gold]
                  : const [Color(0xFFE9DDC3), Color(0xFFE9DDC3)],
        ),
        // A darker lower edge and a shadow: it reads as something to press.
        boxShadow:
            enabled
                ? const [
                  BoxShadow(color: Color(0xFFA8701A), offset: Offset(0, 2.5)),
                  BoxShadow(color: Color(0x33000000), offset: Offset(0, 5), blurRadius: 8),
                ]
                : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (opening)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: LammaColors.ink),
            )
          else ...[
            // Points the way the text runs.
            RotatedBox(
              quarterTurns: Directionality.of(context) == TextDirection.rtl ? 2 : 0,
              child: const Icon(Icons.play_arrow_rounded, size: 24, color: LammaColors.ink),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                context.l10n.homePlay,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: LammaColors.ink,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
