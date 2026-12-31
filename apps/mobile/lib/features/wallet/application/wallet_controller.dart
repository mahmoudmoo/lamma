import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/wallet/data/wallet_api.dart';
import 'package:lamma/features/wallet/domain/wallet.dart';

/// The signed-in player's wallet; null while signed out or when it could not be read. Read again
/// after a match ends and whenever Home shows.
class WalletController extends AsyncNotifier<Wallet?> {
  @override
  Future<Wallet?> build() async {
    final user = ref.watch(sessionControllerProvider.select((session) => session.user?.id));
    if (user == null) return null;
    try {
      return await ref.read(walletApiProvider).wallet();
    } on Object {
      return null;
    }
  }

  /// Reads the wallet again, keeping the last one on screen meanwhile.
  Future<void> refresh() async {
    try {
      state = AsyncData(await ref.read(walletApiProvider).wallet());
    } on Object {
      // Keep what is shown.
    }
  }

  /// Buys a look with coins; throws the server's failure (`NOT_ENOUGH_COINS`, offline, ...).
  Future<void> buyLook(String lookId) async {
    state = AsyncData(await ref.read(walletApiProvider).buyLook(lookId));
  }
}

final walletProvider = AsyncNotifierProvider<WalletController, Wallet?>(WalletController.new);
