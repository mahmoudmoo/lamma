import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/stickers/data/sticker_cropper.dart';
import 'package:lamma/features/stickers/data/sticker_picker.dart';
import 'package:lamma/features/stickers/data/stickers_api.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

/// The built-in pack's keys, in the app's order (`BUILT_IN_STICKERS` in `packages/shared`).
const builtInStickerKeys = [
  'sahbak-baak',
  'el-tarneeb-fein',
  'dash-ya-moallem',
  'eh-el-leab-dah',
  'with',
  'over-wala-under',
  'mestanni-eh',
  'khallik-gamed',
  'yalla-besoraa',
  'laaba-helwa',
  'maalesh',
  'kasbaneen',
  'hazz-wehesh',
  'akhadtaha',
  'sabrak-alayya',
  'el-kotsheena',
];

/// Stickers (LAM-65) in memory: the built-in pack, each player's own, and friends' through
/// [friendsOf]. [me] names who the requests act as.
class FakeStickerServer {
  FakeStickerServer({required this.me, required this.friendsOf});

  final String Function() me;
  final Set<String> Function(String userId) friendsOf;

  final List<Sticker> builtIn = [
    for (final (i, key) in builtInStickerKeys.indexed)
      Sticker(
        id: '1a3a0000-0000-4000-8000-0000000001${(i + 1).toString().padLeft(2, '0')}',
        key: key,
      ),
  ];

  /// Every uploaded or saved sticker, newest last.
  final custom = <Sticker>[];

  /// Pictures uploaded, in order.
  final uploads = <Uint8List>[];

  /// The next sticker request fails with this, then it is cleared.
  AppFailure? failNext;

  var _counter = 0;

  late final api = _FakeStickersApi(this);

  /// What the picker returns next (null: the player backs out).
  Uint8List? picked;
  late final picker = _FakePicker(this);

  /// Squares cropped, in the picture's pixels.
  final crops = <Rect>[];
  late final cropper = _FakeCropper(this);

  /// A sticker [userId] owns, as if they had uploaded it earlier.
  Sticker addFor(String userId) {
    final sticker = Sticker(
      id: 'sticker-${++_counter}',
      url: 'https://storage.lamma.invalid/stickers/$userId/$_counter.webp',
      ownerId: userId,
    );
    custom.add(sticker);
    return sticker;
  }

  Sticker? find(String id) =>
      [...builtIn, ...custom].where((sticker) => sticker.id == id).firstOrNull;

  /// Whether [userId] may send or save [sticker]: built-in, theirs, or a friend's.
  bool visible(String userId, Sticker sticker) =>
      sticker.builtIn || sticker.ownerId == userId || friendsOf(userId).contains(sticker.ownerId);

  void _maybeFail() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
  }
}

class _FakeStickersApi extends StickersApi {
  _FakeStickersApi(this._server) : super(ApiClient(Dio()));

  final FakeStickerServer _server;

  @override
  Future<StickerList> list() async {
    _server._maybeFail();
    final me = _server.me();
    final friends = _server.friendsOf(me);
    return StickerList(
      builtIn: _server.builtIn,
      mine: _server.custom.reversed.where((s) => s.ownerId == me).toList(),
      friends: _server.custom.reversed.where((s) => friends.contains(s.ownerId)).toList(),
    );
  }

  @override
  Future<Sticker> upload(Uint8List bytes) async {
    _server._maybeFail();
    _quota();
    _server.uploads.add(bytes);
    return _server.addFor(_server.me());
  }

  @override
  Future<Sticker> save(String stickerId) async {
    _server._maybeFail();
    final me = _server.me();
    final sticker = _server.find(stickerId);
    if (sticker == null || sticker.url == null || !_server.visible(me, sticker)) {
      throw const AppFailure(code: AppErrorCode.notFound, statusCode: 404);
    }
    _quota();
    final copy = Sticker(id: 'sticker-${++_server._counter}', url: sticker.url, ownerId: me);
    _server.custom.add(copy);
    return copy;
  }

  @override
  Future<void> remove(String stickerId) async {
    _server._maybeFail();
    final me = _server.me();
    final before = _server.custom.length;
    _server.custom.removeWhere((s) => s.id == stickerId && s.ownerId == me);
    if (_server.custom.length == before) {
      throw const AppFailure(code: AppErrorCode.notFound, statusCode: 404);
    }
  }

  void _quota() {
    final me = _server.me();
    if (_server.custom.where((s) => s.ownerId == me).length >= stickerQuota) {
      throw const AppFailure(code: AppErrorCode.stickerQuotaExceeded, statusCode: 409);
    }
  }
}

class _FakePicker extends StickerPicker {
  _FakePicker(this._server);

  final FakeStickerServer _server;

  @override
  Future<Uint8List?> pick() async => _server.picked;
}

class _FakeCropper extends StickerCropper {
  _FakeCropper(this._server);

  final FakeStickerServer _server;

  /// Every picture is 800 × 600 here.
  static const size = Size(800, 600);

  @override
  Future<Size> measure(Uint8List bytes) async {
    if (bytes.isEmpty) throw const FormatException('Not a picture');
    return size;
  }

  @override
  Future<Uint8List> crop(Uint8List bytes, Rect square) async {
    _server.crops.add(square);
    return Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, square.width.round() % 256]);
  }
}
