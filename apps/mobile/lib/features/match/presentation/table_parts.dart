import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/stickers/presentation/sticker_image.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// Where a seat sits on screen, seen from the player (always at the bottom, GAME_RULES §1:
/// seats go clockwise, so the next seat is on the left). Not mirrored in Arabic.
enum TableSide { bottom, left, top, right }

TableSide sideOf(int seat, int mySeat) => TableSide.values[(seat - mySeat + 4) % 4];

/// A seat's picture: the player's avatar (or the bot's), ringed in gold while it is their move.
class SeatAvatar extends StatelessWidget {
  const SeatAvatar({
    required this.table,
    required this.seat,
    this.size = 52,
    this.ring = true,
    this.speaking = false,
    super.key,
  });

  final TableState table;
  final int seat;
  final double size;

  /// The player is talking in the voice call: the ring turns bright green.
  final bool speaking;

  /// The felt-coloured ring (gold on the seat to move); off on light screens.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final turn = table.view.status == MatchStatus.inRound && table.view.round.turn == seat;
    final avatar = PlayerAvatar(
      player: table.playerAt(seat),
      name: seatName(context.l10n, table, seat),
      size: size,
    );
    if (!ring) return avatar;
    final look = TableLookScope.of(context);
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color:
              speaking
                  ? LammaColors.speaking
                  : turn
                  ? look.accent
                  : look.box,
          width: 3,
        ),
      ),
      child: avatar,
    );
  }
}

/// A match player's picture: their avatar, or the robot for a bot.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({required this.player, required this.name, this.size = 52, super.key});

  final MatchPlayer player;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (player.isBot) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Color(0xFFD9D2C3), shape: BoxShape.circle),
        child: Icon(Icons.smart_toy_outlined, size: size / 2, color: LammaColors.ink),
      );
    }
    return Avatar(
      userId: player.userId ?? 'seat-${player.seat}',
      name: name,
      imageUrl: player.avatarUrl,
      size: size,
    );
  }
}

/// A seat's avatar with its marks: talking, muted or not in the call, and its chat hidden.
class SeatPicture extends StatelessWidget {
  const SeatPicture({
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

  /// The player hid this seat's chat.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          label: switch (voice) {
            SeatVoice.speaking => l10n.voiceSpeaking(seatName(l10n, table, seat)),
            SeatVoice.micMuted => l10n.voiceMicOff(seatName(l10n, table, seat)),
            SeatVoice.notInCall => l10n.voiceNotInCall(seatName(l10n, table, seat)),
            _ => null,
          },
          child: SeatAvatar(
            table: table,
            seat: seat,
            size: size,
            speaking: voice == SeatVoice.speaking,
          ),
        ),
        if (voice == SeatVoice.micMuted || voice == SeatVoice.notInCall)
          PositionedDirectional(
            start: -4,
            bottom: -2,
            child: CircleAvatar(
              key: ValueKey('seat-voice-${voice.name}-$seat'),
              radius: 11,
              backgroundColor: voice == SeatVoice.micMuted ? LammaColors.redSuit : look.box,
              child: Icon(
                voice == SeatVoice.micMuted ? Icons.mic_off_rounded : Icons.headset_off_rounded,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
        if (muted)
          PositionedDirectional(
            end: -4,
            bottom: -2,
            child: CircleAvatar(
              key: const Key('seat-muted'),
              radius: 11,
              backgroundColor: look.box,
              child: const Icon(Icons.speaker_notes_off_outlined, size: 13, color: Colors.white),
            ),
          ),
      ],
    );
  }
}

/// Another player's seat: avatar, name, what they called or took, and "auto" when a bot covers.
class SeatPanel extends StatelessWidget {
  const SeatPanel({
    required this.table,
    required this.seat,
    this.bubble,
    this.bubbleBelow = false,
    this.muted = false,
    this.onLongPress,
    this.voice = SeatVoice.none,
    this.badge,
    this.tag,
    super.key,
  });

  /// What the seat said or took, as its game words it.
  final SeatBadge? badge;

  /// What the seat is to the player, such as their partner.
  final String? tag;

  /// How the seat shows in the voice call.
  final SeatVoice voice;

  final TableState table;
  final int seat;

  /// The seat's latest chat message or sticker, shown over it for a moment.
  final ChatMessage? bubble;

  /// Shows [bubble] under the seat (the top seat, which has no room above it).
  final bool bubbleBelow;

  /// The player hid this seat's chat.
  final bool muted;

  /// Long press: hide or show this player's chat.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final badge = this.badge;
    final tag = this.tag;
    final message = bubble;
    final look = TableLookScope.of(context);
    final panel = SizedBox(
      key: ValueKey('seat-$seat'),
      width: 108,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              SeatPicture(table: table, seat: seat, voice: voice, muted: muted),
              if (tag != null)
                // Over the picture, not under the name: the seat stays as tall as any other.
                Positioned(
                  top: -8,
                  left: -25,
                  right: -25,
                  child: Center(
                    child: SeatPill(
                      key: ValueKey('seat-tag-$seat'),
                      span: TextSpan(text: tag),
                      background: look.partner,
                      foreground: LammaColors.ink,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            seatName(l10n, table, seat),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          if (badge != null) ...[
            const SizedBox(height: 4),
            SeatPill(
              key: ValueKey('seat-badge-$seat'),
              span: badge.text,
              background: switch (badge.tone) {
                SeatTone.quiet => look.box,
                SeatTone.said => LammaColors.surface,
                SeatTone.leading => look.accent,
              },
              foreground: badge.tone == SeatTone.quiet ? Colors.white : LammaColors.ink,
            ),
          ],
          if (table.autoSeats.contains(seat)) ...[
            const SizedBox(height: 4),
            SeatPill(
              key: ValueKey('seat-auto-$seat'),
              span: TextSpan(text: l10n.tableAuto),
              background: look.auto,
              foreground: look.onAuto,
            ),
          ],
        ],
      ),
    );
    return GestureDetector(
      onLongPress: onLongPress,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          panel,
          if (message != null)
            Positioned(
              top: bubbleBelow ? null : (message.stickerSent ? -112 : -36),
              bottom: bubbleBelow ? (message.stickerSent ? -112 : -36) : null,
              child: SeatBubble(seat: seat, message: message, sender: seatName(l10n, table, seat)),
            ),
        ],
      ),
    );
  }
}

/// What flashes over a seat: a chat message's one line, or a sticker growing in.
class SeatBubble extends StatelessWidget {
  const SeatBubble({required this.seat, required this.message, this.sender, super.key});

  final int seat;
  final ChatMessage message;

  /// Who sent it, named under a sticker (not under the player's own).
  final String? sender;

  @override
  Widget build(BuildContext context) {
    final sticker = message.sticker;
    if (message.stickerSent) {
      return sticker == null
          ? const SizedBox.shrink()
          : StickerBubble(key: ValueKey('seat-sticker-$seat'), sticker: sticker, sender: sender);
    }
    return ChatBubble(key: ValueKey('seat-bubble-$seat'), text: message.body);
  }
}

/// A chat message flashing over its sender's seat: one line, plain text.
class ChatBubble extends StatelessWidget {
  const ChatBubble({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 160),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: LammaColors.surface,
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, color: LammaColors.ink),
    ),
  );
}

/// A small rounded label at a seat: what it said, or what it is.
class SeatPill extends StatelessWidget {
  const SeatPill({
    required this.span,
    required this.background,
    required this.foreground,
    super.key,
  });

  final InlineSpan span;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
    child: Text.rich(
      span,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: foreground),
    ),
  );
}

/// The dark box in the centre of the felt while the seats call or bid.
class FeltBox extends StatelessWidget {
  const FeltBox({required this.label, required this.children, super.key});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: 170,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: TableLookScope.of(context).box,
      borderRadius: BorderRadius.circular(LammaRadii.card),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: TableLookScope.of(context).label),
        ),
        const SizedBox(height: 2),
        ...children,
      ],
    ),
  );
}

/// A small fact in the table's header.
class HeaderChip extends StatelessWidget {
  const HeaderChip({
    required this.text,
    this.background,
    this.foreground = Colors.white,
    super.key,
  });

  final InlineSpan text;

  /// The look's box colour unless the fact stands out.
  final Color? background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 32),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background ?? TableLookScope.of(context).box,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text.rich(
      text,
      maxLines: 1,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: foreground),
    ),
  );
}

/// The trick being played, each card in front of the seat that played it. A finished trick stays
/// a moment, then slides to its winner (≤ 300 ms, or at once with reduced motion).
class TrickArea extends StatefulWidget {
  const TrickArea({required this.round, required this.mySeat, this.after, super.key});

  final RoundView round;
  final int mySeat;

  /// Shown once the round is over and its last trick has gone to its winner.
  final Widget? after;

  /// How long a finished trick stays before it goes to its winner.
  static const hold = Duration(milliseconds: 900);
  static const slide = Duration(milliseconds: 280);

  @override
  State<TrickArea> createState() => _TrickAreaState();
}

class _TrickAreaState extends State<TrickArea> {
  CompletedTrick? _finished;
  bool _collecting = false;
  Timer? _timer;

  @override
  void didUpdateWidget(TrickArea old) {
    super.didUpdateWidget(old);
    final done = widget.round.completedTricks;
    if (done.length > old.round.completedTricks.length && done.isNotEmpty) {
      _timer?.cancel();
      setState(() {
        _finished = done.last;
        _collecting = false;
      });
      _timer = Timer(TrickArea.hold, () {
        if (!mounted) return;
        setState(() => _collecting = true);
        _timer = Timer(TrickArea.slide, () {
          if (mounted) setState(() => _finished = null);
        });
      });
    }
    // The next trick has started: the finished one leaves at once.
    if (widget.round.currentTrick.isNotEmpty && _finished != null) {
      _timer?.cancel();
      _finished = null;
      _collecting = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static Offset _spot(TableSide side) => switch (side) {
    TableSide.top => const Offset(64, 0),
    TableSide.right => const Offset(128, 56),
    TableSide.bottom => const Offset(64, 114),
    TableSide.left => const Offset(0, 56),
  };

  static double _tilt(TableSide side) => switch (side) {
    TableSide.right => 8 * math.pi / 180,
    TableSide.left => -8 * math.pi / 180,
    _ => 0,
  };

  static Offset _away(TableSide side) => switch (side) {
    TableSide.top => const Offset(64, -160),
    TableSide.right => const Offset(260, 56),
    TableSide.bottom => const Offset(64, 300),
    TableSide.left => const Offset(-140, 56),
  };

  /// A card's place: in front of whoever played it, or on its way to the trick's winner.
  Offset _where(TrickPlay play, CompletedTrick? finished, bool collecting) =>
      collecting && finished != null
          ? _away(sideOf(finished.winner, widget.mySeat))
          : _spot(sideOf(play.seat, widget.mySeat));

  @override
  Widget build(BuildContext context) {
    final finished = _finished;
    final after = widget.after;
    if (after != null && finished == null && widget.round.phase == RoundPhase.ended) return after;
    final collecting = _collecting && finished != null;
    final plays = finished?.plays ?? widget.round.currentTrick;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final mineOnTable = plays.any((play) => play.seat == widget.mySeat);
    return SizedBox(
      key: const Key('trick-area'),
      width: 180,
      height: 190,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!mineOnTable && widget.round.phase == RoundPhase.playing)
            Positioned(
              left: _spot(TableSide.bottom).dx,
              top: _spot(TableSide.bottom).dy,
              child: Container(
                width: 52,
                height: 76,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: TableLookScope.of(context).outline, width: 2),
                ),
              ),
            ),
          for (final play in plays)
            AnimatedPositioned(
              key: ValueKey('trick-card-${play.card.id}'),
              duration: reduceMotion ? Duration.zero : TrickArea.slide,
              curve: Curves.easeIn,
              left: _where(play, finished, collecting).dx,
              top: _where(play, finished, collecting).dy,
              child: Transform.rotate(
                angle: _tilt(sideOf(play.seat, widget.mySeat)),
                child: PlayingCardView(card: play.card, width: 52),
              ),
            ),
        ],
      ),
    );
  }
}

/// The player's hand, fanned left to right. In the play phase the cards they may play are
/// raised and the rest dimmed; a tap picks a card and a second tap (or a swipe up) plays it.
class HandView extends StatefulWidget {
  const HandView({
    required this.hand,
    required this.playable,
    required this.pending,
    required this.onPlay,
    super.key,
  });

  final List<PlayingCard> hand;

  /// Null outside the player's turn to play: nothing raised, nothing dimmed.
  final Set<PlayingCard>? playable;
  final PlayingCard? pending;
  final ValueChanged<PlayingCard> onPlay;

  @override
  State<HandView> createState() => _HandViewState();
}

class _HandViewState extends State<HandView> {
  PlayingCard? _selected;

  @override
  void didUpdateWidget(HandView old) {
    super.didUpdateWidget(old);
    if (widget.playable == null || !(widget.playable?.contains(_selected) ?? false)) {
      _selected = null;
    }
  }

  void _tap(PlayingCard card) {
    final playable = widget.playable;
    if (playable == null || !playable.contains(card) || widget.pending != null) return;
    if (_selected == card) {
      widget.onPlay(card);
    } else {
      setState(() => _selected = card);
    }
  }

  void _swipe(PlayingCard card, DragEndDetails details) {
    final playable = widget.playable;
    if (playable == null || !playable.contains(card) || widget.pending != null) return;
    if ((details.primaryVelocity ?? 0) < -200) widget.onPlay(card);
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.hand;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth - 16, 420);
        final cardWidth = cards.length > 10 ? 50.0 : 56.0;
        final step =
            cards.length <= 1
                ? 0.0
                : math.min(cardWidth * 0.7, (width - cardWidth) / (cards.length - 1));
        final total = cardWidth + step * math.max(cards.length - 1, 0);
        final start = (constraints.maxWidth - total) / 2;
        final playable = widget.playable;
        return SizedBox(
          height: cardWidth * PlayingCardView.aspect + 30,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              children: [
                for (final (i, card) in cards.indexed)
                  AnimatedPositioned(
                    key: ValueKey('hand-card-${card.id}'),
                    duration:
                        MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 150),
                    left: start + step * i,
                    top: _lift(card, playable),
                    child: GestureDetector(
                      onTap: () => _tap(card),
                      onVerticalDragEnd: (details) => _swipe(card, details),
                      child: PlayingCardView(
                        card: card,
                        width: cardWidth,
                        dimmed: playable != null && !playable.contains(card),
                        selected: card == _selected || card == widget.pending,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  double _lift(PlayingCard card, Set<PlayingCard>? playable) {
    if (card == _selected || card == widget.pending) return 0;
    if (playable != null && playable.contains(card)) return 12;
    return 28;
  }
}

/// Rebuilds once a second until [until], so clocks count down; quiet once the time is up.
class Countdown extends StatefulWidget {
  const Countdown({required this.until, required this.builder, super.key});

  final DateTime? until;
  final Widget Function(BuildContext context, Duration left) builder;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  Duration get _left {
    final until = widget.until;
    if (until == null) return Duration.zero;
    final left = until.difference(clock.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final left = _left;
    if (left == Duration.zero) return;
    final toNextSecond = left.inMilliseconds % 1000;
    _timer = Timer(Duration(milliseconds: toNextSecond == 0 ? 1000 : toNextSecond), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _left);
}

/// Whose move it is and how long they have: "Your turn · 0:21 left".
class TurnLine extends StatelessWidget {
  const TurnLine({required this.table, super.key});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final view = table.view;
    final round = view.round;
    final turn = round.turn;
    if (view.status != MatchStatus.inRound || turn == null) return const SizedBox(height: 22);
    final deadline = view.deadline;
    return Countdown(
      until: deadline,
      builder: (context, left) => _line(context, deadline == null ? view.turnTimeout : left),
    );
  }

  Widget _line(BuildContext context, Duration left) {
    final l10n = context.l10n;
    final view = table.view;
    final round = view.round;
    final turn = round.turn!;
    final time = clockText(left);
    final led = round.ledSuit;
    final mustFollow =
        round.phase == RoundPhase.playing &&
        led != null &&
        round.hand.any((card) => card.suit == led);
    final InlineSpan text;
    if (turn == view.seat) {
      text =
          mustFollow
              ? sentenceWith(
                (slot) => l10n.tableYourTurnFollow(slot, time),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SuitIconOnFelt(suit: led),
                ),
              )
              : TextSpan(text: l10n.tableYourTurn(time));
    } else {
      text = TextSpan(text: l10n.tableTheirTurn(seatName(l10n, table, turn), time));
    }
    return Text.rich(
      text,
      key: const Key('table-turn'),
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 14,
        fontWeight: turn == view.seat ? FontWeight.w700 : FontWeight.w500,
        color: turn == view.seat ? Colors.white : TableLookScope.of(context).softText,
      ),
    );
  }
}

/// A suit in light colours, for sentences on the felt.
class SuitIconOnFelt extends StatelessWidget {
  const SuitIconOnFelt({required this.suit, super.key});

  final Suit suit;

  @override
  Widget build(BuildContext context) =>
      Text.rich(trumpSpan(context.l10n, Trump.values[suit.index], onDark: true));
}
