import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/chat/application/chat_controller.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/score_felt.dart';
import 'package:lamma/features/match/presentation/live/score_strip.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_games.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/lobby_controller.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/voice/application/voice_controller.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

/// The card table (`m-table-call`, `m-table-play`): the player at the bottom with their hand, the
/// other three seats around the felt with their scores, the move panels and the strip of earlier
/// rounds. Seats sit where they do at a real table, in both languages.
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
  /// The strip of earlier rounds, which Back closes before it leaves the table.
  final _strip = GlobalKey<ScoreStripState>();

  /// When the round's result appeared, for the next-round countdown.
  DateTime? _scoredAt;

  /// A short message over the felt (a refused move). Not a snack bar: that would cover the
  /// move panel's buttons while the player tries again.
  String? _notice;
  Timer? _noticeTimer;

  /// The match whose table already joined the call by itself (the player agreed at an earlier
  /// table). Once per match, so "Not now" and a failed call stay as they are.
  String? _voiceAutoJoinedFor;

  /// The match this screen saw end, live: only that end is played.
  String? _sawEndOf;

  /// The match whose last trick is still shown on the table, before its results open (LAM-85). Only
  /// the app waits: the server has ended the match already.
  String? _lastTrickOf;
  Timer? _lastTrickTimer;

  /// A hidden app draws nothing: back in it, the results are there, and at rest.
  late final AppLifecycleListener _lifecycle;

  /// The last chat message (or sticker) of each seat, shown over it for [TableScreenBubbles.time].
  final _bubbles = <int, ChatMessage>{};
  final _bubbleTimers = <int, Timer>{};

  /// The table plays sideways and full screen on a phone (Dec 30, Jan 1): every other screen turns
  /// with the phone again and shows the status and navigation bars.
  static bool get _turnsSideways =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_turnsSideways) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
      // LAM-94: full screen, with no status or navigation bar; a swipe from the edge shows them for
      // a moment.
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    }
    _lifecycle = AppLifecycleListener(
      onHide: () {
        if (_lastTrickOf == null) return;
        _sawEndOf = null;
        _openResults();
      },
    );
  }

  void _showLastTrick() {
    _lastTrickOf = widget.matchId;
    _lastTrickTimer?.cancel();
    _lastTrickTimer = Timer(LiveTrick.last, _openResults);
  }

  void _openResults() {
    _lastTrickTimer?.cancel();
    setState(() => _lastTrickOf = null);
  }

  @override
  void dispose() {
    if (_turnsSideways) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
      // Back to the bars every other screen shows.
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values),
      );
    }
    _lifecycle.dispose();
    _lastTrickTimer?.cancel();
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

  /// The way out of the table. A match that is over has no seat to give up, so nothing is asked.
  void _leave(TableState? table) {
    if (table == null || table.view.status == MatchStatus.ended) {
      context.go(AppRoutes.home);
    } else {
      unawaited(_confirmLeave());
    }
  }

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
      if (next.error is MatchIsOver) return context.go(AppRoutes.historyMatch(widget.matchId));
      final before = previous?.valueOrNull;
      final now = next.valueOrNull;
      if (now == null) return;
      if (before != null && now.refusals > before.refusals) _showNotice(l10n.tableMoveRefused);
      final scored = now.view.status == MatchStatus.betweenRounds;
      final wasScored = before?.view.status == MatchStatus.betweenRounds;
      if (scored && !wasScored) _scoredAt = clock.now();
      if (before != null &&
          before.view.status != MatchStatus.ended &&
          now.view.status == MatchStatus.ended &&
          followsOn(before, now)) {
        _sawEndOf = widget.matchId;
        if (finishesTrick(before, now)) _showLastTrick();
      } else if (_lastTrickOf != null && !now.live) {
        // Only caught up with: what it shows is not played.
        _openResults();
      }
    });
    final async = ref.watch(provider);
    final table = async.valueOrNull;
    if (table != null && table.view.status == MatchStatus.ended) {
      // From the end of the match on, not from when its results open: the room's next match may
      // start while the last trick is still shown.
      ref.listen(lobbyControllerProvider(table.roomId), (previous, next) {
        final matchId = next.valueOrNull?.matchId;
        if (matchId != null && matchId != widget.matchId) context.go(AppRoutes.match(matchId));
      });
    }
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
    final look = ref.watch(tableLookProvider);
    return TableLookScope(look: look, child: _page(async, look));
  }

  Widget _page(AsyncValue<TableState> async, TableLook look) {
    final l10n = context.l10n;
    final table = async.valueOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || (_strip.currentState?.close() ?? false)) return;
        _leave(table);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Behind the scaffold, which gets shorter while the chat's keyboard slides in: the table
          // would be painted again for every step of it.
          LookBackground(safe: MediaQuery.viewPaddingOf(context)),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child:
                  table == null
                      ? async.hasError && async.error is! MatchIsOver
                          ? _LoadFailed(
                            message: matchLoadFailureText(l10n, async.error),
                            onRetry: () => ref.invalidate(_provider(widget.matchId)),
                          )
                          : const Center(child: CircularProgressIndicator(color: Colors.white))
                      : _table(table),
            ),
          ),
        ],
      ),
    );
  }

  Widget _table(TableState table) {
    final view = table.view;
    if (view.status == MatchStatus.ended && _lastTrickOf != widget.matchId) {
      return ResultsView(table: table, sawEnd: _sawEndOf == widget.matchId);
    }
    final connection = ref.watch(matchConnectionProvider).valueOrNull;
    final reconnecting = connection != null && connection != RealtimeStatus.connected;
    final game = tableGameOf(view.gameType);
    final nextRound = (_scoredAt ?? clock.now()).add(betweenRounds);
    final overlayTop = game.live.overlayTop(context);
    final mutes = ref.watch(chatMutesProvider);
    final muted = {
      for (final player in table.players)
        if (player.userId != null && mutes.contains(player.userId)) player.seat,
    };
    final voice = ref.watch(voiceControllerProvider(table.roomId));
    final voices = {
      for (final player in table.players)
        if (!player.isBot) player.seat: seatVoiceOf(voice, player.userId),
    };
    final myId = ref.watch(sessionControllerProvider).user?.id;
    return Stack(
      children: [
        SafeArea(
          // Full screen on a phone (LAM-94): the table runs to the edges, over where the status bar
          // and the camera cutout were, and keeps clear only of the bottom.
          left: !_turnsSideways,
          top: !_turnsSideways,
          right: !_turnsSideways,
          child: ScoreFelt(
            table: table,
            onLeave: () => _leave(table),
            onAct: _act,
            bubbles: _bubbles,
            muted: muted,
            onSeatLongPress: (seat) => _toggleMute(table, seat),
            voices: voices,
            myId: myId,
            nextRound: nextRound,
          ),
        ),
        Positioned(
          top: overlayTop,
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
        if (_notice != null)
          Positioned(
            top: overlayTop,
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
            // Under the strip's tab, which stays in reach.
            top: ScoreFelt.barHeight,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Container(
                key: const Key('table-reconnecting'),
                color: ref.watch(tableLookProvider).accent,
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
        Positioned.fill(child: ScoreStrip(key: _strip, table: table)),
      ],
    );
  }

  void _act(MatchAction action) => ref.read(_provider(widget.matchId).notifier).act(action);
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
