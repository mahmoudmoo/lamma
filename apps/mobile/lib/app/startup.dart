import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

/// Work that must finish before the first real screen: the splash shows until it completes.
///
/// Restores the stored session (refresh token → `/refresh` → `/me`), so the router can choose
/// between sign-in, onboarding and home without a flash of the wrong screen. It never throws:
/// a session that cannot be restored just leaves the player signed out.
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.read(sessionControllerProvider.notifier).restore();
});
