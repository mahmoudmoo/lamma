import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// Presence dot colours from the prototype: green online, gold in a lobby or a match.
abstract final class PresenceColors {
  static const online = Color(0xFF1E9E5A);
  static const Color busy = LammaColors.gold;

  static Color? of(PresenceStatus status) => switch (status) {
    PresenceStatus.online => online,
    PresenceStatus.inRoom || PresenceStatus.inMatch => busy,
    PresenceStatus.offline => null,
  };
}

String presenceText(AppLocalizations l10n, PresenceStatus status) => switch (status) {
  PresenceStatus.online => l10n.presenceOnline,
  PresenceStatus.inRoom => l10n.presenceInRoom,
  PresenceStatus.inMatch => l10n.presenceInMatch,
  PresenceStatus.offline => l10n.presenceOffline,
};

/// The message for a failed friends action or load. Branches on the code, never on the message.
/// [error] is an [AppFailure] or an [AppErrorCode].
String friendsFailureText(AppLocalizations l10n, Object? error) {
  final code = switch (error) {
    AppFailure(:final code) => code,
    final AppErrorCode code => code,
    _ => AppErrorCode.unknown,
  };
  return switch (code) {
    AppErrorCode.network => l10n.errorNetwork,
    AppErrorCode.rateLimited => l10n.friendsErrorRateLimited,
    _ => l10n.errorGeneric,
  };
}

/// Wraps [text] in Unicode left-to-right isolate marks (LRI … PDI), for Latin handles shown inside
/// right-to-left copy.
String ltrIsolate(String text) => '\u2066$text\u2069';

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A rounded card with hairlines between its rows (prototype list style); white unless told otherwise.
class RowsCard extends StatelessWidget {
  const RowsCard({
    required this.children,
    this.color = LammaColors.surface,
    this.border = LammaColors.line,
    this.divider = const Color(0xFFEEE8DC),
    super.key,
  });

  final List<Widget> children;
  final Color color;
  final Color border;
  final Color divider;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: divider),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One player row: avatar, display name, `@username` (always left to right) and a trailing action.
class PlayerRow extends StatelessWidget {
  const PlayerRow({
    required this.user,
    this.subtitle,
    this.dotColor,
    this.trailing = const [],
    super.key,
  });

  final PublicUser user;

  /// Shown after the username (for example the friend's presence).
  final String? subtitle;
  final Color? dotColor;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final extra = subtitle;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Avatar(
            userId: user.id,
            name: user.displayName,
            imageUrl: user.avatarUrl,
            dotColor: dotColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      // Isolated left to right, so Arabic text keeps the @ in front of the name.
                      TextSpan(text: ltrIsolate('@${user.username}')),
                      if (extra != null) TextSpan(text: ' · $extra'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: LammaColors.muted),
                ),
              ],
            ),
          ),
          for (final widget in trailing) ...[const SizedBox(width: 8), widget],
        ],
      ),
    );
  }
}

/// A pill-shaped status label (prototype "Friends" / "Requested").
class StatusPill extends StatelessWidget {
  const StatusPill({required this.label, this.filled = false, super.key});

  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? const Color(0xFFE5F0EB) : null,
        border: filled ? null : Border.all(color: const Color(0xFFD8D1C2)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: filled ? LammaColors.felt : const Color(0xFF4E5652),
        ),
      ),
    );
  }
}

/// A button that runs an async action once at a time, shows a spinner meanwhile, and reports a
/// failure in a snack bar. [onDone] runs after success with the action's result.
class ActionButton<T> extends StatefulWidget {
  const ActionButton({
    required this.label,
    required this.action,
    this.onDone,
    this.icon,
    this.style = ActionButtonStyle.filled,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final Future<T> Function()? action;
  final void Function(BuildContext context, T result)? onDone;
  final IconData? icon;
  final ActionButtonStyle style;
  final String? semanticLabel;

  @override
  State<ActionButton<T>> createState() => _ActionButtonState<T>();
}

enum ActionButtonStyle { filled, text, iconOnly }

class _ActionButtonState<T> extends State<ActionButton<T>> {
  bool _busy = false;

  Future<void> _run() async {
    final action = widget.action;
    if (action == null) return;
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      widget.onDone?.call(context, result);
    } on AppFailure catch (failure) {
      if (mounted) showSnack(context, friendsFailureText(context.l10n, failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.action == null ? null : () => unawaited(_run());
    const spinner = SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    final icon = widget.icon;
    return switch (widget.style) {
      ActionButtonStyle.filled => FilledButton.icon(
        onPressed: onPressed,
        icon: _busy ? spinner : (icon == null ? null : Icon(icon, size: 16)),
        label: Text(
          widget.label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 40),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
          shape: const StadiumBorder(),
        ),
      ),
      ActionButtonStyle.text => TextButton(
        onPressed: onPressed,
        child: _busy ? spinner : Text(widget.label),
      ),
      ActionButtonStyle.iconOnly => IconButton(
        onPressed: onPressed,
        tooltip: widget.semanticLabel ?? widget.label,
        style: IconButton.styleFrom(
          side: const BorderSide(color: Color(0xFFD8D1C2)),
          backgroundColor: LammaColors.surface,
        ),
        icon: _busy ? spinner : Icon(icon ?? Icons.close, size: 18, color: LammaColors.muted),
      ),
    };
  }
}

/// The red count pill on the Requests tab and the Friends navigation item.
class CountBadge extends StatelessWidget {
  const CountBadge({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.requestsBadge(count),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 18),
        height: 18,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: LammaColors.redSuit,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// The number inside the navigation bar's badge, with the same screen-reader text as [CountBadge].
class CountBadgeLabel extends StatelessWidget {
  const CountBadgeLabel({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.requestsBadge(count),
    excludeSemantics: true,
    child: Text('$count'),
  );
}
