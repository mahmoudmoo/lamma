import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/chat/application/chat_controller.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/stickers/application/stickers_controller.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';
import 'package:lamma/features/stickers/presentation/sticker_image.dart';
import 'package:lamma/features/stickers/presentation/sticker_sheet.dart';

/// The message for a failed chat action. Branches on the code, never on the message.
String chatFailureText(AppLocalizations l10n, Object? error) {
  final code = error is AppFailure ? error.code : AppErrorCode.unknown;
  return switch (code) {
    AppErrorCode.rateLimited => l10n.chatRateLimited,
    AppErrorCode.network => l10n.errorNetwork,
    _ => l10n.errorGeneric,
  };
}

/// Opens the room's chat (`m-table-chat`) as a bottom sheet that keeps the table visible.
/// [members] names the people who may write in it; anyone else shows as "Player".
Future<void> showChatSheet(
  BuildContext context, {
  required String roomId,
  required Map<String, ChatMember> members,
}) async {
  final container = ProviderScope.containerOf(context);
  container.read(chatControllerProvider(roomId).notifier).setOpen(open: true);
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LammaColors.ground,
      builder: (_) => ChatSheet(roomId: roomId, members: members),
    );
  } finally {
    if (container.exists(chatControllerProvider(roomId))) {
      container.read(chatControllerProvider(roomId).notifier).setOpen(open: false);
    }
  }
}

/// The chat button with its unread badge, for the table and the lobby.
class ChatButton extends ConsumerWidget {
  const ChatButton({required this.roomId, required this.members, this.onDark = true, super.key});

  final String roomId;
  final Map<String, ChatMember> members;

  /// Felt colours on the table; ink on the light lobby.
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final unread = ref.watch(chatControllerProvider(roomId)).valueOrNull?.unread ?? 0;
    return IconButton(
      key: const Key('chat-open'),
      tooltip: unread > 0 ? '${l10n.chatOpen} · ${l10n.chatUnread(unread)}' : l10n.chatOpen,
      onPressed: () => unawaited(showChatSheet(context, roomId: roomId, members: members)),
      style:
          onDark
              ? IconButton.styleFrom(
                backgroundColor: TableLookScope.of(context).box,
                fixedSize: const Size(44, 44),
              )
              : null,
      color: onDark ? Colors.white : LammaColors.ink,
      icon: Badge(
        key: const Key('chat-unread'),
        isLabelVisible: unread > 0,
        backgroundColor: TableLookScope.of(context).accent,
        textColor: LammaColors.ink,
        label: Text(unread > 9 ? '9+' : '$unread'),
        child: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
      ),
    );
  }
}

class ChatSheet extends ConsumerStatefulWidget {
  const ChatSheet({required this.roomId, required this.members, super.key});

  final String roomId;
  final Map<String, ChatMember> members;

  @override
  ConsumerState<ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends ConsumerState<ChatSheet> {
  final _input = TextEditingController();
  bool _sending = false;
  String? _error;

  /// A short confirmation (a sticker saved), shown where errors show.
  String? _notice;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
      _notice = null;
    });
    try {
      await ref.read(chatControllerProvider(widget.roomId).notifier).send(text);
      if (!mounted) return;
      if (_input.text == text) _input.clear();
      setState(() => _sending = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = chatFailureText(context.l10n, error);
      });
    }
  }

  /// Long press on someone's uploaded sticker: "Save to my stickers".
  Future<void> _offerSave(Sticker sticker) async {
    final l10n = context.l10n;
    final save = await showModalBottomSheet<bool>(
      context: context,
      builder:
          (context) => SafeArea(
            child: ListTile(
              key: const Key('chat-sticker-save'),
              leading: const Icon(Icons.bookmark_add_outlined),
              title: Text(l10n.stickersSave),
              onTap: () => Navigator.of(context).pop(true),
            ),
          ),
    );
    if (save != true || !mounted) return;
    try {
      await ref.read(stickersControllerProvider.notifier).save(sticker.id);
      if (mounted) {
        setState(() {
          _error = null;
          _notice = context.l10n.stickersSaved;
        });
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _notice = null;
        _error = stickerFailureText(context.l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chat = ref.watch(chatControllerProvider(widget.roomId));
    final muted = ref.watch(chatMutesProvider);
    final myId = ref.watch(sessionControllerProvider).user?.id;
    final state = chat.valueOrNull;
    final shown = [
      for (final message in state?.messages ?? const <ChatMessage>[])
        if (!muted.contains(message.userId)) message,
    ];
    final height = MediaQuery.sizeOf(context).height * 0.6;
    final quick = [
      l10n.chatQuickHurry,
      l10n.chatQuickGoodGame,
      l10n.chatQuickSorry,
      l10n.chatQuickNice,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        key: const Key('chat-sheet'),
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 4),
              child: Text(
                l10n.chatTitle,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child:
                  state == null
                      ? chat.hasError
                          ? Center(child: Text(l10n.chatLoadFailed, key: const Key('chat-failed')))
                          : const Center(child: CircularProgressIndicator())
                      : shown.isEmpty && !state.hasMore
                      ? Center(
                        child: Text(
                          l10n.chatEmpty,
                          key: const Key('chat-empty'),
                          style: const TextStyle(color: LammaColors.muted),
                        ),
                      )
                      : ListView.builder(
                        key: const Key('chat-list'),
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        itemCount: shown.length + (state.hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == shown.length) {
                            return Center(
                              child:
                                  state.loadingOlder
                                      ? const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: CircularProgressIndicator(),
                                      )
                                      : TextButton(
                                        key: const Key('chat-older'),
                                        onPressed:
                                            () => unawaited(
                                              ref
                                                  .read(
                                                    chatControllerProvider(widget.roomId).notifier,
                                                  )
                                                  .loadOlder()
                                                  .catchError((Object _) {}),
                                            ),
                                        child: Text(l10n.chatOlder),
                                      ),
                            );
                          }
                          final message = shown[shown.length - 1 - index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _Bubble(
                              message: message,
                              mine: message.userId == myId,
                              member: widget.members[message.userId],
                              onSaveSticker:
                                  message.userId != myId && message.sticker?.url != null
                                      ? () => unawaited(_offerSave(message.sticker!))
                                      : null,
                            ),
                          );
                        },
                      ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 10),
                children: [
                  for (final (i, phrase) in quick.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    OutlinedButton(
                      key: ValueKey('chat-quick-$i'),
                      onPressed: _sending ? null : () => unawaited(_send(phrase)),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: LammaColors.surface,
                        foregroundColor: LammaColors.ink,
                        side: const BorderSide(color: Color(0xFFD8D1C2)),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(phrase, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 6),
                child: Text(
                  _error!,
                  key: const Key('chat-error'),
                  style: const TextStyle(fontSize: 13, color: LammaColors.redSuit),
                ),
              )
            else if (_notice != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 6),
                child: Text(
                  _notice!,
                  key: const Key('chat-notice'),
                  style: const TextStyle(fontSize: 13, color: LammaColors.felt),
                ),
              ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: LammaColors.surface,
                border: Border(top: BorderSide(color: LammaColors.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 18, 10),
                  child: Row(
                    children: [
                      StickerButton(roomId: widget.roomId, onDark: false),
                      const SizedBox(width: 4),
                      Expanded(
                        child: TextField(
                          key: const Key('chat-input'),
                          controller: _input,
                          maxLength: chatMaxLength,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (text) => unawaited(_send(text)),
                          decoration: InputDecoration(
                            hintText: l10n.chatHint,
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        key: const Key('chat-send'),
                        tooltip: l10n.chatSend,
                        onPressed: _sending ? null : () => unawaited(_send(_input.text)),
                        style: IconButton.styleFrom(
                          backgroundColor: LammaColors.felt,
                          fixedSize: const Size(44, 44),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One message: the player's own at the end in green; others at the start with their picture and
/// name. The body is plain text, never links or markup.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.member,
    this.onSaveSticker,
  });

  final ChatMessage message;
  final bool mine;
  final ChatMember? member;

  /// Long press on the sticker offers to save it (someone else's uploaded sticker only).
  final VoidCallback? onSaveSticker;

  @override
  Widget build(BuildContext context) {
    final name = member?.name ?? context.l10n.tablePlayer;
    if (message.stickerSent) return _sticker(context, name);
    const radius = Radius.circular(16);
    const tail = Radius.circular(4);
    final bubble = Container(
      key: ValueKey('chat-message-${message.id}'),
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: mine ? LammaColors.felt : LammaColors.surface,
        border: mine ? null : Border.all(color: LammaColors.line),
        borderRadius: BorderRadiusDirectional.only(
          topStart: radius,
          topEnd: radius,
          bottomStart: mine ? radius : tail,
          bottomEnd: mine ? tail : radius,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!mine)
            Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: LammaColors.felt,
              ),
            ),
          Text(
            message.body,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: mine ? Colors.white : LammaColors.ink,
            ),
          ),
        ],
      ),
    );
    return Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!mine) ...[
          Avatar(userId: message.userId, name: name, imageUrl: member?.avatarUrl, size: 30),
          const SizedBox(width: 8),
        ],
        Flexible(child: bubble),
      ],
    );
  }
}

extension on _Bubble {
  /// A sticker message: the sticker itself without a bubble, or a note that it was deleted.
  Widget _sticker(BuildContext context, String name) {
    final sticker = message.sticker;
    final body = Column(
      key: ValueKey('chat-message-${message.id}'),
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!mine)
          Text(
            name,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: LammaColors.felt,
            ),
          ),
        if (sticker != null)
          GestureDetector(
            key: ValueKey('chat-sticker-${message.id}'),
            onLongPress: onSaveSticker,
            child: StickerImage(sticker: sticker, size: 110),
          )
        else
          Text(
            context.l10n.stickerRemoved,
            key: ValueKey('chat-sticker-removed-${message.id}'),
            style: const TextStyle(
              fontSize: 13,
              fontStyle: FontStyle.italic,
              color: LammaColors.muted,
            ),
          ),
      ],
    );
    return Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!mine) ...[
          Avatar(userId: message.userId, name: name, imageUrl: member?.avatarUrl, size: 30),
          const SizedBox(width: 8),
        ],
        Flexible(child: body),
      ],
    );
  }
}
