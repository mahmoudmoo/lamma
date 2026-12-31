import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/look_thumbnail.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/wallet/application/wallet_controller.dart';
import 'package:lamma/features/wallet/domain/wallet.dart';

/// Where the player picks how their own table looks: a small live table per look. A tap applies it
/// at once, also to a match in progress behind this page. Since Dec 31 it is also the shop: a look
/// the player doesn't own shows its price in coins, and a tap offers to buy it.
class LookPickerScreen extends ConsumerWidget {
  const LookPickerScreen({super.key});

  static Future<void> _tap(BuildContext context, WidgetRef ref, TableLook look) async {
    final wallet = ref.read(walletProvider).valueOrNull;
    final price = lookPrice(look.id);
    if (wallet == null || price == null || wallet.owns(look.id)) {
      await ref.read(tableLookProvider.notifier).choose(look);
      return;
    }
    final l10n = context.l10n;
    final name = look.name(l10n);
    final enough = wallet.coins >= price;
    final buy = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.lookBuyTitle(name)),
            content: Text(
              enough
                  ? l10n.lookBuyBody(price, wallet.coins)
                  : l10n.lookNeedCoins(price - wallet.coins),
              key: const Key('look-buy-text'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              if (enough)
                FilledButton(
                  key: const Key('look-buy'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(l10n.lookBuy),
                ),
            ],
          ),
    );
    if (buy != true || !context.mounted) return;
    try {
      await ref.read(walletProvider.notifier).buyLook(look.id);
      await ref.read(tableLookProvider.notifier).choose(look);
    } on AppFailure catch (failure) {
      if (!context.mounted) return;
      showSnack(context, switch (failure.code) {
        AppErrorCode.notEnoughCoins => l10n.errorNotEnoughCoins,
        AppErrorCode.network => l10n.errorNetwork,
        _ => l10n.errorGeneric,
      });
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chosen = ref.watch(tableLookProvider);
    final wallet = ref.watch(walletProvider).valueOrNull;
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (wallet != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              l10n.lookYourCoins(wallet.coins),
                              key: const Key('look-coins'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ),
                        Text(
                          l10n.lookOnlyYou,
                          style: const TextStyle(fontSize: 14, color: LammaColors.muted),
                        ),
                      ],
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
                          price: wallet == null || wallet.owns(look.id) ? null : lookPrice(look.id),
                          onTap: () => unawaited(_tap(context, ref, look)),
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
  const _LookCard({
    required this.look,
    required this.selected,
    required this.price,
    required this.onTap,
  });

  final TableLook look;
  final bool selected;

  /// What it costs in coins; null when the player may use it.
  final int? price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = look.name(context.l10n);
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      label: price == null ? name : '$name, ${context.l10n.lookPrice(price!)}',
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
                      if (price case final price?)
                        Row(
                          key: ValueKey('look-price-${look.id}'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_rounded, size: 16, color: LammaColors.muted),
                            const SizedBox(width: 2),
                            Text(
                              context.l10n.lookPrice(price),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                          ],
                        )
                      else if (selected)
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
