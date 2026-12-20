import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/match/application/match_connection.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';

/// Keeps the app's sockets (the main one, the lobby's `/rooms` and the table's `/match`) open
/// exactly while an onboarded player is signed in: presence, friend events and invitations need
/// them on every screen, and nothing may stay connected after sign-out.
/// Signing in as someone else reconnects with the new player's token.
final realtimeLinkProvider = Provider<void>((ref) {
  final clients = [
    ref.watch(realtimeClientProvider),
    ref.watch(roomsRealtimeClientProvider),
    ref.watch(matchRealtimeClientProvider),
  ];
  String? connectedAs;
  ref.listen(sessionControllerProvider, (_, session) {
    final userId = session.isSignedIn && !session.needsOnboarding ? session.user!.id : null;
    if (userId == connectedAs) return;
    connectedAs = userId;
    for (final client in clients) {
      client.disconnect();
      if (userId != null) unawaited(client.connect());
    }
  }, fireImmediately: true);
});
