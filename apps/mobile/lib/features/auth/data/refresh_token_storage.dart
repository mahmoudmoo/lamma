import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/storage/secure_store.dart';

/// Persists the refresh token (and nothing else) in the platform keystore. The access token lives
/// in memory only: it is short-lived and cheap to get again from the refresh token.
class RefreshTokenStorage {
  RefreshTokenStorage(this._store);

  static const key = 'auth.refresh_token';

  final SecureStore _store;

  Future<String?> read() => _store.read(key);

  Future<void> write(String token) => _store.write(key, token);

  Future<void> clear() => _store.delete(key);
}

final refreshTokenStorageProvider = Provider<RefreshTokenStorage>(
  (ref) => RefreshTokenStorage(ref.watch(secureStoreProvider)),
);
