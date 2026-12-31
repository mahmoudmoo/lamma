import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/wallet/domain/wallet.dart';

/// The player's rating, coins and looks, and the shop that sells looks for coins (Dec 31).
class WalletApi {
  WalletApi(this._client);

  final ApiClient _client;

  Future<Wallet> wallet() => _client.get('/me/wallet', decode: Wallet.fromJson);

  /// Buys a look; 409 `NOT_ENOUGH_COINS` when the coins don't cover its price.
  Future<Wallet> buyLook(String lookId) =>
      _client.post('/shop/looks/${Uri.encodeComponent(lookId)}', decode: Wallet.fromJson);
}

final walletApiProvider = Provider<WalletApi>((ref) => WalletApi(ref.watch(apiClientProvider)));
