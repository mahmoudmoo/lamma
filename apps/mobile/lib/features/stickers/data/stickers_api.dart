import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

/// The player's stickers (LAM-65) over REST. Sending one at the table goes over the socket.
class StickersApi {
  StickersApi(this._client);

  final ApiClient _client;

  /// The built-in pack, mine and my friends'.
  Future<StickerList> list() => _client.get('/stickers', decode: StickerList.fromJson);

  /// Adds a PNG, WebP or GIF of at most 2 MB to my stickers. The API answers 409
  /// `STICKER_QUOTA_EXCEEDED` at 50, 413 over 2 MB and 415 for anything else.
  Future<Sticker> upload(Uint8List bytes) => _client.upload(
    '/stickers',
    data: FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: 'sticker')}),
    decode: Sticker.fromJson,
  );

  /// Copies a sticker I saw in the chat into mine.
  Future<Sticker> save(String stickerId) =>
      _client.post('/stickers/${Uri.encodeComponent(stickerId)}/save', decode: Sticker.fromJson);

  /// Deletes one of mine.
  Future<void> remove(String stickerId) =>
      _client.delete('/stickers/${Uri.encodeComponent(stickerId)}');
}

final stickersApiProvider = Provider<StickersApi>(
  (ref) => StickersApi(ref.watch(apiClientProvider)),
);
