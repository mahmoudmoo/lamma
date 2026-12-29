import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/chat/application/chat_controller.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/chat/presentation/chat_sheet.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/action_panels.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/score_views.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/stickers/presentation/sticker_sheet.dart';
import 'package:lamma/features/voice/application/voice_controller.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// The card table (`m-table-call`, `m-table-play`, `m-round-score`): the player at the bottom with
/// their hand, the other three seats around the felt, the move panels, the round's result and the
/// score sheet. Seats sit where they do at a real table, in both languages.
class TableScreen extends ConsumerStatefulWidget {
  const TableScreen({required this.matchId, super.key});

  final String matchId;

  @override
  ConsumerState<TableScreen> createState() => _TableScreenState();
}

/// Chat bubbles over the seats.
abstract final class TableScreenBubbles {
  /// How long a chat message or a sticker shows over its sender's seat.
  static const time = Duration(seconds: 3);
}

class _TableScreenState extends ConsumerState<TableScreen> {
  /// When the round's result appeared, for the next-round countdown.
  DateTime? _scoredAt;

  /// A short message over the felt (a refused move). Not a snack bar: that would cover the
  /// move panel's buttons while the player tries again.
  String? _notice;
  Timer? _noticeTimer;

  /// The match whose table already joined the call by itself (the player agreed at an earlier
  /// table). Once per match, so "Not now" and a failed call stay as they are.
  String? _voiceAutoJoinedFor;

  /// The last chat message (or sticker) of each seat, shown over it for [TableScreenBubbles.time].
  final _bubbles = <int, ChatMessage>{};
  final _bubbleTimers = <int, Timer>{};

  @override
  void dispose() {
    _noticeTimer?.cancel();
    for (final timer in _bubbleTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }

  void _flash(int seat, ChatMessage message) {
    _bubbleTimers[seat]?.cancel();
    setState(() => _bubbles[seat] = message);
    _bubbleTimers[seat] = Timer(TableScreenBubbles.time, () {
      if (mounted) setState(() => _bubbles.remove(seat));
    });
  }

  /// Hides a player's chat, or shows it again (long press on their seat).
  void _toggleMute(TableState table, int seat) {
    final userId = table.playerAt(seat).userId;
    if (userId == null || table.playerAt(seat).isBot) return;
    final l10n = context.l10n;
    final muted = ref.read(chatMutesProvider.notifier).toggle(userId);
    if (muted) setState(() => _bubbles.remove(seat));
    final name = seatName(l10n, table, seat);
    _showNotice(muted ? l10n.chatMuted(name) : l10n.chatUnmuted(name));
  }

  void _showNotice(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  /// How long the server shows a round's result (`BETWEEN_ROUNDS_MS`).
  static const betweenRounds = Duration(seconds: 4);

  AutoDisposeAsyncNotifierProviderFamily<TableController, TableState, String> get _provider =>
      tableControllerProvider;

  Future<void> _confirmLeave() async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.tableLeaveTitle),
            content: Text(l10n.tableLeaveBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              FilledButton(
                key: const Key('table-leave-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.tableLeaveConfirm),
              ),
            ],
          ),
    );
    if (!(leave ?? false) || !mounted) return;
    try {
      await ref.read(roomsSocketProvider).send(RoomsEvents.leave, null);
    } on Object {
      if (mounted) showSnack(context, l10n.errorGeneric);
      return;
    }
    if (mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = _provider(widget.matchId);
    ref.listen(provider, (previous, next) {
      final before = previous?.valueOrNull;
      final now = next.valueOrNull;
      if (now == null) return;
      if (before != null && now.refusals > before.refusals) _showNotice(l10n.tableMoveRefused);
      final scored = now.view.status == MatchStatus.betweenRounds;
      final wasScored = before?.view.status == MatchStatus.betweenRounds;
      if (scored && !wasScored) _scoredAt = clock.now();
    });
    final async = ref.watch(provider);
    final table = async.valueOrNull;
    if (table != null) {
      final consent = ref.watch(voicePrefsProvider.select((p) => p.consent));
      final phase = ref.watch(voiceControllerProvider(table.roomId).select((v) => v.phase));
      if ((consent ?? false) && phase == VoicePhase.off && _voiceAutoJoinedFor != widget.matchId) {
        _voiceAutoJoinedFor = widget.matchId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(joinVoice(context, ref, table.roomId));
        });
      }
      ref.listen(chatControllerProvider(table.roomId), (previous, next) {
        final before = previous?.valueOrNull?.messages;
        final message = next.valueOrNull?.messages.lastOrNull;
        if (before == null || message == null || before.lastOrNull?.id == message.id) return;
        if (ref.read(chatMutesProvider).contains(message.userId)) return;
        final now = ref.read(provider).valueOrNull ?? table;
        final seat = now.players.where((p) => p.userId == message.userId).firstOrNull?.seat;
        if (seat != null) _flash(seat, message);
      });
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (table == null || table.view.status == MatchStatus.ended) {
          context.go(AppRoutes.home);
        } else {
          unawaited(_confirmLeave());
        }
      },
      child: Scaffold(
        backgroundColor: LammaColors.felt,
        body: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child:
              table == null
                  ? async.error is TableNotReady
                      ? _NoTableYet(onLeave: _confirmLeave)
                      : async.hasError
                      ? _LoadFailed(
                        message: matchLoadFailureText(l10n, async.error),
                        onRetry: () => ref.invalidate(provider),
                      )
                      : const Center(child: CircularProgressIndicator(color: Colors.white))
                  : _table(table),
        ),
      ),
    );
  }

  Widget _table(TableState table) {
    final view = table.view;
    if (view.status == MatchStatus.ended) {
      return ResultsView(table: table);
    }
    final connection = ref.watch(matchConnectionProvider).valueOrNull;
    final reconnecting = connection != null && connection != RealtimeStatus.connected;
    final record = view.history.isEmpty ? null : view.history.last;
    final showScore =
        view.status == MatchStatus.betweenRounds &&
        view.round.phase == RoundPhase.ended &&
        record != null;
    final scoredAt = _scoredAt ?? clock.now();
    return Stack(
      children: [
        SafeArea(
          child: _Felt(
            table: table,
            onLeave: _confirmLeave,
            onAct: _act,
            bubbles: _bubbles,
            muted: {
              for (final player in table.players)
                if (player.userId != null && ref.watch(chatMutesProvider).contains(player.userId))
                  player.seat,
            },
            onSeatLongPress: (seat) => _toggleMute(table, seat),
            voices: {
              for (final player in table.players)
                if (!player.isBot)
                  player.seat: seatVoiceOf(
                    ref.watch(voiceControllerProvider(table.roomId)),
                    player.userId,
                  ),
            },
            myId: ref.watch(sessionControllerProvider).user?.id,
          ),
        ),
        Positioned(
          top: 64,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child:
                ref.watch(voicePrefsProvider.select((p) => p.consent)) == null
                    ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: VoiceConsentCard(roomId: table.roomId),
                    )
                    : VoiceBanner(roomId: table.roomId),
          ),
        ),
        if (showScore)
          Positioned.fill(
            child: Countdown(
              until: scoredAt.add(betweenRounds),
              builder:
                  (context, left) => RoundScoreView(
                    table: table,
                    record: record,
                    secondsLeft: (left.inMilliseconds / 1000).ceil(),
                  ),
            ),
          ),
        if (_notice != null)
          Positioned(
            top: 64,
            left: 24,
            right: 24,
            child: SafeArea(
              bottom: false,
              child: IgnorePointer(
                child: Container(
                  key: const Key('table-notice'),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  decoration: BoxDecoration(
                    color: LammaColors.ink.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(LammaRadii.control),
                  ),
                  child: Text(
                    _notice!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        if (reconnecting)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Container(
                key: const Key('table-reconnecting'),
                color: LammaColors.gold,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                child: Text(
                  context.l10n.lobbyReconnecting,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: LammaColors.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _act(MatchAction action) => ref.read(_provider(widget.matchId).notifier).act(action);
}

class _Felt extends StatelessWidget {
  const _Felt({
    required this.table,
    required this.onLeave,
    required this.onAct,
    required this.bubbles,
    required this.muted,
    required this.onSeatLongPress,
    required this.voices,
    required this.myId,
  });

  /// How each human seat shows in the voice call.
  final Map<int, SeatVoice> voices;
  final String? myId;

  final TableState table;
  final VoidCallback onLeave;
  final ValueChanged<MatchAction> onAct;

  /// Chat messages and stickers showing over their seats.
  final Map<int, ChatMessage> bubbles;

  /// Seats whose chat the player hid.
  final Set<int> muted;
  final ValueChanged<int> onSeatLongPress;

  @override
  Widget build(BuildContext context) {
    final view = table.view;
    final round = view.round;
    final me = view.seat;
    final myTurn = view.status == MatchStatus.inRound && view.myTurn;
    final calling = round.phase == RoundPhase.calling;
    final estimating = round.phase == RoundPhase.estimating;
    final playing = round.phase == RoundPhase.playing;
    Widget? panel;
    if (myTurn && calling) {
      panel = CallPanel(
        legal: view.legal,
        highestCall: round.highestCall,
        minCall: _minCall(view),
        pending: table.pending,
        onAction: onAct,
      );
    } else if (myTurn && estimating && round.contract != null && round.caller != null) {
      panel = EstimatePanel(
        legal: view.legal,
        callerName: seatName(context.l10n, table, round.caller!),
        contract: round.contract!,
        pending: table.pending,
        onAction: onAct,
      );
    }
    final playable =
        myTurn && playing
            ? {for (final action in view.legal.whereType<PlayCardAction>()) action.card}
            : null;
    final pending = table.pending;
    return Column(
      children: [
        _Header(table: table, onLeave: onLeave),
        Expanded(
          child: Stack(
            children: [
              for (final seat in [
                for (var s = 0; s < 4; s++)
                  if (s != me) s,
              ])
                _place(
                  sideOf(seat, me),
                  SeatPanel(
                    table: table,
                    seat: seat,
                    bubble: bubbles[seat],
                    bubbleBelow: sideOf(seat, me) == TableSide.top,
                    muted: muted.contains(seat),
                    onLongPress: () => onSeatLongPress(seat),
                    voice: voices[seat] ?? SeatVoice.none,
                  ),
                ),
              PositionedDirectional(
                start: 8,
                bottom: 8,
                child: VoiceButtons(roomId: table.roomId, myId: myId),
              ),
              if (bubbles[me] != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: SeatBubble(seat: me, message: bubbles[me]!),
                  ),
                ),
              Align(
                alignment: const Alignment(0, 0.1),
                child: switch (round.phase) {
                  RoundPhase.calling || RoundPhase.estimating => CallBox(table: table),
                  RoundPhase.redeal => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 90),
                    child: Text(
                      context.l10n.tableRedeal,
                      key: const Key('table-redeal'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  _ => TrickArea(round: round, mySeat: me),
                },
              ),
            ],
          ),
        ),
        _TurnLine(table: table),
        const SizedBox(height: 6),
        HandView(
          hand: round.hand,
          playable: playable,
          pending: pending is PlayCardAction ? pending.card : null,
          onPlay: (card) => onAct(PlayCardAction(card)),
        ),
        if (panel != null) panel else _MyLine(table: table),
      ],
    );
  }

  static int _minCall(MatchView view) {
    final calls = view.legal.whereType<CallAction>().map((c) => c.tricks);
    return calls.isEmpty ? 4 : calls.reduce((a, b) => a < b ? a : b);
  }

  /// Puts a seat where it sits at a real table (not mirrored in Arabic: Standards §11).
  static Widget _place(TableSide side, Widget seat) => switch (side) {
    TableSide.top => Align(
      alignment: Alignment.topCenter,
      child: Padding(padding: const EdgeInsets.only(top: 8), child: seat),
    ),
    TableSide.left => Align(
      alignment: const Alignment(-1, -0.15),
      child: Padding(padding: const EdgeInsets.only(left: 6), child: seat),
    ),
    TableSide.right => Align(
      alignment: const Alignment(1, -0.15),
      child: Padding(padding: const EdgeInsets.only(right: 6), child: seat),
    ),
    TableSide.bottom => const SizedBox.shrink(),
  };
}

class _Header extends StatelessWidget {
  const _Header({required this.table, required this.onLeave});

  final TableState table;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = table.view;
    final round = view.round;
    final contract = round.contract;
    final calling = round.phase == RoundPhase.calling || round.phase == RoundPhase.redeal;
    final balance = balanceText(l10n, round);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('table-leave'),
            tooltip: l10n.tableLeave,
            onPressed: onLeave,
            color: Colors.white,
            icon: const BackButtonIcon(),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Chip(
                  key: const Key('table-round'),
                  text: TextSpan(
                    text:
                        calling
                            ? l10n.tableRound(view.roundNumber, view.rules.rounds)
                            : l10n.tableRoundShort(view.roundNumber, view.rules.rounds),
                  ),
                ),
                if (calling)
                  _Chip(
                    text: TextSpan(text: l10n.tableCalling),
                    foreground: const Color(0xFFCFE3DA),
                  )
                else if (contract != null)
                  _Chip(
                    key: const Key('table-trump'),
                    text: sentenceWith(
                      l10n.tableTrump,
                      trumpSpan(l10n, contract.trump, iconSize: 16),
                    ),
                    background: LammaColors.ground,
                    foreground: LammaColors.ink,
                  ),
                if (!calling && balance != null)
                  _Chip(
                    key: const Key('table-balance'),
                    text: TextSpan(text: balance),
                    background: LammaColors.gold,
                    foreground: LammaColors.ink,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          StickerButton(roomId: table.roomId),
          const SizedBox(width: 6),
          ChatButton(roomId: table.roomId, members: chatMembersOf(l10n, table)),
          const SizedBox(width: 6),
          IconButton(
            key: const Key('table-scores'),
            tooltip: l10n.tableScores,
            onPressed: () => showScoreboard(context, table),
            style: IconButton.styleFrom(
              backgroundColor: LammaColors.feltDark,
              fixedSize: const Size(44, 44),
            ),
            color: Colors.white,
            icon: const Icon(Icons.bar_chart_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.text,
    this.background = LammaColors.feltDark,
    this.foreground = Colors.white,
    super.key,
  });

  final InlineSpan text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 32),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(16)),
    child: Text.rich(
      text,
      maxLines: 1,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: foreground),
    ),
  );
}

/// Whose move it is and how long they have: "Your turn · 0:21 left".
class _TurnLine extends StatelessWidget {
  const _TurnLine({required this.table});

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
      builder: (context, left) => _line(context, deadline == null ? view.rules.turnTimeout : left),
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
        color: turn == view.seat ? Colors.white : const Color(0xFFCFE3DA),
      ),
    );
  }
}

/// The player's own line under their hand: "You · Call 5 ♠ · took 2".
class _MyLine extends StatelessWidget {
  const _MyLine({required this.table});

  final TableState table;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final seat = table.view.seat;
    final badge = seatBadge(l10n, table.view.round, seat);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SeatAvatar(table: table, seat: seat, size: 36),
          const SizedBox(width: 10),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.tableYou),
                  if (badge != null) ...[const TextSpan(text: ' · '), badge],
                ],
              ),
              key: const Key('table-me'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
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

/// A live match of a game without a table yet: say so and offer the way out.
class _NoTableYet extends StatelessWidget {
  const _NoTableYet({required this.onLeave});

  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.tableNotReady,
              key: const Key('table-not-ready'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('table-not-ready-leave'),
              onPressed: onLeave,
              style: FilledButton.styleFrom(
                backgroundColor: LammaColors.ground,
                foregroundColor: LammaColors.ink,
              ),
              child: Text(l10n.tableLeaveConfirm),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('table-back-home'),
              onPressed: () => context.go(AppRoutes.home),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: Text(l10n.lobbyBackHome),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              key: const Key('table-load-failed'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('table-retry'),
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: LammaColors.ground,
                foregroundColor: LammaColors.ink,
              ),
              child: Text(l10n.actionRetry),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('table-back-home'),
              onPressed: () => context.go(AppRoutes.home),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: Text(l10n.lobbyBackHome),
            ),
          ],
        ),
      ),
    );
  }
}

/// The match's players the chat can name.
Map<String, ChatMember> chatMembersOf(AppLocalizations l10n, TableState table) => {
  for (final player in table.players)
    if (player.userId != null && !player.isBot)
      player.userId!: ChatMember(
        userId: player.userId!,
        name: seatName(l10n, table, player.seat),
        avatarUrl: player.avatarUrl,
      ),
};
