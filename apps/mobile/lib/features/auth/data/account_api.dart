import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';

/// The signed-in player's own account (`/me`, profile, username check). Goes through the
/// authenticated client, so the bearer token and the refresh-and-retry on 401 apply.
class AccountApi {
  AccountApi(this._client);

  final ApiClient _client;

  Future<Me> me() => _client.get('/me', decode: Me.fromJson);

  Future<UsernameAvailability> usernameAvailable(String username) => _client.get(
    '/users/username-available',
    query: {'u': username},
    decode: UsernameAvailability.fromJson,
  );

  Future<Me> updateProfile({required String username, required String displayName}) => _client.put(
    '/me/profile',
    body: {'username': username, 'displayName': displayName},
    decode: Me.fromJson,
  );
}

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi(ref.watch(apiClientProvider)));
