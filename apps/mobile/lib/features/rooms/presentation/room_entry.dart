import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// Opens a room through [open] (create, join by code, accept an invite) and goes to its lobby.
///
/// A player sits in one room at a time. When the server answers `ALREADY_IN_ROOM` this asks
/// whether to leave the other room; on yes it leaves (`room:leave` needs no room id) and tries
/// once more. Other failures show as a snack bar. Returns whether the lobby opened.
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
    final leave = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            content: Text(l10n.roomErrorAlreadyIn),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              FilledButton(
                key: const Key('room-leave-other'),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.roomLeaveOther),
              ),
            ],
          ),
    );
    if (leave != true || !context.mounted) return false;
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
