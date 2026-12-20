import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// Asks for a room code. Returns the normalized code, or null when cancelled.
Future<String?> showJoinCodeDialog(BuildContext context) =>
    showDialog<String>(context: context, builder: (context) => const JoinCodeDialog());

class JoinCodeDialog extends StatefulWidget {
  const JoinCodeDialog({super.key});

  @override
  State<JoinCodeDialog> createState() => _JoinCodeDialogState();
}

class _JoinCodeDialogState extends State<JoinCodeDialog> {
  final _controller = TextEditingController();
  bool _showError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = normalizeRoomCode(_controller.text);
    if (code == null) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.joinCodeTitle),
      content: TextField(
        key: const Key('join-code-field'),
        controller: _controller,
        autofocus: true,
        // Codes are Latin letters and digits, so the field reads left to right in Arabic too.
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: roomCodeLength,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
          TextInputFormatter.withFunction(
            (oldValue, newValue) => newValue.copyWith(text: newValue.text.toUpperCase()),
          ),
        ],
        style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          hintText: l10n.joinCodeHint,
          hintStyle: const TextStyle(fontSize: 14, letterSpacing: 0, fontWeight: FontWeight.w400),
          errorText: _showError ? l10n.joinCodeInvalid : null,
          counterText: '',
        ),
        onChanged: (_) {
          if (_showError) setState(() => _showError = false);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('join-code-submit'),
          onPressed: _submit,
          child: Text(l10n.homeInviteAccept),
        ),
      ],
    );
  }
}
