import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

/// Keeps the app's socket open exactly while an onboarded player is signed in: presence and
/// friend events need it on every screen, and nothing may stay connected after sign-out.
/// Signing in as someone else reconnects with the new player's token.
final realtimeLinkProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  String? connectedAs;
  ref.listen(sessionControllerProvider, (_, session) {
    final userId = session.isSignedIn && !session.needsOnboarding ? session.user!.id : null;
    if (userId == connectedAs) return;
    if (connectedAs != null) client.disconnect();
    connectedAs = userId;
    if (userId != null) unawaited(client.connect());
  }, fireImmediately: true);
});
