import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/history/data/history_api.dart';
import 'package:lamma/features/history/domain/history_models.dart';

/// The history list as loaded so far.
@immutable
class HistoryList {
  const HistoryList(
    this.items,
    this.nextCursor, {
    this.loadingMore = false,
    this.moreFailed = false,
  });

  final List<MatchSummary> items;

  /// Where the next page starts; null once everything is loaded.
  final String? nextCursor;
  final bool loadingMore;

  /// The last "load more" failed; the list offers to try again.
  final bool moreFailed;

  bool get hasMore => nextCursor != null;
}

/// The player's finished matches, newest first, a page at a time.
class HistoryController extends AutoDisposeAsyncNotifier<HistoryList> {
  @override
  Future<HistoryList> build() async {
    final page = await ref.read(historyApiProvider).page();
    return HistoryList(page.items, page.nextCursor);
  }

  /// Appends the next page; a failure keeps what is shown and marks it for a retry.
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(HistoryList(current.items, current.nextCursor, loadingMore: true));
    try {
      final page = await ref.read(historyApiProvider).page(cursor: current.nextCursor);
      state = AsyncData(HistoryList([...current.items, ...page.items], page.nextCursor));
    } on Object {
      state = AsyncData(HistoryList(current.items, current.nextCursor, moreFailed: true));
    }
  }
}

final AutoDisposeAsyncNotifierProvider<HistoryController, HistoryList> historyControllerProvider =
    AsyncNotifierProvider.autoDispose<HistoryController, HistoryList>(HistoryController.new);

/// One past match, round by round.
final AutoDisposeFutureProviderFamily<MatchDetail, String> matchDetailProvider = FutureProvider
    .autoDispose
    .family<MatchDetail, String>((ref, matchId) => ref.read(historyApiProvider).match(matchId));
