import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/stickers/data/stickers_api.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

/// The player's stickers (LAM-65): loaded when the sticker sheet opens, and kept up to date as
/// they add, save or delete one. Failures throw `AppFailure` with the server's code.
class StickersController extends AutoDisposeAsyncNotifier<StickerList> {
  @override
  Future<StickerList> build() => ref.read(stickersApiProvider).list();

  /// Adds a picture to my stickers (newest first).
  Future<Sticker> upload(Uint8List bytes) =>
      _addMine(() => ref.read(stickersApiProvider).upload(bytes));

  /// Copies a sticker seen in the chat into mine.
  Future<Sticker> save(String stickerId) =>
      _addMine(() => ref.read(stickersApiProvider).save(stickerId));

  /// Deletes one of mine.
  Future<void> remove(String stickerId) async {
    await ref.read(stickersApiProvider).remove(stickerId);
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(mine: [...current.mine.where((sticker) => sticker.id != stickerId)]),
    );
  }

  Future<Sticker> _addMine(Future<Sticker> Function() request) async {
    // Keep the list alive while the request runs, even if the sheet closes.
    final link = ref.keepAlive();
    try {
      final sticker = await request();
      final current = state.valueOrNull;
      if (current != null) {
        state = AsyncData(current.copyWith(mine: [sticker, ...current.mine]));
      }
      return sticker;
    } finally {
      link.close();
    }
  }
}

final AutoDisposeAsyncNotifierProvider<StickersController, StickerList> stickersControllerProvider =
    AsyncNotifierProvider.autoDispose<StickersController, StickerList>(StickersController.new);

/// Stickers this player sent lately, newest first, for as long as the app runs. The sheet shows
/// them first in each tab.
class RecentStickers extends Notifier<List<String>> {
  /// How many the list remembers.
  static const size = 12;

  @override
  List<String> build() => const [];

  void used(String stickerId) {
    state = [stickerId, ...state.where((id) => id != stickerId)].take(size).toList();
  }

  /// [stickers] with the recently used ones first, the rest in their own order.
  List<Sticker> order(List<Sticker> stickers) {
    final rank = {for (final (i, id) in state.indexed) id: i};
    final recent =
        stickers.where((s) => rank.containsKey(s.id)).toList()
          ..sort((a, b) => rank[a.id]!.compareTo(rank[b.id]!));
    return [...recent, ...stickers.where((s) => !rank.containsKey(s.id))];
  }
}

final NotifierProvider<RecentStickers, List<String>> recentStickersProvider =
    NotifierProvider<RecentStickers, List<String>>(RecentStickers.new);
