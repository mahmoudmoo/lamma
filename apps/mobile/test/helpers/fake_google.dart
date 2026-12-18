import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';

/// [GoogleAuthClient] without Google: tests choose whether the build has a client id, which
/// platform shape it has (own button vs Google's web button) and what the account picker returns.
class FakeGoogleAuthClient implements GoogleAuthClient {
  FakeGoogleAuthClient({this.isEnabled = false, this.supportsButtonTap = true});

  @override
  bool isEnabled;

  @override
  bool supportsButtonTap;

  /// The ID token the next [signIn] returns; `null` means the player closed the picker.
  String? nextIdToken = 'google:player@gmail.example';

  /// When set, the next [signIn] throws this instead (Google refused, interrupted, ...).
  AppFailure? nextFailure;

  /// Completes [signIn] only when set and completed (to observe the busy state).
  Completer<void>? signInGate;

  int signInCalls = 0;
  int signOutCalls = 0;
  final _webTokens = StreamController<String>.broadcast();

  /// Web: Google's button "returns" this token.
  void emitWebToken(String idToken) => _webTokens.add(idToken);

  /// Web: Google's button fails.
  void emitWebError(Object error) => _webTokens.addError(error);

  @override
  Future<String?> signIn() async {
    signInCalls++;
    await signInGate?.future;
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    return nextIdToken;
  }

  @override
  Stream<String> get idTokens => _webTokens.stream;

  @override
  Widget webButton({required String locale}) =>
      SizedBox(key: ValueKey('fake-gis-button-$locale'), height: 44, width: 300);

  @override
  Future<void> signOut() async => signOutCalls++;
}
