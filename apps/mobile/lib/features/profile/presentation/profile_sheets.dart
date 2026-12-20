import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/onboarding_controller.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';
import 'package:lamma/features/auth/presentation/failure_text.dart';
import 'package:lamma/features/auth/presentation/onboarding_screen.dart';

/// What the player picked in the photo sheet.
enum PhotoChoice { camera, gallery, remove }

/// Camera, gallery and (when there is a picture) remove.
class PhotoSourceSheet extends StatelessWidget {
  const PhotoSourceSheet({required this.canRemove, super.key});

  final bool canRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('photo-camera'),
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(l10n.profilePhotoCamera),
            onTap: () => Navigator.pop(context, PhotoChoice.camera),
          ),
          ListTile(
            key: const Key('photo-gallery'),
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(l10n.profilePhotoGallery),
            onTap: () => Navigator.pop(context, PhotoChoice.gallery),
          ),
          if (canRemove)
            ListTile(
              key: const Key('photo-remove'),
              leading: const Icon(Icons.delete_outline, color: LammaColors.redSuit),
              title: Text(
                l10n.profilePhotoRemove,
                style: const TextStyle(color: LammaColors.redSuit),
              ),
              onTap: () => Navigator.pop(context, PhotoChoice.remove),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Shows the picked photo with the square the API keeps (its centre), cut to the circle every
/// screen draws. Answers true to upload it.
class PhotoPreviewDialog extends StatelessWidget {
  const PhotoPreviewDialog({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.profilePhotoPreviewTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: Image.memory(
              bytes,
              key: const Key('photo-preview'),
              width: 180,
              height: 180,
              fit: BoxFit.cover,
              errorBuilder:
                  (context, error, stackTrace) => const SizedBox.square(
                    dimension: 180,
                    child: ColoredBox(color: LammaColors.line),
                  ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.profilePhotoPreviewNote,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: LammaColors.muted),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('photo-use'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.profilePhotoUse),
        ),
      ],
    );
  }
}

/// Edits the display name. Answers true once saved.
class EditNameDialog extends ConsumerStatefulWidget {
  const EditNameDialog({required this.initial, super.key});

  final String initial;

  @override
  ConsumerState<EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends ConsumerState<EditNameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  bool _saving = false;
  AppErrorCode? _error;
  bool _empty = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _empty = true);
      return;
    }
    final user = ref.read(sessionControllerProvider).user;
    final username = user?.username;
    if (username == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .saveProfile(username: username, displayName: name);
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (failure) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = failure.code;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _error;
    return AlertDialog(
      title: Text(l10n.profileEditName),
      content: TextField(
        key: const Key('edit-name-field'),
        controller: _name,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(
          labelText: l10n.displayNameLabel,
          errorText:
              _empty
                  ? l10n.displayNameRequired
                  : error == null
                  ? null
                  : authFailureText(l10n, error),
        ),
        onChanged: (_) {
          if (_empty || _error != null) {
            setState(() {
              _empty = false;
              _error = null;
            });
          }
        },
        onSubmitted: (_) => unawaited(_save()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('edit-name-save'),
          onPressed: _saving ? null : () => unawaited(_save()),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Changes the username with the onboarding's live check. Answers true once saved. The API
/// enforces the 30-day rule and answers 429 `USERNAME_COOLDOWN`, shown under the field.
class UsernameSheet extends ConsumerStatefulWidget {
  const UsernameSheet({super.key});

  @override
  ConsumerState<UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends ConsumerState<UsernameSheet> {
  late final TextEditingController _username;
  late final String _current;

  @override
  void initState() {
    super.initState();
    _current = ref.read(sessionControllerProvider).user?.username ?? '';
    _username = TextEditingController(text: _current);
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final controller = ref.read(usernameChangeControllerProvider.notifier);
    await controller.submit();
    if (!mounted) return;
    final state = ref.read(usernameChangeControllerProvider);
    if (state.error == null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(usernameChangeControllerProvider);
    final controller = ref.read(usernameChangeControllerProvider.notifier);
    final (statusText, statusColor) = usernameStatusLine(l10n, state.status, LammaColors.muted);
    final error = state.error;
    final changed = UsernameRules.normalize(state.username) != _current;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.profileUsernameTitle,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              key: const Key('change-username-field'),
              controller: _username,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                prefixText: '@',
                suffixIcon: usernameStatusIcon(l10n, state.status),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: usernameBorderColor(state.status)),
                ),
              ),
              onChanged: controller.setUsername,
            ),
          ),
          const SizedBox(height: 8),
          if (statusText != null && changed)
            Text(
              statusText,
              key: const Key('change-username-status'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: statusColor),
            ),
          if (error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                authFailureText(l10n, error),
                key: const Key('change-username-error'),
                style: const TextStyle(fontSize: 13, color: LammaColors.redSuit),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            l10n.profileUsernameNote,
            style: const TextStyle(fontSize: 13, color: LammaColors.muted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('change-username-save'),
            onPressed: changed && state.canSubmit ? () => unawaited(_save()) : null,
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );
  }
}
