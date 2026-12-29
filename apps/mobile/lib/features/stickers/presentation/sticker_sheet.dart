import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/chat/application/chat_controller.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/stickers/application/stickers_controller.dart';
import 'package:lamma/features/stickers/data/sticker_cropper.dart';
import 'package:lamma/features/stickers/data/sticker_picker.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';
import 'package:lamma/features/stickers/presentation/sticker_crop_screen.dart';
import 'package:lamma/features/stickers/presentation/sticker_image.dart';

/// The message for a failed sticker action. Branches on the code, never on the message.
String stickerFailureText(AppLocalizations l10n, Object? error) {
  final code = error is AppFailure ? error.code : AppErrorCode.unknown;
  return switch (code) {
    AppErrorCode.rateLimited => l10n.stickersRateLimited,
    AppErrorCode.stickerQuotaExceeded => l10n.stickersQuota(stickerQuota),
    AppErrorCode.payloadTooLarge => l10n.stickersTooLarge,
    AppErrorCode.unsupportedMediaType => l10n.stickersUnsupported,
    AppErrorCode.network => l10n.errorNetwork,
    _ => l10n.errorGeneric,
  };
}

/// Opens the sticker grid (`m-table-stickers`) for [roomId]: tap a sticker to send it.
Future<void> showStickerSheet(BuildContext context, {required String roomId}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LammaColors.ground,
      builder: (_) => StickerSheet(roomId: roomId),
    );

/// The sticker button, on the table and in the chat.
class StickerButton extends StatelessWidget {
  const StickerButton({required this.roomId, this.onDark = true, super.key});

  final String roomId;

  /// Felt colours on the table; ink in the chat.
  final bool onDark;

  @override
  Widget build(BuildContext context) => IconButton(
    key: Key(onDark ? 'sticker-open' : 'chat-stickers'),
    tooltip: context.l10n.stickersOpen,
    onPressed: () => unawaited(showStickerSheet(context, roomId: roomId)),
    style:
        onDark
            ? IconButton.styleFrom(
              backgroundColor: TableLookScope.of(context).box,
              fixedSize: const Size(44, 44),
            )
            : null,
    color: onDark ? Colors.white : LammaColors.felt,
    icon: const Icon(Icons.emoji_emotions_outlined, size: 22),
  );
}

class StickerSheet extends ConsumerStatefulWidget {
  const StickerSheet({required this.roomId, super.key});

  final String roomId;

  @override
  ConsumerState<StickerSheet> createState() => _StickerSheetState();
}

class _StickerSheetState extends ConsumerState<StickerSheet> {
  bool _busy = false;
  bool _adding = false;
  String? _error;

  Future<void> _send(Sticker sticker) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(chatControllerProvider(widget.roomId).notifier).sendSticker(sticker.id);
      ref.read(recentStickersProvider.notifier).used(sticker.id);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = stickerFailureText(context.l10n, error);
      });
    }
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _error = null);
    final picked = await ref.read(stickerPickerProvider).pick();
    if (picked == null || !mounted) return;
    if (picked.length > stickerMaxBytes && isGif(picked)) {
      setState(() => _error = context.l10n.stickersTooLarge);
      return;
    }
    final bytes = isGif(picked) ? picked : await showStickerCrop(context, picked);
    if (bytes == null || !mounted) return;
    setState(() => _adding = true);
    try {
      await ref.read(stickersControllerProvider.notifier).upload(bytes);
      if (mounted) setState(() => _adding = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _adding = false;
        _error = stickerFailureText(context.l10n, error);
      });
    }
  }

  Future<void> _delete(Sticker sticker) async {
    final l10n = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            content: Text(l10n.stickersDeleteConfirm),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              TextButton(
                key: const Key('sticker-delete-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                style: TextButton.styleFrom(foregroundColor: LammaColors.redSuit),
                child: Text(l10n.stickersDelete),
              ),
            ],
          ),
    );
    if (yes != true || !mounted) return;
    try {
      await ref.read(stickersControllerProvider.notifier).remove(sticker.id);
    } on Object catch (error) {
      if (mounted) setState(() => _error = stickerFailureText(context.l10n, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(stickersControllerProvider);
    final recent = ref.watch(recentStickersProvider.notifier);
    ref.watch(recentStickersProvider);
    final stickers = async.valueOrNull;
    final height = MediaQuery.sizeOf(context).height * 0.55;
    return SizedBox(
      key: const Key('sticker-sheet'),
      height: height,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 0),
              child: _Tabs(
                labels: [l10n.stickersTabPack, l10n.stickersTabMine, l10n.stickersTabFriends],
                keys: const ['pack', 'mine', 'friends'],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 0),
                child: Text(
                  _error!,
                  key: const Key('stickers-error'),
                  style: const TextStyle(fontSize: 13, color: LammaColors.redSuit),
                ),
              ),
            Expanded(
              child:
                  stickers == null
                      ? Center(
                        child:
                            async.hasError
                                ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.stickersLoadFailed,
                                      key: const Key('stickers-failed'),
                                    ),
                                    TextButton(
                                      key: const Key('stickers-retry'),
                                      onPressed: () => ref.invalidate(stickersControllerProvider),
                                      child: Text(l10n.stickersRetry),
                                    ),
                                  ],
                                )
                                : const CircularProgressIndicator(),
                      )
                      : TabBarView(
                        children: [
                          _Grid(stickers: recent.order(stickers.builtIn), onTap: _send),
                          _Grid(
                            stickers: recent.order(stickers.mine),
                            onTap: _send,
                            onLongPress: _delete,
                            footer:
                                stickers.mine.length < stickerQuota
                                    ? _AddButton(busy: _adding, onTap: () => unawaited(_add()))
                                    : null,
                            empty: l10n.stickersMineEmpty,
                            emptyKey: const Key('stickers-mine-empty'),
                          ),
                          _Grid(
                            stickers: recent.order(stickers.friends),
                            onTap: _send,
                            empty: l10n.stickersFriendsEmpty,
                            emptyKey: const Key('stickers-friends-empty'),
                          ),
                        ],
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The tabs as the design draws them: pills, the chosen one in felt green.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.labels, required this.keys});

  final List<String> labels;
  final List<String> keys;

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder:
          (context, _) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (i, label) in labels.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Semantics(
                    selected: controller.index == i,
                    child: TextButton(
                      key: Key('stickers-tab-${keys[i]}'),
                      onPressed: () => controller.animateTo(i),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: const StadiumBorder(),
                        backgroundColor:
                            controller.index == i ? LammaColors.felt : LammaColors.surface,
                        foregroundColor: controller.index == i ? Colors.white : LammaColors.ink,
                        side:
                            controller.index == i
                                ? BorderSide.none
                                : const BorderSide(color: Color(0xFFD8D1C2)),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: controller.index == i ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    required this.stickers,
    required this.onTap,
    this.onLongPress,
    this.footer,
    this.empty,
    this.emptyKey,
  });

  final List<Sticker> stickers;
  final ValueChanged<Sticker> onTap;
  final ValueChanged<Sticker>? onLongPress;

  /// Under the grid (make a sticker from a photo).
  final Widget? footer;

  /// What the tab says when it has no stickers.
  final String? empty;
  final Key? emptyKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child:
              stickers.isEmpty && empty != null
                  ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        empty!,
                        key: emptyKey,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: LammaColors.muted, height: 1.5),
                      ),
                    ),
                  )
                  : GridView.count(
                    crossAxisCount: 3,
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.08,
                    children: [
                      for (final sticker in stickers)
                        _Tile(
                          sticker: sticker,
                          onTap: () => onTap(sticker),
                          onLongPress: onLongPress == null ? null : () => onLongPress!(sticker),
                        ),
                    ],
                  ),
        ),
        if (footer != null)
          SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 14), child: footer),
          ),
      ],
    );
  }
}

/// One sticker: a white tile with a white rim, as on a sticker sheet.
class _Tile extends StatelessWidget {
  const _Tile({required this.sticker, required this.onTap, this.onLongPress});

  final Sticker sticker;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Material(
    color: LammaColors.surface,
    elevation: 1.5,
    shadowColor: const Color(0x33000000),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Colors.white, width: 3),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      key: ValueKey('sticker-${sticker.id}'),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: StickerImage(sticker: sticker, size: 88),
      ),
    ),
  );
}

/// "Make a sticker from a photo", under the player's own stickers.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('stickers-add'),
    onPressed: busy ? null : onTap,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      foregroundColor: LammaColors.felt,
      side: const BorderSide(color: LammaColors.felt),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    icon:
        busy
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add_photo_alternate_outlined, size: 20),
    label: Text(
      context.l10n.stickersAdd,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    ),
  );
}
