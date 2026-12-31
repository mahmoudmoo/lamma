import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/wallet/application/wallet_controller.dart';

/// `shared_preferences` key holding the id of the look the player picked.
const tableLookPreferenceKey = 'table.look';

/// The look of this player's own table. Which one is picked belongs to the device: nothing about
/// it is sent to the server, so it never changes what the others see. Since Dec 31 most looks are
/// bought with coins: a look the player's wallet says they don't own shows as the classic felt.
class TableLookController extends Notifier<TableLook> {
  @override
  TableLook build() {
    final picked = TableLook.byId(
      ref.watch(sharedPreferencesProvider).getString(tableLookPreferenceKey),
    );
    final wallet = ref.watch(walletProvider).valueOrNull;
    if (wallet != null && !wallet.owns(picked.id)) return TableLook.classicFelt;
    return picked;
  }

  /// Shows [look] at once and remembers it.
  Future<void> choose(TableLook look) async {
    state = look;
    await ref.read(sharedPreferencesProvider).setString(tableLookPreferenceKey, look.id);
  }
}

final tableLookProvider = NotifierProvider<TableLookController, TableLook>(TableLookController.new);
