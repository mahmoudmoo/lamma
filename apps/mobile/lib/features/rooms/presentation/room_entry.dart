import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// Opens a room through [open] (create, join by code, accept an invite) and goes to its lobby.
///
/// A player sits in one room at a time. When the server answers `ALREADY_IN_ROOM` this says which
/// (a game still being played, or a lobby) and offers to go back to it (Dec 31) or to leave it; on
/// leave it leaves (`room:leave` needs no room id) and tries once more. Other failures show as a
/// snack bar. Returns whether the lobby opened.
Future<bool> enterRoom(BuildContext context, WidgetRef ref, Future<String> Function() open) async {
  final l10n = context.l10n;
  try {
    final roomId = await open();
    if (context.mounted) context.go(AppRoutes.room(roomId));
    return true;
  } on AppFailure catch (failure) {
    if (!context.mounted) return false;
    if (failure.code != AppErrorCode.alreadyInRoom) {
      showSnack(context, roomFailureText(l10n, failure));
      return false;
    }
    MyRoom? other;
    try {
      other = await ref.read(roomsApiProvider).mine();
    } on AppFailure {
      other = null;
    }
    if (!context.mounted) return false;
    final choice = await showDialog<_Choice>(
      context: context,
      builder:
          (context) => AlertDialog(
            content: Text(other?.playing ?? false ? l10n.roomErrorInGame : l10n.roomErrorAlreadyIn),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(_Choice.cancel),
                child: Text(l10n.actionCancel),
              ),
              TextButton(
                key: const Key('room-leave-other'),
                onPressed: () => Navigator.of(context).pop(_Choice.leave),
                child: Text(l10n.roomLeaveOther),
              ),
              if (other != null)
                FilledButton(
                  key: const Key('room-back-to-game'),
                  onPressed: () => Navigator.of(context).pop(_Choice.back),
                  child: Text(l10n.roomBackToGame),
                ),
            ],
          ),
    );
    if (!context.mounted) return false;
    if (choice == _Choice.back && other != null) {
      goBackTo(context, other);
      return true;
    }
    if (choice != _Choice.leave) return false;
    try {
      await ref.read(roomsSocketProvider).send(RoomsEvents.leave, null);
      final roomId = await open();
      if (context.mounted) context.go(AppRoutes.room(roomId));
      return true;
    } on AppFailure catch (failure) {
      if (context.mounted) showSnack(context, roomFailureText(l10n, failure));
      return false;
    }
  }
}

enum _Choice { cancel, leave, back }

/// Takes the player back to [room]: its match while one is played, else its lobby.
void goBackTo(BuildContext context, MyRoom room) {
  final matchId = room.matchId;
  context.go(matchId == null ? AppRoutes.room(room.id) : AppRoutes.match(matchId));
}
