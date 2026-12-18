import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';

/// The user-facing message for a failed sign-in, sign-up or profile save. Branches on the
/// machine-readable code, never on the server's English message.
String authFailureText(AppLocalizations l10n, AppErrorCode code) => switch (code) {
  AppErrorCode.invalidCredentials => l10n.authErrorInvalidCredentials,
  AppErrorCode.emailTaken => l10n.authErrorEmailTaken,
  AppErrorCode.usernameTaken => l10n.usernameTaken,
  AppErrorCode.usernameCooldown => l10n.usernameCooldown,
  AppErrorCode.rateLimited => l10n.authErrorRateLimited,
  AppErrorCode.network => l10n.errorNetwork,
  _ => l10n.errorGeneric,
};
