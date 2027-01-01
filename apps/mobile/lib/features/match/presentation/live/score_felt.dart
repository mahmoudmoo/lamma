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

  /// A phone held sideways shows the popup the same, a size smaller (Jan 1, LAM-93).
  static const sidewaysPopupScale = 0.76;

  /// A phone held sideways draws the cards played to the table up to this much bigger, where the
  /// felt has the height (LAM-93).
  static const sidewaysTrickScale = 1.35;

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
    final sideways = ScoreFelt.sideways(MediaQuery.sizeOf(context));
    final felt = Expanded(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ScoreFelt.maxWidth),
          child: LayoutBuilder(
            builder: (context, box) => _seats(context, game, box.biggest, sideways: sideways),
          ),
        ),
      ),
    );
    final hand = FanHand(
      motion: _motion,
      low: sideways,
      hand: round.hand,
      playable:
          myTurn && (round.phase == RoundPhase.playing || round.phase == RoundPhase.layout)
              ? {for (final action in view.legal.whereType<PlayCardAction>()) action.card}
              : null,
      pending: pending is PlayCardAction ? pending.card : null,
      onPlay: (card) => widget.onAct(PlayCardAction(card)),
    );
    // Sideways there is no room for the player's own line under the hand: the header goes up in
    // the bar (Dec 30), and the player's own picture, score, turn and count sit in a panel beside
    // the hand, on the felt (Jan 1, LAM-93).
    final turn = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [Flexible(child: TurnLine(table: table))],
    );
    return Stack(
      children: [
        Column(
          children: [
            _Bar(
              table: table,
              onLeave: widget.onLeave,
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
            // Sideways the smaller popup stays clear of the score tab over the bar.
            top: sideways ? 26 : 0,
            bottom: FanHand.heightOf(low: sideways),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: ScoreFelt.popupWidth * (sideways ? ScoreFelt.sidewaysPopupScale : 1),
                  ),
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
                      child: SingleChildScrollView(
                        child:
                            sideways
                                // Drawn at its usual width, then shrunk whole: the same look.
                                ? FittedBox(
                                  fit: BoxFit.fitWidth,
                                  alignment: Alignment.topCenter,
                                  child: SizedBox(width: ScoreFelt.popupWidth, child: panel),
                                )
                                : panel,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _seats(BuildContext context, TableGame game, Size size, {required bool sideways}) {
    final me = table.view.seat;
    // Little height, as on a phone held sideways: the top seat lies lower and the cards played to
    // the table lie wide between the side seats, which have the width for bigger pictures.
    final short = size.height < 360;
    // The cards and their tilt take 196 px in the middle.
    final side = math.min(short ? 150 : 120, math.max((size.width - 196) / 2, 56)).toDouble();
    final topWidth = math.min(size.width - 2 * side - 46, 260).toDouble();
    // Sideways the top seat's count needs a little more height (LAM-93).
    final topHeight = short ? (sideways ? 66.0 : 58.0) : 74.0;
    // One row of round buttons, or two while in a call; sideways, the player's own panel.
    final corner = sideways ? 68.0 : (short ? 58.0 : 120.0);
    int seatAt(TableSide side) => seatAtSide(side, me);
    ScoreSeat seat(TableSide side) => ScoreSeat(
      table: table,
      seat: seatAt(side),
      flat: side == TableSide.top,
      counted: sideways,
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
        if (sideways) ...[
          // The player's own panel beside the start of the hand; the round buttons together at the
          // other end.
          PositionedDirectional(
            start: 8,
            bottom: 6,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(size.width / 2 - 104, side),
                maxHeight: corner - 4,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.bottomStart,
                child: MyPanel(table: table),
              ),
            ),
          ),
          PositionedDirectional(
            end: 8,
            bottom: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                VoiceButtons(roomId: table.roomId, myId: widget.myId, direction: Axis.horizontal),
                const TableLookButton(),
              ],
            ),
          ),
        ] else ...[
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
        ],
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
    RoundPhase.bidding ||
    RoundPhase.choosing ||
    RoundPhase.doubling ||
    RoundPhase.layout => game.centre(context, table),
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
    _ => _bigger(
      wide,
      LiveTrick(
        table: table,
        motion: _motion,
        wide: wide,
        after:
            table.view.showsRoundScore
                ? _RoundOver(table: table, game: game, nextRound: widget.nextRound)
                : null,
      ),
    ),
  };

  /// Wide (sideways), the cards played to the table are drawn bigger, up to
  /// [ScoreFelt.sidewaysTrickScale]; the felt's box shrinks them again where it is short.
  static Widget _bigger(bool wide, Widget trick) =>
      wide
          ? SizedBox(
            width: LiveTrick.wideSize.width * ScoreFelt.sidewaysTrickScale,
            height: LiveTrick.wideSize.height * ScoreFelt.sidewaysTrickScale,
            child: FittedBox(child: trick),
          )
          : trick;
}

class _Bar extends StatelessWidget {
  const _Bar({required this.table, required this.onLeave, this.header});

  final TableState table;
  final VoidCallback onLeave;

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
    final header = this.header;
    if (header == null) {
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
              // The header takes the side after the way out, up to the tab.
              PositionedDirectional(
                start: 60,
                end: box.maxWidth - half,
                top: 0,
                bottom: 0,
                child: fit(header, AlignmentDirectional.centerStart),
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

/// The player's own seat beside the hand of a phone held sideways (Jan 1, LAM-93): their picture
/// with its score, whose turn it is with the time left, and what they bid and won.
class MyPanel extends StatelessWidget {
  const MyPanel({required this.table, super.key});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final view = table.view;
    final seat = view.seat;
    final game = tableGameOf(view.gameType);
    final count = game.live.count(l10n, table, seat);
    final status = count == null ? game.myStatus(l10n, table) : null;
    final mine = view.status == MatchStatus.inRound && view.round.turn == seat;
    return Container(
      key: const Key('table-my-panel'),
      padding: const EdgeInsetsDirectional.fromSTEB(2, 0, 10, 4),
      decoration: BoxDecoration(
        color: look.box,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mine ? look.accent : Colors.transparent, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScoredPicture(table: table, seat: seat, size: 36),
          const SizedBox(width: 4),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tableYou,
                key: const Key('table-me'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, height: 1.2),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(fontSize: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: TurnLine(table: table),
                  ),
                ),
              ),
              if (status != null)
                Text.rich(
                  status,
                  key: const Key('table-my-status'),
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: look.softText),
                ),
            ],
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            SeatCountPill(
              key: ValueKey('seat-count-$seat'),
              count: count,
              name: l10n.tableYou,
              made: view.showsRoundScore ? game.live.made(table, seat) : null,
            ),
          ],
        ],
      ),
    );
  }
}
