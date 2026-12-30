import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/history/data/history_api.dart';
import 'package:lamma/features/match/application/match_connection.dart';
import 'package:lamma/features/match/application/match_start.dart';
import 'package:lamma/features/match/data/match_events.dart';
import 'package:lamma/features/match/domain/match_models.dart';

/// What the table shows: the latest view, who sits where, and the move waiting for its answer.
@immutable
class TableState {
  const TableState({
    required this.view,
    required this.players,
    required this.roomId,
    this.pending,
    this.autoSeats = const {},
    this.refusals = 0,
    this.live = false,
  });

  final MatchView view;

  /// The four seats, in seat order.
  final List<MatchPlayer> players;

  /// The room the match is played in: its lobby is where a rematch starts.
  final String roomId;

  /// The move sent and not yet answered: the table shows it as chosen and takes no other.
  final MatchAction? pending;

  /// Seats whose bot plays for an away player (shown as "auto").
  final Set<int> autoSeats;

  /// How many of this player's moves were refused; the screen says so when it grows.
  final int refusals;

  /// The player was at the table when [view] happened, so what changed may be shown moving. False
  /// for what is only being caught up with: opening a running match, a reconnect, a hidden app.
  final bool live;

  MatchPlayer playerAt(int seat) =>
      players.firstWhere((player) => player.seat == seat, orElse: () => MatchPlayer(seat: seat));

  TableState copyWith({
    MatchView? view,
    MatchAction? pending,
    bool clearPending = false,
    Set<int>? autoSeats,
    int? refusals,
    bool? live,
  }) => TableState(
    view: view ?? this.view,
    players: players,
    roomId: roomId,
    pending: clearPending ? null : (pending ?? this.pending),
    autoSeats: autoSeats ?? this.autoSeats,
    refusals: refusals ?? this.refusals,
    live: live ?? this.live,
  );
}

/// The match was over before its table opened: there is no table to sit at, only its history.
class MatchIsOver implements Exception {
  const MatchIsOver();
}

/// One live match: joins it on the `/match` socket (`match:join`), shows every newer `match:view`,
/// sends moves (`match:action`) and joins again after a reconnect.
///
/// A move is optimistic: it shows as chosen at once and stays so until the next view, or until the
/// server refuses it (`match:error`), when [TableState.refusals] grows for the screen to say so.
class TableController extends AutoDisposeFamilyAsyncNotifier<TableState, String> {
  /// How long a move may wait for its answer before the table takes moves again.
  static const answerTimeout = Duration(seconds: 10);

  late String _matchId;
  int _seq = 0;
  int? _pendingSeq;
  Timer? _pendingTimer;
  final Set<int> _auto = {};

  /// The connection dropped, and the view that says what happened meanwhile is not here yet.
  bool _missedViews = false;
  ({int seat, bool away})? _autoNext;

  @override
  Future<TableState> build(String matchId) async {
    _matchId = matchId;
    final realtime = ref.watch(matchRealtimeClientProvider);
    final firstView = Completer<MatchView>();
    var wasConnected = realtime.status == RealtimeStatus.connected;
    final subscriptions = <StreamSubscription<Object?>>[
      realtime.on(MatchEvents.view).listen((view) {
        if (view.matchId != matchId) return;
        if (!firstView.isCompleted) {
          firstView.complete(view);
          return;
        }
        _applyView(view);
      }, onError: _ignore),
      realtime.on(MatchEvents.event).listen((event) {
        if (event.matchId == matchId) _applyEvent(event);
      }, onError: _ignore),
      realtime.on(MatchEvents.error).listen(_applyRefusal, onError: _ignore),
      realtime.statusChanges.listen((status) {
        final connected = status == RealtimeStatus.connected;
        if (!connected) _missedViews = true;
        if (connected && !wasConnected && state.hasValue) unawaited(_join().catchError(_ignore));
        wasConnected = connected;
      }),
    ];
    ref.onDispose(() {
      _pendingTimer?.cancel();
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });
    final match = await ref.read(historyApiProvider).match(matchId);
    if (match.endedAt != null) throw const MatchIsOver();
    await _join();
    final view = await firstView.future.timeout(answerTimeout);
    _missedViews = false;
    final justStarted = ref.read(matchStartProvider).take(matchId);
    return TableState(
      view: view,
      players: match.players,
      roomId: match.roomId,
      autoSeats: {..._auto},
      live: justStarted && _watching,
    );
  }

  /// Whether the app is on the screen; an app that lost the focus still is.
  static bool get _watching => switch (SchedulerBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => false,
  };

  /// Sends [action] if it is one of this seat's legal moves and no other move waits for an answer.
  void act(MatchAction action) {
    final current = state.valueOrNull;
    if (current == null || current.pending != null) return;
    if (!current.view.legal.contains(action)) return;
    final seq = ++_seq;
    _pendingSeq = seq;
    state = AsyncData(current.copyWith(pending: action));
    _pendingTimer?.cancel();
    _pendingTimer = Timer(answerTimeout, () => _refused(seq));
    try {
      ref.read(matchRealtimeClientProvider).emit(MatchEvents.action, (
        matchId: _matchId,
        action: action,
        clientSeq: seq,
      ));
    } on Object {
      _refused(seq);
    }
  }

  Future<void> _join() async {
    final realtime = ref.read(matchRealtimeClientProvider);
    await realtime.whenConnected();
    decodeMatchAck(await realtime.request(MatchEvents.join, _matchId));
  }

  void _applyView(MatchView view) {
    final current = state.valueOrNull;
    if (current == null || view.version < current.view.version) return;
    final answered = view.version > current.view.version;
    if (answered) {
      _pendingTimer?.cancel();
      _pendingSeq = null;
    }
    final live = !_missedViews && _watching;
    _missedViews = false;
    state = AsyncData(current.copyWith(view: view, clearPending: answered, live: live));
  }

  /// Keeps the "auto" badges: a seat is on auto from a move its bot made because the player was
  /// away (`AUTO_PLAYED` with reason `AWAY`) until it moves by itself again.
  void _applyEvent(MatchEvent event) {
    final seat = event.seat;
    if (seat == null) return;
    if (event.type == 'AUTO_PLAYED') {
      _autoNext = (seat: seat, away: event.data['reason'] == 'AWAY');
      return;
    }
    const moves = {
      'PASSED',
      'CALLED',
      'DASH_CALLED',
      'NO_DASH_CALL',
      'ESTIMATED',
      'BID_MADE',
      'CARD_PLAYED',
    };
    if (!moves.contains(event.type)) return;
    final auto = _autoNext;
    _autoNext = null;
    if (auto != null && auto.seat == seat) {
      if (auto.away) {
        _auto.add(seat);
      } else {
        _auto.remove(seat);
      }
    } else {
      _auto.remove(seat);
    }
    final current = state.valueOrNull;
    if (current != null) state = AsyncData(current.copyWith(autoSeats: {..._auto}));
  }

  void _applyRefusal(MatchRefusal refusal) {
    final seq = _pendingSeq;
    if (seq != null && refusal.clientSeq == seq) _refused(seq);
  }

  void _refused(int seq) {
    if (_pendingSeq != seq) return;
    _pendingTimer?.cancel();
    _pendingSeq = null;
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(current.copyWith(clearPending: true, refusals: current.refusals + 1));
  }

  static void _ignore(Object _) {}
}

final AutoDisposeAsyncNotifierProviderFamily<TableController, TableState, String>
tableControllerProvider = AsyncNotifierProvider.autoDispose
    .family<TableController, TableState, String>(TableController.new);

/// The `/match` connection's state, for the table's "reconnecting" banner.
final AutoDisposeStreamProvider<RealtimeStatus> matchConnectionProvider =
    StreamProvider.autoDispose<RealtimeStatus>((ref) async* {
      final realtime = ref.watch(matchRealtimeClientProvider);
      yield realtime.status;
      yield* realtime.statusChanges;
    });
