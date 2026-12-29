import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/profile/application/avatar_controller.dart';
import 'package:lamma/features/profile/data/avatar_picker.dart';
import 'package:lamma/features/profile/presentation/profile_sheets.dart';
import 'package:lamma/features/rooms/presentation/game_picker.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';

/// The player's own profile (prototype `Profile`): picture, name and username, the rows that edit
/// them, the language and sign-out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final user = ref.watch(sessionControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final username = user.username;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 28),
          children: [
            Text(
              l10n.screenProfile,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            Center(child: _ProfilePicture(user: user)),
            const SizedBox(height: 12),
            Text(
              user.displayName,
              key: const Key('profile-name'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            if (username != null) ...[
              const SizedBox(height: 2),
              Text(
                ltrIsolate(l10n.profileUsername(username)),
                key: const Key('profile-username'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: LammaColors.muted),
              ),
            ],
            const SizedBox(height: 22),
            RowsCard(
              children: [
                _ProfileRow(
                  key: const Key('profile-edit-name'),
                  label: l10n.profileEditName,
                  onTap: () => unawaited(_editName(context, user)),
                ),
                _ProfileRow(
                  key: const Key('profile-change-username'),
                  label: l10n.profileUsernameRow,
                  value: l10n.profileUsernameChange,
                  onTap: () => unawaited(_changeUsername(context)),
                ),
                _ProfileRow(
                  key: const Key('profile-history'),
                  label: l10n.profileHistory,
                  onTap: () => unawaited(context.push(AppRoutes.history)),
                ),
                _ProfileRow(
                  key: const Key('profile-house-rules'),
                  label: l10n.profileHouseRules,
                  onTap: () => unawaited(_houseRules(context)),
                ),
                if (ref.watch(newLookEnabledProvider))
                  _ProfileRow(
                    key: const Key('profile-table-look'),
                    label: l10n.lookTitle,
                    value: ref.watch(tableLookProvider).name(l10n),
                    onTap: () => unawaited(context.push(AppRoutes.tableLook)),
                  ),
                _ProfileRow(
                  key: const Key('profile-language'),
                  label: l10n.profileLanguage,
                  value: l10n.profileLanguageValue,
                  onTap: () => ref.read(localeControllerProvider.notifier).toggle(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                key: const Key('sign-out-button'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFA12A22),
                  side: const BorderSide(color: Color(0xFFE3C3BE)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LammaRadii.control),
                  ),
                ),
                onPressed: () => ref.read(sessionControllerProvider.notifier).signOut(),
                child: Text(l10n.profileSignOut),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The defaults are kept per game, so with more than one the player says which first.
  static Future<void> _houseRules(BuildContext context) async {
    final game = await showGamePicker(context, title: context.l10n.profileHouseRules);
    if (game == null || !context.mounted) return;
    await showDefaultRulesSheet(context, game: game);
  }

  static Future<void> _editName(BuildContext context, Me user) async {
    final l10n = context.l10n;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EditNameDialog(initial: user.displayName),
    );
    if ((saved ?? false) && context.mounted) showSnack(context, l10n.profileNameSaved);
  }

  static Future<void> _changeUsername(BuildContext context) async {
    final l10n = context.l10n;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const UsernameSheet(),
    );
    if ((saved ?? false) && context.mounted) showSnack(context, l10n.profileUsernameSaved);
  }
}

/// The big picture with its camera button, and the upload progress or error under it.
class _ProfilePicture extends ConsumerWidget {
  const _ProfilePicture({required this.user});

  final Me user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(avatarControllerProvider);
    final progress = state.progress;
    final error = state.error;
    return Column(
      children: [
        SizedBox.square(
          dimension: 116,
          child: Stack(
            children: [
              Avatar(
                key: const Key('profile-avatar'),
                userId: user.id,
                name: user.displayName,
                imageUrl: user.avatarUrl,
                size: 116,
              ),
              PositionedDirectional(
                start: 0,
                bottom: 0,
                child: Material(
                  color: LammaColors.felt,
                  shape: const CircleBorder(side: BorderSide(color: LammaColors.ground, width: 3)),
                  child: IconButton(
                    key: const Key('profile-change-photo'),
                    tooltip: l10n.profileChangePhoto,
                    onPressed: state.busy ? null : () => unawaited(_changePhoto(context, ref)),
                    icon: const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (state.busy) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: 160,
            child: LinearProgressIndicator(
              key: const Key('profile-photo-progress'),
              value: progress,
              color: LammaColors.felt,
              backgroundColor: LammaColors.line,
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: 4),
            Text(
              l10n.profilePhotoUploading((progress * 100).round()),
              style: const TextStyle(fontSize: 13, color: LammaColors.muted),
            ),
          ],
        ] else if (error != null) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              avatarFailureText(l10n, error),
              key: const Key('profile-photo-error'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: LammaColors.redSuit),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _changePhoto(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<PhotoChoice>(
      context: context,
      showDragHandle: true,
      builder: (_) => PhotoSourceSheet(canRemove: user.avatarUrl != null),
    );
    if (choice == null || !context.mounted) return;
    final controller = ref.read(avatarControllerProvider.notifier);
    if (choice == PhotoChoice.remove) {
      if (await controller.remove() && context.mounted) {
        showSnack(context, l10n.profilePhotoRemoved);
      }
      return;
    }
    final source = choice == PhotoChoice.camera ? AvatarSource.camera : AvatarSource.gallery;
    final bytes = await ref.read(avatarPickerProvider).pick(source);
    if (bytes == null || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => PhotoPreviewDialog(bytes: bytes),
    );
    if (!(confirmed ?? false) || !context.mounted) return;
    if (await controller.upload(bytes) && context.mounted) {
      showSnack(context, l10n.profilePhotoUpdated);
    }
  }
}

/// Why an upload or removal failed, in the player's words.
String avatarFailureText(AppLocalizations l10n, AppErrorCode code) => switch (code) {
  AppErrorCode.payloadTooLarge => l10n.profilePhotoTooLarge,
  AppErrorCode.unsupportedMediaType => l10n.profilePhotoUnsupported,
  AppErrorCode.rateLimited => l10n.profilePhotoRateLimited,
  AppErrorCode.network => l10n.errorNetwork,
  _ => l10n.errorGeneric,
};

/// A 56 px row of the profile card: a label, an optional muted value and a chevron.
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.onTap, this.value, super.key});

  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trailing = value;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
              if (trailing != null)
                Text(trailing, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 20, color: LammaColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
