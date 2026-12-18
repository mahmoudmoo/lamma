import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/auth/domain/me.dart';

/// The `/auth/*` endpoints. Uses a client WITHOUT the bearer/refresh interceptor: these calls
/// carry no access token, and a 401 here (wrong password, dead refresh token) is an answer, not
/// something to refresh and retry.
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  Future<AuthSession> register({required String email, required String password}) => _client.post(
    '/auth/register',
    body: {'email': email, 'password': password},
    decode: AuthSession.fromJson,
  );

  Future<AuthSession> login({required String email, required String password}) => _client.post(
    '/auth/login',
    body: {'email': email, 'password': password},
    decode: AuthSession.fromJson,
  );

  /// `POST /auth/google`: only the Google ID token; the API reads who it is from the verified token.
  Future<AuthSession> google({required String idToken}) =>
      _client.post('/auth/google', body: {'idToken': idToken}, decode: AuthSession.fromJson);

  Future<AuthSession> refresh(String refreshToken) => _client.post(
    '/auth/refresh',
    body: {'refreshToken': refreshToken},
    decode: AuthSession.fromJson,
  );

  Future<void> logout(String refreshToken) =>
      _client.post('/auth/logout', body: {'refreshToken': refreshToken}, decode: (_) {});
}

/// Client for the unauthenticated auth calls (see [AuthApi]).
final plainApiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient.create(baseUrl: Env.apiUrl);
  ref.onDispose(client.close);
  return client;
});

final authApiProvider = Provider<AuthApi>((ref) => AuthApi(ref.watch(plainApiClientProvider)));
