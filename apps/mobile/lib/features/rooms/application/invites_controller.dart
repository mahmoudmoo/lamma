import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// Invitations the signed-in player has not answered, newest first, kept live by
/// `invite:received`. Loaded again after every reconnect, since the server drops invitations to
/// rooms that started or filled up meanwhile.
class InvitesController extends AsyncNotifier<List<RoomInvite>> {
  @override
  Future<List<RoomInvite>> build() async {
    final session = ref.watch(sessionControllerProvider);
    if (!session.isSignedIn || session.needsOnboarding) return const [];

    final realtime = ref.watch(roomsRealtimeClientProvider);
    var wasConnected = realtime.status == RealtimeStatus.connected;
    var connectedBefore = wasConnected;
    final subscriptions = <StreamSubscription<Object?>>[
      realtime.on(RoomsEvents.inviteReceived).listen(_onInvite, onError: (Object _) {}),
      realtime.statusChanges.listen((status) {
        final connected = status == RealtimeStatus.connected;
        // A reconnect (not the first connection: build's own load covers that one).
        if (connected && !wasConnected && connectedBefore && state.hasValue) {
          unawaited(_refresh());
        }
        wasConnected = connected;
        connectedBefore = connectedBefore || connected;
      }),
    ];
    ref.onDispose(() {
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });
    return ref.read(roomsApiProvider).invites();
  }

  /// Accepts [invite]: the player takes a seat and gets the lobby to open. The invitation is gone
  /// afterwards whether it worked or the room no longer takes players.
  Future<LobbyState> accept(RoomInvite invite) async {
    try {
      final lobby = await ref.read(roomsSocketProvider).send(RoomsEvents.respondToInvite, (
        roomId: invite.roomId,
        accept: true,
      ));
      _remove(invite.roomId);
      return lobby!;
    } on AppFailure catch (failure) {
      if (_gone(failure.code)) _remove(invite.roomId);
      rethrow;
    }
  }

  Future<void> decline(RoomInvite invite) async {
    await ref.read(roomsSocketProvider).send(RoomsEvents.respondToInvite, (
      roomId: invite.roomId,
      accept: false,
    ));
    _remove(invite.roomId);
  }

  void _onInvite(RoomInvite invite) {
    final current = state.valueOrNull ?? const <RoomInvite>[];
    state = AsyncData([invite, ...current.where((other) => other.roomId != invite.roomId)]);
    ref.read(incomingInviteProvider.notifier).state = invite;
  }

  Future<void> _refresh() async {
    try {
      final invites = await ref.read(roomsApiProvider).invites();
      state = AsyncData(invites);
    } on AppFailure {
      // Keep what is shown; the next reconnect or screen visit tries again.
    }
  }

  void _remove(String roomId) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final invite in current)
        if (invite.roomId != roomId) invite,
    ]);
  }

  static bool _gone(AppErrorCode code) =>
      code == AppErrorCode.notFound ||
      code == AppErrorCode.roomFull ||
      code == AppErrorCode.roomStarted;
}

final invitesControllerProvider = AsyncNotifierProvider<InvitesController, List<RoomInvite>>(
  InvitesController.new,
);

/// The invitation that just arrived over the socket, for the in-app banner. The banner clears it.
final incomingInviteProvider = StateProvider<RoomInvite?>((ref) => null);
