import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/match/application/match_start.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// What the lobby screen shows: the room, and whether the player has to go elsewhere.
@immutable
class LobbyView {
  const LobbyView(this.lobby, {this.exit, this.matchId});

  final LobbyState lobby;

  /// Set once the player is out of the room; the screen goes back home.
  final RoomExit? exit;

  /// Set by `match:starting`; the screen opens the match.
  final String? matchId;

  LobbyView copyWith({LobbyState? lobby, RoomExit? exit, String? matchId}) =>
      LobbyView(lobby ?? this.lobby, exit: exit ?? this.exit, matchId: matchId ?? this.matchId);
}

/// One room's lobby, live: joins the room's channel (`room:join`), applies every `room:state`,
/// and joins again after a reconnect so changes made while offline show up.
///
/// Actions throw `AppFailure` with the server's code for the screen to show. They apply the lobby
/// from the ack at once; the `room:state` broadcast that follows carries the same lobby.
class LobbyController extends AutoDisposeFamilyAsyncNotifier<LobbyView, String> {
  late String _roomId;

  @override
  Future<LobbyView> build(String roomId) async {
    _roomId = roomId;
    final realtime = ref.watch(roomsRealtimeClientProvider);
    var wasConnected = realtime.status == RealtimeStatus.connected;
    final subscriptions = <StreamSubscription<Object?>>[
      realtime.on(RoomsEvents.state).listen((lobby) {
        if (lobby.id == roomId) _apply(lobby);
      }, onError: _ignore),
      _exitOn(realtime, RoomsEvents.kicked, RoomExit.kicked),
      _exitOn(realtime, RoomsEvents.closed, RoomExit.closed),
      _exitOn(realtime, RoomsEvents.replaced, RoomExit.replaced),
      realtime.on(RoomsEvents.matchStarting).listen((event) {
        final view = state.valueOrNull;
        if (event.roomId == roomId && view != null) {
          ref.read(matchStartProvider).starting = event.matchId;
          state = AsyncData(view.copyWith(matchId: event.matchId));
        }
      }, onError: _ignore),
      realtime.statusChanges.listen((status) {
        final connected = status == RealtimeStatus.connected;
        if (connected && !wasConnected && state.hasValue) unawaited(_rejoin());
        wasConnected = connected;
      }),
    ];
    ref.onDispose(() {
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });
    final lobby = await ref.read(roomsSocketProvider).send(RoomsEvents.join, roomId);
    return LobbyView(lobby!);
  }

  /// Takes the empty [seat] (or moves there).
  Future<void> sit(int seat) => _act(RoomsEvents.sit, seat);

  /// Host: seats a bot in the empty [seat].
  Future<void> addBot(int seat, {BotLevel level = BotLevel.normal}) =>
      _act(RoomsEvents.addBot, (seat: seat, level: level));

  /// Host: takes the bot out of [seat].
  Future<void> removeBot(int seat) => _act(RoomsEvents.removeBot, seat);

  /// Host: removes the player [userId] from the room.
  Future<void> kick(String userId) => _act(RoomsEvents.kick, userId);

  Future<void> setReady({required bool ready}) => _act(RoomsEvents.ready, ready);

  /// Host: starts the match; `match:starting` then opens it for everyone.
  Future<void> start() => _act(RoomsEvents.start, null);

  /// Host, after a finished match: the same table plays again (LAM-62). The others get a short
  /// time to press Ready; the match starts once they all have, or with bots in their seats.
  Future<void> rematch() => _act(RoomsEvents.rematch, null);

  /// Host, in the lobby: the house rules for the next match. Everyone's Ready is cleared.
  Future<void> setRules(GameRules rules) => _act(RoomsEvents.setRules, rules);

  /// Invites friends ([userIds], at most [maxInvitesPerEvent]) to this room.
  Future<void> invite(List<String> userIds) => _act(RoomsEvents.invite, userIds);

  /// Leaves the room. The host's role passes to another player; the last one out closes it.
  Future<void> leave() async {
    await ref.read(roomsSocketProvider).send(RoomsEvents.leave, null);
    final view = state.valueOrNull;
    if (view != null) state = AsyncData(view.copyWith(exit: RoomExit.left));
  }

  Future<void> _act<T>(RealtimeEvent<T> event, T payload) async {
    final lobby = await ref.read(roomsSocketProvider).send(event, payload);
    if (lobby != null) _apply(lobby);
  }

  Future<void> _rejoin() async {
    try {
      final lobby = await ref.read(roomsSocketProvider).send(RoomsEvents.join, _roomId);
      if (lobby != null) _apply(lobby);
    } on Object {
      // No longer a member (removed or closed while offline): the room is gone for this player.
      final view = state.valueOrNull;
      if (view != null && view.exit == null) {
        state = AsyncData(view.copyWith(exit: RoomExit.closed));
      }
    }
  }

  void _apply(LobbyState lobby) {
    final view = state.valueOrNull;
    state = AsyncData(view == null ? LobbyView(lobby) : view.copyWith(lobby: lobby));
  }

  StreamSubscription<String> _exitOn(
    RealtimeClient realtime,
    RealtimeEvent<String> event,
    RoomExit exit,
  ) => realtime.on(event).listen((roomId) {
    final view = state.valueOrNull;
    if (roomId == _roomId && view != null && view.exit == null) {
      state = AsyncData(view.copyWith(exit: exit));
    }
  }, onError: _ignore);

  static void _ignore(Object _) {}
}

final AutoDisposeAsyncNotifierProviderFamily<LobbyController, LobbyView, String>
lobbyControllerProvider = AsyncNotifierProvider.autoDispose
    .family<LobbyController, LobbyView, String>(LobbyController.new);

/// The `/rooms` connection's state, for the lobby's "reconnecting" banner.
final AutoDisposeStreamProvider<RealtimeStatus> roomsConnectionProvider =
    StreamProvider.autoDispose<RealtimeStatus>((ref) async* {
      final realtime = ref.watch(roomsRealtimeClientProvider);
      yield realtime.status;
      yield* realtime.statusChanges;
    });
