import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/brand_mark.dart';

/// Shown while the app starts. The router leaves it as soon as `appStartupProvider` completes.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandMark(wordmark: l10n.brandWordmark),
                const SizedBox(height: 8),
                BrandWordmark(l10n.brandWordmark),
                const SizedBox(height: 6),
                Text(
                  appTagline(l10n, tarneeb: ref.watch(tarneebEnabledProvider)),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 32),
                CircularProgressIndicator(semanticsLabel: l10n.loadingLabel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
