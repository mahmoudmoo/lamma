import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/stickers/data/stickers_api.dart';

/// Answers every request with [status] and [body], recording the method and path.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object? body;
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add('${options.method} ${options.uri.path}');
    if (requestStream != null) await requestStream.drain<void>();
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const Map<String, Object?> _sticker = {
  'id': '11111111-1111-4111-8111-111111111111',
  'key': null,
  'url': 'https://storage.lamma.invalid/stickers/u/1.webp',
  'animated': false,
  'ownerId': 'u',
};

(StickersApi, _Adapter) _api(int status, Object? body) {
  final adapter = _Adapter(status, body);
  final dio = Dio(BaseOptions(baseUrl: 'https://api.lamma.invalid'))..httpClientAdapter = adapter;
  return (StickersApi(ApiClient(dio)), adapter);
}

void main() {
  test('lists, uploads, saves and deletes', () async {
    final (list, listed) = _api(200, {
      'builtIn': <Object?>[],
      'mine': [_sticker],
      'friends': <Object?>[],
    });
    expect((await list.list()).mine.single.url, _sticker['url']);

    final (upload, uploaded) = _api(201, _sticker);
    expect((await upload.upload(Uint8List.fromList([1, 2, 3]))).ownerId, 'u');

    final (save, saved) = _api(201, _sticker);
    await save.save('a b');

    final (remove, removed) = _api(204, null);
    await remove.remove('s1');

    expect(
      [...listed.asked, ...uploaded.asked, ...saved.asked, ...removed.asked],
      ['GET /stickers', 'POST /stickers', 'POST /stickers/a%20b/save', 'DELETE /stickers/s1'],
    );
  });

  test('the quota refusal keeps its code', () async {
    final (api, _) = _api(409, {
      'error': {'code': 'STICKER_QUOTA_EXCEEDED', 'message': 'full'},
    });
    await expectLater(
      api.upload(Uint8List(1)),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.stickerQuotaExceeded)),
    );
  });
}
