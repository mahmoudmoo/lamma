/// Username rules, mirrored from `packages/shared/src/username.ts`. The API stays the authority;
/// the client only uses them to skip a request for a name that cannot be valid and to explain
/// why instantly.
abstract final class UsernameRules {
  static const minLength = 3;
  static const maxLength = 20;
  static const changeCooldownDays = 30;
  static const displayNameMaxLength = 40;

  static final _pattern = RegExp(r'^[a-z0-9_]([a-z0-9_.]*[a-z0-9_])?$');

  /// Lower-cases and trims like the API does before validating.
  static String normalize(String raw) => raw.trim().toLowerCase();

  /// Whether [raw] (already normalized) is a well-formed username.
  static bool isWellFormed(String raw) =>
      raw.length >= minLength && raw.length <= maxLength && _pattern.hasMatch(raw);

  /// Turns free text (an email's local part, a display name) into a base for suggestions:
  /// lower-case `[a-z0-9_.]` only, without leading/trailing dots. May be shorter than the minimum.
  static String sanitize(String raw) {
    final cleaned = raw.toLowerCase().replaceAll(RegExp('[^a-z0-9_.]'), '');
    return cleaned.replaceAll(RegExp(r'^\.+|\.+$'), '');
  }

  /// Up to two suggestions derived from [base], each already well-formed.
  static List<String> suggestions(String base) {
    final clean = sanitize(base);
    if (clean.isEmpty) return const [];
    String fit(String suffix) {
      final room = maxLength - suffix.length;
      final head = clean.length > room ? clean.substring(0, room) : clean;
      return '$head$suffix';
    }

    return [
      for (final candidate in [fit('.estim'), fit('_10')])
        if (isWellFormed(candidate) && candidate != clean) candidate,
    ];
  }
}

/// Why a username cannot be used (`reason` of `GET /users/username-available`).
enum UsernameUnavailableReason {
  taken,
  reserved,
  invalid;

  static UsernameUnavailableReason? fromWire(String? value) => switch (value) {
    'TAKEN' => taken,
    'RESERVED' => reserved,
    'INVALID' => invalid,
    _ => null,
  };
}

/// Answer of `GET /users/username-available`.
class UsernameAvailability {
  const UsernameAvailability({required this.available, this.reason});

  factory UsernameAvailability.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return UsernameAvailability(
      available: map['available'] as bool,
      reason: UsernameUnavailableReason.fromWire(map['reason'] as String?),
    );
  }

  final bool available;
  final UsernameUnavailableReason? reason;
}
