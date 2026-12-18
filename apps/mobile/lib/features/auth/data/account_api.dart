import 'dart:typed_data';

import 'package:dio/dio.dart';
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

  /// Uploads a new picture and returns its URL. [onProgress] gets 0 to 1 as the bytes go out. The
  /// API re-encodes it as a 256 px square WebP; it answers 413 over 2 MB and 415 for a non-image.
  Future<String> uploadAvatar(Uint8List bytes, {void Function(double sent)? onProgress}) =>
      _client.upload(
        '/me/avatar',
        data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: 'avatar')}),
        onSendProgress:
            onProgress == null
                ? null
                : (sent, total) => onProgress(total <= 0 ? 0 : (sent / total).clamp(0, 1)),
        decode: (json) => (json! as Map<String, dynamic>)['avatarUrl'] as String,
      );

  /// Goes back to the initials avatar.
  Future<void> removeAvatar() => _client.delete('/me/avatar');
}

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi(ref.watch(apiClientProvider)));
