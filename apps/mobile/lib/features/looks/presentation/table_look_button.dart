import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';

/// Opens the looks from the table. The match goes on behind the page.
class TableLookButton extends ConsumerWidget {
  const TableLookButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(newLookEnabledProvider)) return const SizedBox.shrink();
    return IconButton(
      key: const Key('table-look'),
      tooltip: context.l10n.lookTitle,
      onPressed: () => unawaited(context.push(AppRoutes.tableLook)),
      style: IconButton.styleFrom(
        backgroundColor: TableLookScope.of(context).box,
        fixedSize: const Size(44, 44),
      ),
      color: Colors.white,
      icon: const Icon(Icons.palette_outlined, size: 20),
    );
  }
}
