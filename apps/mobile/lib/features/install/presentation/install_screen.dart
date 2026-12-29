import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/brand_mark.dart';
import 'package:lamma/core/widgets/language_switch.dart';
import 'package:lamma/features/install/data/install_links.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// `/install` (LAM-66): what Lamma is, the APK download, a QR code for scanning it from a
/// computer, and how to allow an install from outside the Play Store. Open to everyone, signed in
/// or not.
class InstallScreen extends ConsumerWidget {
  const InstallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final steps = [l10n.installStep1, l10n.installStep2, l10n.installStep3, l10n.installStep4];

    Future<void> download() async {
      final opened = await ref.read(linkOpenerProvider)(InstallLinks.apk);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.installOpenFailed(InstallLinks.apk.toString()))),
        );
      }
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 28),
              children: [
                const Align(alignment: AlignmentDirectional.centerEnd, child: LanguageSwitch()),
                const SizedBox(height: 16),
                Center(child: BrandMark(wordmark: l10n.brandWordmark)),
                const SizedBox(height: 8),
                Center(child: BrandWordmark(l10n.brandWordmark)),
                const SizedBox(height: 6),
                Text(
                  appTagline(l10n, tarneeb: ref.watch(tarneebEnabledProvider)),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: muted, height: 1.6),
                ),
                const SizedBox(height: 28),
                Text(
                  l10n.installTitle,
                  key: const Key('install-title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('install-download'),
                  onPressed: download,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(l10n.installDownload),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.installAndroidOnly,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: LammaColors.surface,
                      borderRadius: BorderRadius.circular(LammaRadii.card),
                      border: Border.all(color: LammaColors.line),
                    ),
                    child: QrImageView(
                      key: const Key('install-qr'),
                      data: InstallLinks.apk.toString(),
                      size: 168,
                      semanticsLabel: l10n.installScan,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: LammaColors.feltDark,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: LammaColors.feltDark,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.installScan,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 28),
                Text(
                  l10n.installStepsTitle,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                for (final (index, step) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: LammaColors.felt,
                          child: Text(
                            l10n.installStepNumber(index + 1),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            step,
                            key: Key('install-step-${index + 1}'),
                            style: const TextStyle(height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Text(l10n.installPermissions, style: TextStyle(color: muted, height: 1.5)),
                const SizedBox(height: 24),
                OutlinedButton(
                  key: const Key('install-play-web'),
                  onPressed: () => context.go(AppRoutes.signIn),
                  child: Text(l10n.installPlayWeb),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
