import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/language_switch.dart';

/// Reads one string from the copy, so placeholders follow the current language.
typedef L10nText = String Function(AppLocalizations l10n);

/// A link from a placeholder screen to another route, so every route is reachable by hand.
class PlaceholderLink {
  const PlaceholderLink(this.label, this.location);

  final L10nText label;
  final String location;
}

/// Stand-in for a screen whose feature issue has not landed yet. Uses the real theme, app bar
/// (back arrow mirrors in Arabic) and language switch, so routing and RTL can be checked now.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({required this.title, this.links = const [], super.key});

  final L10nText title;
  final List<PlaceholderLink> links;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title(l10n)), actions: const [LanguageSwitch()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 28),
          children: [
            Text(
              l10n.comingSoon,
              style: textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            for (final link in links) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => context.push(link.location),
                child: Text(link.label(l10n)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
