import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/friends/data/friends_api.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// Where the username search stands.
enum UserSearchPhase {
  /// Fewer than 2 characters typed: nothing is sent.
  idle,

  /// The text has characters a username cannot have: nothing is sent.
  invalid,

  /// Waiting for the debounce or the API.
  searching,

  done,
  failed,
}

@immutable
class UserSearchState {
  const UserSearchState({
    this.query = '',
    this.phase = UserSearchPhase.idle,
    this.results = const [],
    this.failure,
  });

  /// The trimmed, lower-cased text (usernames are lower case).
  final String query;
  final UserSearchPhase phase;
  final List<UserSearchResult> results;
  final AppErrorCode? failure;
}

/// Username search with a debounce, so typing "karim" sends one request instead of five, and
/// "latest wins", so a slow answer for "ka" never replaces the answer for "kar".
class UserSearchController extends AutoDisposeNotifier<UserSearchState> {
  /// Pause after the last keystroke before searching.
  static const debounce = Duration(milliseconds: 350);

  /// Shortest prefix the API accepts (`USER_SEARCH_MIN_LENGTH`).
  static const minLength = 2;

  static final _alphabet = RegExp(r'^[a-z0-9_.]+$');

  Timer? _timer;
  int _generation = 0;

  @override
  UserSearchState build() {
    ref.onDispose(() => _timer?.cancel());
    return const UserSearchState();
  }

  /// Called on every keystroke.
  void setQuery(String text) {
    final query = text.trim().toLowerCase();
    _timer?.cancel();
    final generation = ++_generation;
    if (query.length < minLength) {
      state = UserSearchState(query: query);
      return;
    }
    if (!_alphabet.hasMatch(query)) {
      state = UserSearchState(query: query, phase: UserSearchPhase.invalid);
      return;
    }
    state = UserSearchState(query: query, phase: UserSearchPhase.searching);
    _timer = Timer(debounce, () => unawaited(_run(query, generation)));
  }

  /// Runs the current search again (after a failure).
  Future<void> retry() => _run(state.query, ++_generation);

  Future<void> _run(String query, int generation) async {
    state = UserSearchState(query: query, phase: UserSearchPhase.searching);
    try {
      final results = await ref.read(friendsApiProvider).search(query);
      if (generation != _generation) return;
      state = UserSearchState(query: query, phase: UserSearchPhase.done, results: results);
    } on AppFailure catch (failure) {
      if (generation != _generation) return;
      state = UserSearchState(query: query, phase: UserSearchPhase.failed, failure: failure.code);
    }
  }
}

final userSearchControllerProvider =
    AutoDisposeNotifierProvider<UserSearchController, UserSearchState>(UserSearchController.new);
