import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/chat/presentation/chat_sheet.dart';
import 'package:lamma/features/looks/presentation/table_look_button.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live/motion/dealt_backs.dart';
import 'package:lamma/features/match/presentation/live/motion/fan_hand.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/motion/trump_flash.dart';
import 'package:lamma/features/match/presentation/live/score_seat.dart';
import 'package:lamma/features/match/presentation/table_game.dart';
import 'package:lamma/features/match/presentation/table_games.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/stickers/presentation/sticker_sheet.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// The table (LAM-81): every seat with its score, and no screen between rounds.
///
/// Each part has its own room, so nothing covers a score or what a seat said: the side seats keep to
/// a column beside the played cards, the top seat lies flat above them, and the voice and look
/// buttons are in the corners under the side seats.
///
/// It also owns the table's movements (LAM-82, [TableMotion]) and says when a deal is shown and
/// when everything stops moving.
class ScoreFelt extends StatefulWidget {
  const ScoreFelt({
    required this.table,
    required this.onLeave,
    required this.onAct,
    required this.bubbles,
    required this.muted,
    required this.onSeatLongPress,
    required this.voices,
    required this.myId,
    required this.nextRound,
    super.key,
  });

  /// The bar with the way out, the chat and, over its middle, the strip's tab.
  static const barHeight = 52.0;

  /// The seats of a wide window stay around the cards.
  static const maxWidth = 760.0;

  /// Width of the move popup in the middle of the screen.
  static const popupWidth = 420.0;

  /// A phone held sideways: wider than tall and too short for the player's own line under the hand.
  /// A desktop window is taller, so it keeps it.
  static bool sideways(Size size) => size.width > size.height && size.height < 600;

  final TableState table;
  final VoidCallback onLeave;
  final ValueChanged<MatchAction> onAct;

  /// Chat messages and stickers showing at their seats.
  final Map<int, ChatMessage> bubbles;

  /// Seats whose chat the player hid.
  final Set<int> muted;
  final ValueChanged<int> onSeatLongPress;

  /// How each human seat shows in the voice call.
  final Map<int, SeatVoice> voices;
  final String? myId;

  /// When the next round starts, between two rounds.
  final DateTime nextRound;

  @override
  State<ScoreFelt> createState() => _ScoreFeltState();
}

class _ScoreFeltState extends State<ScoreFelt> with TickerProviderStateMixin {
  late final _motion = TableMotion(this);

  /// A hidden app draws nothing: what was moving when it went away is over when it is back.
  late final AppLifecycleListener _lifecycle;
  bool _opened = false;

  TableState get table => widget.table;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _motion.cut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    // The match has just started: its first deal. Any other way in shows the table as it is.
    if (table.live && table.view.roundNumber == 1 && isDealt(table) && !_still) {
      _motion.startDeal();
    }
  }

  @override
  void didUpdateWidget(ScoreFelt old) {
    super.didUpdateWidget(old);
    if (old.table.view.version == table.view.version) return;
    if (!followsOn(old.table, table)) {
      _motion.cut();
    } else if (isNewDeal(old.table, table)) {
      _motion.cut();
      if (isDealt(table) && !_still) _motion.startDeal();
    } else if (!isDealt(table)) {
      _motion.finishDeal();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TableMotionScope(
    motion: _motion,
    child: Listener(onPointerDown: (_) => _motion.finishDeal(), child: _table(context)),
  );

  Widget _table(BuildContext context) {
    final view = table.view;
    final round = view.round;
    final game = tableGameOf(view.gameType);
    final myTurn = view.status == MatchStatus.inRound && view.myTurn;
    final panel = myTurn ? game.movePanel(context, table, widget.onAct) : null;
    final pending = table.pending;
    final felt = Expanded(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ScoreFelt.maxWidth),
          child: LayoutBuilder(builder: (context, box) => _seats(context, game, box.biggest)),
        ),
      ),
    );
    final sideways = ScoreFelt.sideways(MediaQuery.sizeOf(context));
    final hand = FanHand(
      motion: _motion,
      low: sideways,
      hand: round.hand,
      playable:
          myTurn && round.phase == RoundPhase.playing
              ? {for (final action in view.legal.whereType<PlayCardAction>()) action.card}
              : null,
      pending: pending is PlayCardAction ? pending.card : null,
      onPlay: (card) => widget.onAct(PlayCardAction(card)),
    );
    // Sideways there is no room for the player's own line, or for lines of their own for the
    // header and whose turn it is: they go up in the bar, either side of the score tab, and the
    // felt keeps the height for the cards played to the table (Dec 30).
    final turn = Row(
      mainAxisSize: sideways ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (sideways) ...[
          SeatAvatar(table: table, seat: view.seat, size: 22),
          const SizedBox(width: 4),
          ScoreBadge(table: table, seat: view.seat),
          const SizedBox(width: 8),
        ],
        Flexible(child: TurnLine(table: table)),
      ],
    );
    return Stack(
      children: [
        Column(
          children: [
            _Bar(
              table: table,
              onLeave: widget.onLeave,
              turn: sideways ? turn : null,
              header: sideways ? game.live.header(context, table, inBar: true) : null,
            ),
            if (!sideways) game.live.header(context, table),
            felt,
            if (!sideways) ...[turn, const SizedBox(height: 6)],
            hand,
            if (!sideways) _MyLine(table: table, game: game),
          ],
        ),
        // Dec 30: a move to choose (Dash Call, call, estimate) pops up in the middle of the screen,
        // over the felt, and leaves the hand in view to choose by.
        if (panel != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: FanHand.heightOf(low: sideways),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: ScoreFelt.popupWidth),
                  child: DecoratedBox(
                    key: const Key('table-popup'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(LammaRadii.sheet),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8)),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(LammaRadii.sheet),
                      child: SingleChildScrollView(child: panel),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _seats(BuildContext context, TableGame game, Size size) {
    final me = table.view.seat;
    // Little height, as on a phone held sideways: the top seat lies lower and the cards played to
    // the table lie wide between the side seats, which have the width for bigger pictures.
    final short = size.height < 360;
    // The cards and their tilt take 196 px in the middle.
    final side = math.min(short ? 150 : 120, math.max((size.width - 196) / 2, 56)).toDouble();
    final topWidth = math.min(size.width - 2 * side - 46, 260).toDouble();
    final topHeight = short ? 58.0 : 74.0;
    // One row of round buttons, or two while in a call.
    final corner = short ? 58.0 : 120.0;
    int seatAt(TableSide side) => seatAtSide(side, me);
    ScoreSeat seat(TableSide side) => ScoreSeat(
      table: table,
      seat: seatAt(side),
      flat: side == TableSide.top,
      muted: widget.muted.contains(seatAt(side)),
      onLongPress: () => widget.onSeatLongPress(seatAt(side)),
      voice: widget.voices[seatAt(side)] ?? SeatVoice.none,
      bubble: short || side == TableSide.top ? null : widget.bubbles[seatAt(side)],
      // Dec 31: pictures a size bigger, most of all at the sides of a phone held sideways.
      pictureSize: switch (side) {
        TableSide.top => short ? 46 : 56,
        _ => short ? 66 : 56,
      },
    );
    Widget? bubble(int seat) => switch (widget.bubbles[seat]) {
      null => null,
      final message => SeatBubble(
        seat: seat,
        message: message,
        sender: seat == me ? null : seatName(context.l10n, table, seat),
      ),
    };
    final top = seatAt(TableSide.top);
    return Stack(
      children: [
        // Under every seat and card.
        Positioned.fill(child: TrumpRing(motion: _motion)),
        // Not mirrored in Arabic: a seat is where it is at a real table (Standards §11).
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topHeight,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: topWidth),
                child: seat(TableSide.top),
              ),
            ),
          ),
        ),
        for (final where in const [TableSide.left, TableSide.right])
          Positioned(
            top: short ? 0 : topHeight,
            bottom: corner,
            left: where == TableSide.left ? 2 : null,
            right: where == TableSide.right ? 2 : null,
            width: side,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: side, child: seat(where)),
              ),
            ),
          ),
        if (short)
          // The round buttons stay in the corners under the side seats, so the cards reach the
          // bottom.
          Positioned(
            top: topHeight,
            bottom: 8,
            left: side + 4,
            right: side + 4,
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: _centre(context, game, wide: true)),
            ),
          )
        else
          Align(alignment: const Alignment(0, 0.1), child: _centre(context, game)),
        PositionedDirectional(
          start: 8,
          bottom: 8,
          child: VoiceButtons(
            roomId: table.roomId,
            myId: widget.myId,
            direction: short ? Axis.horizontal : Axis.vertical,
          ),
        ),
        const PositionedDirectional(end: 8, bottom: 8, child: TableLookButton()),
        Positioned.fill(child: DealtBacks(motion: _motion, mySeat: me)),
        // Bubbles last, each where no score is: beside the top seat, over the middle when height is
        // short, and under the cards for the player's own.
        if (short)
          for (final where in const [TableSide.left, TableSide.top, TableSide.right])
            if (bubble(seatAt(where)) case final message?)
              Positioned(
                top: topHeight + 2,
                bottom: 0,
                left: side + 4,
                right: side + 4,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: message,
                ),
              ),
        if (!short)
          if (bubble(top) case final message?)
            Positioned(
              top: 6,
              left: (size.width + topWidth) / 2,
              right: 2,
              child: Align(alignment: Alignment.topLeft, child: message),
            ),
        if (bubble(me) case final message?)
          Positioned(
            top: topHeight,
            bottom: 2,
            left: side + 4,
            right: side + 4,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: message,
            ),
          ),
      ],
    );
  }

  Widget _centre(BuildContext context, TableGame game, {bool wide = false}) => switch (table
      .view
      .round
      .phase) {
    // The panel names the call and its caller, and needs the height.
    RoundPhase.estimating when table.view.myTurn => const SizedBox.shrink(),
    RoundPhase.dashCalling ||
    RoundPhase.calling ||
    RoundPhase.estimating ||
    RoundPhase.bidding => game.centre(context, table),
    RoundPhase.redeal => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 180),
      child: Semantics(
        liveRegion: true,
        child: Text(
          context.l10n.tableRedeal,
          key: const Key('table-redeal'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    _ => LiveTrick(
      table: table,
      motion: _motion,
      wide: wide,
      after:
          table.view.showsRoundScore
              ? _RoundOver(table: table, game: game, nextRound: widget.nextRound)
              : null,
    ),
  };
}

class _Bar extends StatelessWidget {
  const _Bar({required this.table, required this.onLeave, this.turn, this.header});

  final TableState table;
  final VoidCallback onLeave;

  /// Sideways: whose turn it is and the player's own score, before the chat.
  final Widget? turn;

  /// Sideways: the round, the trump and the rest of the header, after the way out.
  final Widget? header;

  /// Half the score tab that hangs over the middle of the bar, and a little room beside it.
  static const _halfTab = 68.0;

  @override
  Widget build(BuildContext context) {
    final buttons = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 0),
      child: Row(
        children: [
          IconButton(
            key: const Key('table-leave'),
            tooltip: context.l10n.tableLeave,
            onPressed: onLeave,
            color: Colors.white,
            icon: const BackButtonIcon(),
          ),
          const Spacer(),
          StickerButton(roomId: table.roomId),
          const SizedBox(width: 6),
          ChatButton(roomId: table.roomId, members: chatMembersOf(context.l10n, table)),
        ],
      ),
    );
    final turn = this.turn;
    final header = this.header;
    if (turn == null && header == null) {
      return SizedBox(height: ScoreFelt.barHeight, child: buttons);
    }
    // Each side of the tab, between it and the buttons.
    Widget fit(Widget child, AlignmentDirectional alignment) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(alignment: alignment, child: FittedBox(fit: BoxFit.scaleDown, child: child)),
    );
    return SizedBox(
      height: ScoreFelt.barHeight,
      child: LayoutBuilder(
        builder: (context, box) {
          final half = box.maxWidth / 2 - _halfTab;
          return Stack(
            children: [
              buttons,
              // The header takes the wider side, after the way out.
              if (header != null)
                PositionedDirectional(
                  start: 60,
                  end: box.maxWidth - half,
                  top: 0,
                  bottom: 0,
                  child: fit(header, AlignmentDirectional.centerStart),
                ),
              if (turn != null)
                PositionedDirectional(
                  start: box.maxWidth - half,
                  end: 116,
                  top: 0,
                  bottom: 0,
                  child: fit(turn, AlignmentDirectional.centerEnd),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The middle of the table between two rounds: how the bid went and when the next one starts.
class _RoundOver extends StatelessWidget {
  const _RoundOver({required this.table, required this.game, required this.nextRound});

  final TableState table;
  final TableGame game;
  final DateTime nextRound;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FeltBox(
      key: const Key('round-over'),
      label: l10n.roundOver(table.view.roundNumber),
      children: [
        Semantics(
          liveRegion: true,
          child: Text.rich(
            game.live.outcome(l10n, table),
            key: const Key('round-outcome'),
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
        const SizedBox(height: 6),
        Countdown(
          until: nextRound,
          builder:
              (context, left) => Text(
                l10n.tableNextRound((left.inMilliseconds / 1000).ceil()),
                key: const Key('round-over-next'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: TableLookScope.of(context).softText),
              ),
        ),
      ],
    );
  }
}

/// The player's own seat under their hand: their picture with its score, and what they said.
class _MyLine extends StatelessWidget {
  const _MyLine({required this.table, required this.game});

  final TableState table;
  final TableGame game;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final seat = table.view.seat;
    final status = game.myStatus(l10n, table);
    final made = table.view.showsRoundScore ? game.live.made(table, seat) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ScoredPicture(table: table, seat: seat, size: 40),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.tableYou),
                  if (status != null) ...[const TextSpan(text: ' · '), status],
                ],
              ),
              key: const Key('table-me'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (made != null) ...[
            const SizedBox(width: 4),
            MadeMark(made: made, color: Colors.white),
          ],
        ],
      ),
    );
  }
}
