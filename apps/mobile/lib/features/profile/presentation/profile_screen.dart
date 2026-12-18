import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/language_switch.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

/// Placeholder profile until LAM-50: who is signed in, and the sign-out button.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(sessionControllerProvider).user;
    final name = user?.username ?? user?.displayName ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(l10n.screenProfile), actions: const [LanguageSwitch()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 28),
          children: [
            Text(l10n.profileSignedInAs(name), key: const Key('profile-signed-in-as')),
            const SizedBox(height: 16),
            Text(
              l10n.comingSoon,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              key: const Key('sign-out-button'),
              onPressed: () => ref.read(sessionControllerProvider.notifier).signOut(),
              child: Text(l10n.profileSignOut),
            ),
          ],
        ),
      ),
    );
  }
}
