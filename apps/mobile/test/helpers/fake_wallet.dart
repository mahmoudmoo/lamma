import 'package:dio/dio.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/wallet/data/wallet_api.dart';
import 'package:lamma/features/wallet/domain/wallet.dart';

/// Players' rating, coins and looks (Dec 31), in memory. By default every player owns every look,
/// as before the shop, so tests about looks pick any of them; a shop test sets [owned] and [coins].
class FakeWalletServer {
  FakeWalletServer({required this.me});

  final String Function() me;
  final rating = <String, int>{};
  final coins = <String, int>{};

  /// Looks bought, per player; a player missing here owns them all.
  final owned = <String, Set<String>>{};

  /// The next call fails with this, then it is cleared.
  AppErrorCode? failNext;

  late final api = _FakeWalletApi(this);

  static const _allLooks = {
    'coffee-shop',
    'ramadan-night',
    'khayameya',
    'blue-zellige',
    'nile-night',
    'royal-palace',
    'neon',
    'football-stadium',
    'space',
  };

  Wallet walletOf(String userId) => Wallet(
    rating: rating[userId] ?? 0,
    coins: coins[userId] ?? 0,
    looks: {'classic-felt', ...owned[userId] ?? _allLooks},
  );

  void _maybeFail() {
    final code = failNext;
    if (code == null) return;
    failNext = null;
    throw AppFailure(code: code, message: code.name);
  }
}

class _FakeWalletApi extends WalletApi {
  _FakeWalletApi(this._server) : super(ApiClient(Dio()));

  final FakeWalletServer _server;

  @override
  Future<Wallet> wallet() async {
    _server._maybeFail();
    return _server.walletOf(_server.me());
  }

  @override
  Future<Wallet> buyLook(String lookId) async {
    _server._maybeFail();
    final me = _server.me();
    final price = lookPrice(lookId);
    if (price == null) {
      throw const AppFailure(code: AppErrorCode.notFound, message: 'not for sale');
    }
    final mine = _server.owned.putIfAbsent(me, () => {});
    if (!mine.contains(lookId)) {
      final coins = _server.coins[me] ?? 0;
      if (coins < price) {
        throw const AppFailure(code: AppErrorCode.notEnoughCoins, message: 'not enough');
      }
      _server.coins[me] = coins - price;
      mine.add(lookId);
    }
    return _server.walletOf(me);
  }
}
