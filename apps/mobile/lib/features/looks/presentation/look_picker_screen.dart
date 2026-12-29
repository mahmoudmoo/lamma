import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/look_thumbnail.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';

/// Where the player picks how their own table looks: a small live table per look. A tap applies it
/// at once, also to a match in progress behind this page.
class LookPickerScreen extends ConsumerWidget {
  const LookPickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chosen = ref.watch(tableLookProvider);
    return Scaffold(
      appBar: AppBar(
        // Opened by its address there is nothing to go back to: go home instead.
        leading: BackButton(
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Text(l10n.lookTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 16),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      l10n.lookOnlyYou,
                      style: const TextStyle(fontSize: 14, color: LammaColors.muted),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 24),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisExtent: 256 + MediaQuery.textScalerOf(context).scale(24),
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                    ),
                    delegate: SliverChildListDelegate([
                      for (final look in TableLook.choices)
                        _LookCard(
                          look: look,
                          selected: look.id == chosen.id,
                          onTap: () => unawaited(ref.read(tableLookProvider.notifier).choose(look)),
                        ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LookCard extends StatelessWidget {
  const _LookCard({required this.look, required this.selected, required this.onTap});

  final TableLook look;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = look.name(context.l10n);
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      label: name,
      child: Material(
        color: LammaColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LammaRadii.card),
          side:
              selected
                  ? const BorderSide(color: LammaColors.felt, width: 2.5)
                  : const BorderSide(color: LammaColors.line),
        ),
        child: InkWell(
          key: ValueKey('look-${look.id}'),
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: TableLookScope(look: look, child: const LookThumbnail()),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (selected)
                        const Icon(
                          Icons.check_circle_rounded,
                          key: Key('look-selected'),
                          size: 20,
                          color: LammaColors.felt,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
