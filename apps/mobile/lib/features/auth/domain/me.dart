import 'package:flutter/foundation.dart';

/// The signed-in player (`GET /me`, and `user` in every auth response).
@immutable
class Me {
  const Me({
    required this.id,
    required this.displayName,
    required this.needsOnboarding,
    this.email,
    this.username,
    this.avatarUrl,
  });

  /// Decodes the API's `Me` object; throws `TypeError` on a malformed body, which `ApiClient`
  /// reports as a typed failure.
  factory Me.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Me(
      id: map['id'] as String,
      email: map['email'] as String?,
      username: map['username'] as String?,
      displayName: map['displayName'] as String,
      avatarUrl: map['avatarUrl'] as String?,
      needsOnboarding: map['needsOnboarding'] as bool,
    );
  }

  final String id;
  final String? email;

  /// Null until the player finishes onboarding.
  final String? username;
  final String displayName;
  final String? avatarUrl;

  /// True until a username is picked; the router sends such players to onboarding.
  final bool needsOnboarding;

  /// The same player with another picture; `null` goes back to the initials avatar.
  Me withAvatar(String? url) => Me(
    id: id,
    email: email,
    username: username,
    displayName: displayName,
    avatarUrl: url,
    needsOnboarding: needsOnboarding,
  );

  @override
  bool operator ==(Object other) =>
      other is Me &&
      other.id == id &&
      other.email == email &&
      other.username == username &&
      other.displayName == displayName &&
      other.avatarUrl == avatarUrl &&
      other.needsOnboarding == needsOnboarding;

  @override
  int get hashCode => Object.hash(id, email, username, displayName, avatarUrl, needsOnboarding);
}

/// A token pair plus the player (answer of register, login and refresh).
@immutable
class AuthSession {
  const AuthSession({required this.accessToken, required this.refreshToken, required this.user});

  factory AuthSession.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return AuthSession(
      accessToken: map['accessToken'] as String,
      refreshToken: map['refreshToken'] as String,
      user: Me.fromJson(map['user']),
    );
  }

  final String accessToken;
  final String refreshToken;
  final Me user;
}
