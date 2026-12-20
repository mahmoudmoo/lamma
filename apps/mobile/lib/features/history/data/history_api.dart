import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/history/domain/history_models.dart';

/// The player's matches (LAM-62): finished ones page by page, and any one round by round.
class HistoryApi {
  HistoryApi(this._client);

  final ApiClient _client;

  /// How many matches a page holds (`MATCH_HISTORY_PAGE_SIZE`).
  static const pageSize = 20;

  /// The caller's finished matches, newest first; [cursor] is the previous page's `nextCursor`.
  Future<HistoryPage> page({String? cursor}) => _client.get(
    '/matches',
    query: {'mine': '1', 'limit': pageSize, if (cursor != null) 'cursor': cursor},
    decode: HistoryPage.fromJson,
  );

  /// One match the caller plays or played, live or finished. 404 for anyone else.
  Future<MatchDetail> match(String matchId) =>
      _client.get('/matches/${Uri.encodeComponent(matchId)}', decode: MatchDetail.fromJson);
}

final historyApiProvider = Provider<HistoryApi>((ref) => HistoryApi(ref.watch(apiClientProvider)));
