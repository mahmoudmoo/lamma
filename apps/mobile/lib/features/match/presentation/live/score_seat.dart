import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/motion/trick_won_mark.dart';
import 'package:lamma/features/match/presentation/live/score_count.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_games.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// Points lost, on a look's box.
Color _lost() => suitColorFor(Suit.hearts, onDark: true);

/// The score beside a player: ink on the look's accent, in the same place in both languages.
class ScoreBadge extends StatelessWidget {
  const ScoreBadge({required this.table, required this.seat, super.key});

  final TableState table;
  final int seat;

  @override
  Widget build(BuildContext context) {
    final view = table.view;
    final live = tableGameOf(view.gameType).live;
    // While a match's last trick is shown, the total is still the one before it: the results count
    // the last round in.
    final toCome =
        view.status == MatchStatus.ended && view.roundsScored > 0 ? live.points(table, seat) : 0;
    final total = live.total(table, seat) - toCome;
    return Semantics(
      // The final number: a screen reader should not hear it count.
      label: context.l10n.seatScore(ltrIsolate(pointsText(total))),
      excludeSemantics: true,
      child: Container(
        key: ValueKey('seat-score-$seat'),
        constraints: const BoxConstraints(minWidth: 32, minHeight: 22),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: TableLookScope.of(context).accent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: ScoreCount(
            value: total,
            builder:
                (context, shown) => Text(
                  pointsText(shown),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: LammaColors.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

/// A seat's picture with its score on the corner; between rounds the round's points cover the
/// picture, where nothing else can be in their way.
class ScoredPicture extends StatelessWidget {
  const ScoredPicture({
    required this.table,
    required this.seat,
    this.size = 52,
    this.voice = SeatVoice.none,
    this.muted = false,
    super.key,
  });

  final TableState table;
  final int seat;
  final double size;
  final SeatVoice voice;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final motion = TableMotionScope.maybeOf(context);
    return Padding(
      // Room for the badge, so the seat's own box holds all of it.
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Stack(
        // Where the cards fly from and to.
        key: motion?.seat(seat),
        clipBehavior: Clip.none,
        children: [
          SeatPicture(table: table, seat: seat, size: size, voice: voice, muted: muted),
          if (table.view.showsRoundScore)
            Positioned.fill(child: _RoundPoints(table: table, seat: seat))
          else if (motion != null)
            Positioned.fill(child: Center(child: TrickWonMark(motion: motion, seat: seat))),
          Positioned(
            // Kept while the points come and go before it, or the total would not count.
            key: const ValueKey('score'),
            top: -8,
            right: -10,
            child: ScoreBadge(table: table, seat: seat),
          ),
        ],
      ),
    );
  }
}

class _RoundPoints extends StatelessWidget {
  const _RoundPoints({required this.table, required this.seat});

  final TableState table;
  final int seat;

  @override
  Widget build(BuildContext context) {
    final points = tableGameOf(table.view.gameType).live.points(table, seat);
    final look = TableLookScope.of(context);
    return Semantics(
      label: context.l10n.seatPoints(ltrIsolate(signedPoints(points))),
      excludeSemantics: true,
      child: Container(
        key: ValueKey('seat-points-$seat'),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: look.box,
          border: Border.all(color: points > 0 ? look.accent : look.outline, width: 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            signedPoints(points),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: switch (points) {
                > 0 => look.accent,
                < 0 => _lost(),
                _ => Colors.white,
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Whether a seat took what it said, as a mark on the look's box or accent.
class MadeMark extends StatelessWidget {
  const MadeMark({required this.made, required this.color, super.key});

  final bool made;
  final Color color;

  @override
  Widget build(BuildContext context) => Icon(
    made ? Icons.check_rounded : Icons.close_rounded,
    key: Key(made ? 'seat-made' : 'seat-missed'),
    size: 15,
    color: color,
    semanticLabel: made ? context.l10n.seatMade : context.l10n.seatMissed,
  );
}

/// Another player's seat: the picture with its score, the name, and what they said
/// and took on two lines. It stands at the sides, in a column the played cards never reach, and
/// lies flat at the top, where height is short.
class ScoreSeat extends StatelessWidget {
  const ScoreSeat({
    required this.table,
    required this.seat,
    required this.flat,
    this.muted = false,
    this.onLongPress,
    this.voice = SeatVoice.none,
    this.bubble,
    this.pictureSize = 56,
    this.counted = false,
    super.key,
  });

  final TableState table;
  final int seat;

  /// In play, what the seat bid and won in big numbers instead of a line of text (LAM-93).
  final bool counted;

  /// How big the player's picture is: bigger where the table has the room (Dec 31).
  final double pictureSize;

  /// The picture beside the words, not over them.
  final bool flat;
  final bool muted;

  /// Long press: hide or show this player's chat.
  final VoidCallback? onLongPress;
  final SeatVoice voice;

  /// A message to show over the seat, from its outer edge inwards. Null where there is no room
  /// over it; the table then shows it in the middle.
  final ChatMessage? bubble;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final game = tableGameOf(table.view.gameType);
    final tag = game.seatTag(l10n, table, seat);
    final message = bubble;
    final picture = ScoredPicture(
      table: table,
      seat: seat,
      size: pictureSize,
      voice: voice,
      muted: muted,
    );
    final words = [
      if (tag != null)
        SeatPill(
          key: ValueKey('seat-tag-$seat'),
          span: TextSpan(text: tag),
          background: look.partner,
          foreground: LammaColors.ink,
        ),
      Text(
        seatName(l10n, table, seat),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // Big enough to read across the table (Dec 31).
        style: const TextStyle(
          fontSize: 15,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      if (counted ? game.live.count(l10n, table, seat) : null case final count?)
        SeatCountPill(
          key: ValueKey('seat-count-$seat'),
          count: count,
          name: seatName(l10n, table, seat),
          made: table.view.showsRoundScore ? game.live.made(table, seat) : null,
          // Lying flat at the top there is no height for them.
          dots: !flat,
        )
      else if (game.seatBadge(l10n, table, seat) case final badge?)
        _Said(table: table, seat: seat, tone: badge.tone, live: game.live),
      if (table.autoSeats.contains(seat))
        SeatPill(
          key: ValueKey('seat-auto-$seat'),
          span: TextSpan(text: l10n.tableAuto),
          background: look.auto,
          foreground: look.onAuto,
        ),
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: flat ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        for (final (i, word) in words.indexed) ...[if (i > 0) const SizedBox(height: 3), word],
      ],
    );
    return GestureDetector(
      // The whole seat answers a long press, the gaps between its parts too.
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          KeyedSubtree(
            key: ValueKey('seat-$seat'),
            child:
                flat
                    ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [picture, const SizedBox(width: 2), Flexible(child: column)],
                    )
                    : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [picture, const SizedBox(height: 3), column],
                    ),
          ),
          if (message != null)
            Positioned(
              top: message.stickerSent ? -108 : -34,
              left: sideOf(seat, table.view.seat) == TableSide.left ? 0 : null,
              right: sideOf(seat, table.view.seat) == TableSide.right ? 0 : null,
              child: SeatBubble(seat: seat, message: message, sender: seatName(l10n, table, seat)),
            ),
        ],
      ),
    );
  }
}

/// What a seat said and took, and after the round whether that came true.
class _Said extends StatelessWidget {
  const _Said({required this.table, required this.seat, required this.tone, required this.live});

  final TableState table;
  final int seat;
  final SeatTone tone;
  final LiveScores live;

  @override
  Widget build(BuildContext context) {
    final look = TableLookScope.of(context);
    final lines = live.said(context.l10n, table, seat);
    final made = table.view.showsRoundScore ? live.made(table, seat) : null;
    final ink = tone == SeatTone.quiet ? Colors.white : LammaColors.ink;
    return Container(
      key: ValueKey('seat-badge-$seat'),
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: switch (tone) {
          SeatTone.quiet => look.box,
          SeatTone.said => LammaColors.surface,
          SeatTone.leading => look.accent,
        },
        borderRadius: BorderRadius.circular(11),
      ),
      // Smaller rather than cut: a call or a count that ends in "…" says nothing.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w700, color: ink),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final line in lines) Text.rich(line, maxLines: 1)],
              ),
              if (made != null) ...[
                const SizedBox(width: 3),
                MadeMark(made: made, color: made || tone != SeatTone.quiet ? ink : _lost()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What a seat bid and has won, in numbers big enough to read across the table, with a dot for
/// each trick the bid needs (LAM-93).
class SeatCountPill extends StatelessWidget {
  const SeatCountPill({
    required this.count,
    required this.name,
    this.made,
    this.dots = true,
    super.key,
  });

  final SeatCount count;

  /// Who it is, for a screen reader.
  final String name;

  /// After the round: whether the bid came true.
  final bool? made;

  /// The dots under the numbers.
  final bool dots;

  static const _dot = 8.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final soft = look.softText;
    final bid = count.bid;
    final target = count.target ?? 0;
    Widget column(InlineSpan label, String value, Color color, Key key) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          label,
          maxLines: 1,
          style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: soft),
        ),
        Text(
          value,
          key: key,
          maxLines: 1,
          style: TextStyle(
            fontSize: 20,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final numbers = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (bid != null && count.label != null) ...[
          column(count.label!, bid, look.accent, const Key('count-bid')),
          Container(
            width: 1,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 9),
            color: Colors.white24,
          ),
        ],
        column(
          TextSpan(text: l10n.seatCountWon),
          '${count.won}',
          Colors.white,
          const Key('count-won'),
        ),
        if (made != null) ...[
          const SizedBox(width: 4),
          MadeMark(made: made!, color: made! ? look.accent : _lost()),
        ],
      ],
    );
    // One dot per trick the bid needs, filled as they come; tricks over the bid in red.
    final shown = target == 0 ? 0 : math.max(target, count.won);
    return Semantics(
      label:
          bid == null
              ? l10n.seatCountWonLabel(name, count.won)
              : l10n.seatCountLabel(name, bid, count.won),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 3, 10, 4),
        decoration: BoxDecoration(color: look.box, borderRadius: BorderRadius.circular(12)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: numbers),
            if (dots && shown > 0)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 7 * (_dot + 3)),
                  child: Wrap(
                    key: const Key('count-dots'),
                    textDirection: TextDirection.ltr,
                    alignment: WrapAlignment.center,
                    spacing: 3,
                    runSpacing: 3,
                    children: [
                      for (var i = 0; i < shown; i++)
                        Container(
                          width: _dot,
                          height: _dot,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                i >= target
                                    ? _lost()
                                    : i < count.won
                                    ? look.accent
                                    : null,
                            border: i < count.won ? null : Border.all(color: soft, width: 1.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
