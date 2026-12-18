import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

/// Where a picture upload or removal stands.
@immutable
class AvatarState {
  const AvatarState({this.busy = false, this.progress, this.error});

  /// An upload or removal is running.
  final bool busy;

  /// 0 to 1 while bytes go out; null before the first progress report and for removals.
  final double? progress;

  /// Why the last attempt failed; cleared by the next one.
  final AppErrorCode? error;
}

/// Uploads and removes the signed-in player's picture through the session, so every screen that
/// shows the player's avatar gets the new picture at once.
class AvatarController extends AutoDisposeNotifier<AvatarState> {
  @override
  AvatarState build() => const AvatarState();

  /// Returns true when the new picture is saved.
  Future<bool> upload(Uint8List bytes) => _run(
    () => ref
        .read(sessionControllerProvider.notifier)
        .uploadAvatar(bytes, onProgress: (sent) => state = AvatarState(busy: true, progress: sent)),
  );

  /// Returns true when the picture is gone.
  Future<bool> remove() => _run(() => ref.read(sessionControllerProvider.notifier).removeAvatar());

  Future<bool> _run(Future<void> Function() action) async {
    if (state.busy) return false;
    state = const AvatarState(busy: true);
    // Keep the provider alive while the request runs, even if the screen goes away.
    final link = ref.keepAlive();
    try {
      await action();
      state = const AvatarState();
      return true;
    } on AppFailure catch (failure) {
      state = AvatarState(error: failure.code);
      return false;
    } finally {
      link.close();
    }
  }
}

final AutoDisposeNotifierProvider<AvatarController, AvatarState> avatarControllerProvider =
    NotifierProvider.autoDispose<AvatarController, AvatarState>(AvatarController.new);
