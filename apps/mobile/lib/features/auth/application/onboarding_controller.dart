import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';

/// How long the player must stop typing before the availability request goes out.
const usernameDebounce = Duration(milliseconds: 400);

enum UsernameStatus { idle, checking, available, taken, reserved, invalid, failed }

@immutable
class OnboardingState {
  const OnboardingState({
    required this.username,
    required this.displayName,
    this.status = UsernameStatus.idle,
    this.submitting = false,
    this.error,
  });

  final String username;
  final String displayName;
  final UsernameStatus status;
  final bool submitting;

  /// Failure of the last submit, or `null`.
  final AppErrorCode? error;

  bool get canSubmit =>
      status == UsernameStatus.available && displayName.trim().isNotEmpty && !submitting;

  OnboardingState copyWith({
    String? username,
    String? displayName,
    UsernameStatus? status,
    bool? submitting,
    AppErrorCode? error,
    bool clearError = false,
  }) => OnboardingState(
    username: username ?? this.username,
    displayName: displayName ?? this.displayName,
    status: status ?? this.status,
    submitting: submitting ?? this.submitting,
    error: clearError ? null : error ?? this.error,
  );
}

/// Username + display name step.
///
/// The availability check is debounced ([usernameDebounce]) and every answer carries the
/// generation it was asked for, so a slow answer for "nou" can never overwrite the verdict for
/// "nour". A name that cannot be valid is rejected locally without a request.
class OnboardingController extends AutoDisposeNotifier<OnboardingState> {
  /// [editing]: the profile's "change username" sheet. It starts from the current username,
  /// unchecked, instead of a suggestion from the email.
  OnboardingController({this.editing = false});

  final bool editing;

  Timer? _debounce;
  int _generation = 0;
  bool _alive = true;

  /// The base for suggestions: the account's email local part.
  String suggestionBase = '';

  @override
  OnboardingState build() {
    ref.onDispose(() {
      _alive = false;
      _debounce?.cancel();
    });
    final user = ref.read(sessionControllerProvider).user;
    if (editing) {
      return OnboardingState(username: user?.username ?? '', displayName: user?.displayName ?? '');
    }
    suggestionBase = UsernameRules.sanitize(user?.email?.split('@').first ?? '');
    final initial = UsernameRules.isWellFormed(suggestionBase) ? suggestionBase : '';
    if (initial.isNotEmpty) {
      // Check the pre-filled name straight away; `state` is not readable inside build yet.
      scheduleMicrotask(() => _check(initial, _generation));
    }
    return OnboardingState(
      username: initial,
      displayName: user?.displayName ?? '',
      status: initial.isEmpty ? UsernameStatus.idle : UsernameStatus.checking,
    );
  }

  List<String> get suggestions => UsernameRules.suggestions(suggestionBase);

  void setDisplayName(String value) => state = state.copyWith(displayName: value, clearError: true);

  void setUsername(String raw) {
    _debounce?.cancel();
    final generation = ++_generation;
    final username = UsernameRules.normalize(raw);
    if (username.isEmpty) {
      state = state.copyWith(username: raw, status: UsernameStatus.idle, clearError: true);
      return;
    }
    if (!UsernameRules.isWellFormed(username)) {
      state = state.copyWith(username: raw, status: UsernameStatus.invalid, clearError: true);
      return;
    }
    state = state.copyWith(username: raw, status: UsernameStatus.checking, clearError: true);
    _debounce = Timer(usernameDebounce, () => _check(username, generation));
  }

  Future<void> _check(String username, int generation) async {
    UsernameStatus status;
    try {
      final answer = await ref.read(accountApiProvider).usernameAvailable(username);
      status = switch (answer.reason) {
        _ when answer.available => UsernameStatus.available,
        UsernameUnavailableReason.taken => UsernameStatus.taken,
        UsernameUnavailableReason.reserved => UsernameStatus.reserved,
        _ => UsernameStatus.invalid,
      };
    } on AppFailure {
      status = UsernameStatus.failed;
    }
    if (_alive && generation == _generation) state = state.copyWith(status: status);
  }

  /// Saves the profile. On success the session changes and the router moves on to Home.
  Future<void> submit() async {
    if (!state.canSubmit) return;
    final username = UsernameRules.normalize(state.username);
    state = state.copyWith(submitting: true, clearError: true);
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .saveProfile(username: username, displayName: state.displayName.trim());
      if (_alive) state = state.copyWith(submitting: false);
    } on AppFailure catch (failure) {
      if (!_alive) return;
      state = state.copyWith(
        submitting: false,
        error: failure.code,
        // Somebody claimed the name between the check and the save.
        status: failure.code == AppErrorCode.usernameTaken ? UsernameStatus.taken : null,
      );
    }
  }
}

final AutoDisposeNotifierProvider<OnboardingController, OnboardingState>
onboardingControllerProvider = NotifierProvider.autoDispose<OnboardingController, OnboardingState>(
  OnboardingController.new,
);

/// The profile's "change username" sheet: same live check and save as onboarding.
final AutoDisposeNotifierProvider<OnboardingController, OnboardingState>
usernameChangeControllerProvider =
    NotifierProvider.autoDispose<OnboardingController, OnboardingState>(
      () => OnboardingController(editing: true),
    );
