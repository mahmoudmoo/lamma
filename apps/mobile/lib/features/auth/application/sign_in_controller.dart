import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';

enum AuthMode { signIn, signUp }

/// What the sign-in / sign-up form shows besides the text the player typed.
@immutable
class SignInState {
  const SignInState({this.mode = AuthMode.signIn, this.submitting = false, this.error});

  final AuthMode mode;
  final bool submitting;

  /// The failure of the last submit, or `null`. Cleared when the player edits or switches mode.
  final AppErrorCode? error;

  SignInState copyWith({AuthMode? mode, bool? submitting, AppErrorCode? error, bool? clearError}) =>
      SignInState(
        mode: mode ?? this.mode,
        submitting: submitting ?? this.submitting,
        error: clearError ?? false ? null : error ?? this.error,
      );
}

/// Drives the sign-in / sign-up form: mode toggle, submit, "Continue with Google" and the server's
/// answer. Navigation is
/// not decided here: a successful submit changes the session and the router redirects.
class SignInController extends AutoDisposeNotifier<SignInState> {
  bool _alive = true;

  @override
  SignInState build() {
    ref.onDispose(() => _alive = false);
    return const SignInState();
  }

  void setMode(AuthMode mode) => state = SignInState(mode: mode);

  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }

  Future<void> submit({required String email, required String password}) async {
    if (state.submitting) return;
    state = state.copyWith(submitting: true, clearError: true);
    final session = ref.read(sessionControllerProvider.notifier);
    AppErrorCode? error;
    try {
      if (state.mode == AuthMode.signUp) {
        await session.signUp(email: email, password: password);
      } else {
        await session.signIn(email: email, password: password);
      }
    } on AppFailure catch (failure) {
      error = failure.code;
    }
    // The screen may be gone already: a successful submit redirects away from it.
    if (_alive) state = state.copyWith(submitting: false, error: error);
  }

  /// Android: the app's own button opens Google's account picker, then the ID token is exchanged
  /// for a Lamma session. Closing the picker is not an error: the form just becomes usable again.
  Future<void> continueWithGoogle() => _google(() async {
    final idToken = await ref.read(googleAuthClientProvider).signIn();
    if (idToken != null) {
      await ref.read(sessionControllerProvider.notifier).signInWithGoogle(idToken);
    }
  });

  /// Web: Google draws its own button and hands the ID token over (see [GoogleAuthClient.idTokens]).
  Future<void> exchangeGoogleToken(String idToken) =>
      _google(() => ref.read(sessionControllerProvider.notifier).signInWithGoogle(idToken));

  /// Web: Google's own button failed (popup blocked, misconfigured client, ...).
  void showGoogleFailure(Object error) {
    state = state.copyWith(
      submitting: false,
      error: error is AppFailure ? error.code : AppErrorCode.googleUnavailable,
    );
  }

  Future<void> _google(Future<void> Function() attempt) async {
    if (state.submitting) return;
    state = state.copyWith(submitting: true, clearError: true);
    AppErrorCode? error;
    try {
      await attempt();
    } on AppFailure catch (failure) {
      error = failure.code;
    }
    if (_alive) state = state.copyWith(submitting: false, error: error);
  }
}

final AutoDisposeNotifierProvider<SignInController, SignInState> signInControllerProvider =
    NotifierProvider.autoDispose<SignInController, SignInState>(SignInController.new);
