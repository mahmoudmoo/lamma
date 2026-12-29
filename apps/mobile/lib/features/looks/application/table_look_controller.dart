import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/looks/domain/table_look.dart';

/// `shared_preferences` key holding the id of the look the player picked.
const tableLookPreferenceKey = 'table.look';

/// The look of this player's own table. It belongs to the device: nothing about it is sent to the
/// server, so it never changes what the others see.
class TableLookController extends Notifier<TableLook> {
  @override
  TableLook build() =>
      ref.watch(newLookEnabledProvider)
          ? TableLook.byId(ref.watch(sharedPreferencesProvider).getString(tableLookPreferenceKey))
          : TableLook.original;

  /// Shows [look] at once and remembers it.
  Future<void> choose(TableLook look) async {
    state = look;
    await ref.read(sharedPreferencesProvider).setString(tableLookPreferenceKey, look.id);
  }
}

final tableLookProvider = NotifierProvider<TableLookController, TableLook>(TableLookController.new);
