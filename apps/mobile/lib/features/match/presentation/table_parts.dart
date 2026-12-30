import 'dart:async';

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
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/stickers/presentation/sticker_image.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// Where a seat sits on screen, seen from the player (always at the bottom, GAME_RULES §1: play
/// goes counter-clockwise, so the next seat is on the right). Not mirrored in Arabic.
enum TableSide { bottom, left, top, right }

/// The seat after mine sits on my right, the one before it on my left, my partner opposite.
const List<TableSide> _aroundMe = [
  TableSide.bottom,
  TableSide.right,
  TableSide.top,
  TableSide.left,
];

TableSide sideOf(int seat, int mySeat) => _aroundMe[(seat - mySeat + 4) % 4];

/// The seat that sits at [side], seen from [mySeat]: the inverse of [sideOf].
int seatAtSide(TableSide side, int mySeat) => (mySeat + _aroundMe.indexOf(side)) % 4;

/// A seat's picture: the player's avatar (or the bot's), ringed in gold while it is their move.
class SeatAvatar extends StatelessWidget {
  const SeatAvatar({
    required this.table,
    required this.seat,
    this.size = 52,
    this.speaking = false,
    super.key,
  });

  final TableState table;
  final int seat;
  final double size;

  /// The player is talking in the voice call: the ring turns bright green.
  final bool speaking;

  @override
  Widget build(BuildContext context) {
    final turn = table.view.status == MatchStatus.inRound && table.view.round.turn == seat;
    final avatar = PlayerAvatar(
      player: table.playerAt(seat),
      name: seatName(context.l10n, table, seat),
      size: size,
    );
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
/// Header chips on one line, for the bar of a phone held sideways.
abstract final class HeaderChips {
  static Widget inLine(List<Widget> chips) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, chip) in chips.indexed) ...[if (i > 0) const SizedBox(width: 6), chip],
    ],
  );
}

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
