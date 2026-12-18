/// Build-time configuration, injected with `--dart-define` so no URL or secret is hard-coded in
/// source. The `pnpm mobile:*` scripts pass `API_URL`; the default targets `pnpm dev`.
abstract final class Env {
  /// Base URL of the Lamma API (REST and Socket.IO share it), without a trailing slash.
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:4000',
  );

  /// OAuth **web** client id (a public identifier, not a secret), from
  /// `--dart-define=GOOGLE_WEB_CLIENT_ID=...` (`pnpm mobile:*` forwards the env var). Empty
  /// leaves "Continue with Google" visibly disabled. On Android it is the `serverClientId`: the
  /// audience of the ID token the API verifies.
  static const String googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
}
