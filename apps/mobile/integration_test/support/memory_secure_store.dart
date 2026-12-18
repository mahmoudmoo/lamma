import 'package:lamma/core/storage/secure_store.dart';

/// [SecureStore] in memory: the browser keystore would leak a session from one journey into the
/// next (and between runs). Pass the same instance to two launches to simulate closing and
/// reopening the app.
class MemorySecureStore implements SecureStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
