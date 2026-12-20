import 'package:flutter/foundation.dart';

/// Most custom stickers one player may own (`STICKER_QUOTA`).
const stickerQuota = 50;

/// Largest upload the API takes (`STICKER_MAX_BYTES`, 2 MB).
const int stickerMaxBytes = 2 * 1024 * 1024;

/// A sticker (LAM-65): one of the built-in pack "قفشات لمّة", shipped in the app ([key], no
/// [url]), or a player's own picture ([url] to its WebP, [ownerId]).
@immutable
class Sticker {
  const Sticker({required this.id, this.key, this.url, this.animated = false, this.ownerId});

  factory Sticker.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Sticker(
      id: map['id'] as String,
      key: map['key'] as String?,
      url: map['url'] as String?,
      animated: map['animated'] as bool? ?? false,
      ownerId: map['ownerId'] as String?,
    );
  }

  final String id;

  /// A built-in sticker's artwork in `assets/stickers/<key>.webp`.
  final String? key;

  /// An uploaded sticker's picture.
  final String? url;

  /// An animated WebP (from an animated GIF).
  final bool animated;

  /// Who owns it; null for the built-in pack.
  final String? ownerId;

  bool get builtIn => key != null;

  /// The bundled artwork of a built-in sticker.
  String? get asset => key == null ? null : 'assets/stickers/$key.webp';

  @override
  bool operator ==(Object other) =>
      other is Sticker &&
      other.id == id &&
      other.key == key &&
      other.url == url &&
      other.animated == animated &&
      other.ownerId == ownerId;

  @override
  int get hashCode => Object.hash(id, key, url, animated, ownerId);
}

/// `GET /stickers`: the built-in pack in its order, then mine and my friends', newest first.
@immutable
class StickerList {
  const StickerList({this.builtIn = const [], this.mine = const [], this.friends = const []});

  factory StickerList.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    List<Sticker> list(String key) => [
      for (final sticker in map[key]! as List<Object?>) Sticker.fromJson(sticker),
    ];
    return StickerList(builtIn: list('builtIn'), mine: list('mine'), friends: list('friends'));
  }

  final List<Sticker> builtIn;
  final List<Sticker> mine;
  final List<Sticker> friends;

  StickerList copyWith({List<Sticker>? mine}) =>
      StickerList(builtIn: builtIn, mine: mine ?? this.mine, friends: friends);

  /// Every sticker the player can send, by id.
  Map<String, Sticker> get byId => {
    for (final sticker in [...builtIn, ...mine, ...friends]) sticker.id: sticker,
  };
}
