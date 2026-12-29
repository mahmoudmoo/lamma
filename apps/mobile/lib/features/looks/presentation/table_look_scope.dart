import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/table_look.dart';

/// Gives a table's widgets the look to draw themselves in. A scope rather than the provider, so the
/// picker can show several looks side by side.
class TableLookScope extends InheritedWidget {
  const TableLookScope({required this.look, required super.child, super.key});

  final TableLook look;

  /// The look around [context]. Outside a table there is none, and the default look applies.
  static TableLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TableLookScope>()?.look ?? TableLook.classicFelt;

  @override
  bool updateShouldNotify(TableLookScope old) => old.look != look;
}
