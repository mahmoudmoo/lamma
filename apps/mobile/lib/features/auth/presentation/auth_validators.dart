import 'package:lamma/core/l10n/l10n.dart';

/// Client-side form checks. They only save a round trip: the API validates again.
abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const passwordMin = 8;
  static const passwordMax = 72;

  static String? email(AppLocalizations l10n, String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.length <= 254 && _email.hasMatch(trimmed) ? null : l10n.authEmailInvalid;
  }

  static String? password(AppLocalizations l10n, String? value) {
    final length = value?.length ?? 0;
    if (length < passwordMin) return l10n.authPasswordTooShort;
    if (length > passwordMax) return l10n.authPasswordTooLong;
    return null;
  }
}
