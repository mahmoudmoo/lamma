import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/brand_mark.dart';

/// Shown while the app starts. The router leaves it as soon as `appStartupProvider` completes.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                Text(
                  l10n.brandWordmark,
                  style: const TextStyle(
                    fontFamily: 'IBMPlexSansArabic',
                    fontWeight: FontWeight.w700,
                    fontSize: 56,
                    height: 1.2,
                    color: LammaColors.felt,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.appTagline,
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
