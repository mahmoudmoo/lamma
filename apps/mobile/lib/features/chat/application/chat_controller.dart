import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/chat/data/chat_events.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/stickers/data/sticker_events.dart';

/// A room's chat as the app shows it.
@immutable
class ChatState {
  const ChatState({
    this.messages = const [],
    this.hasMore = false,
    this.loadingOlder = false,
    this.unread = 0,
    this.open = false,
  });

  /// Oldest first.
  final List<ChatMessage> messages;

  /// An older page exists.
  final bool hasMore;
  final bool loadingOlder;

  /// Messages from others (not muted) that came while the chat was closed.
  final int unread;

  /// The chat sheet is on screen, so new messages count as read.
  final bool open;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? hasMore,
    bool? loadingOlder,
    int? unread,
    bool? open,
  }) => ChatState(
    messages: messages ?? this.messages,
    hasMore: hasMore ?? this.hasMore,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    unread: unread ?? this.unread,
    open: open ?? this.open,
  );
}

/// Players whose chat this player hid, for as long as the app runs (never sent to the server).
class ChatMutes extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// Hides [userId]'s messages, or shows them again; returns whether they are now muted.
  bool toggle(String userId) {
    final muted = !state.contains(userId);
    state = muted ? {...state, userId} : ({...state}..remove(userId));
    return muted;
  }
}

final NotifierProvider<ChatMutes, Set<String>> chatMutesProvider =
    NotifierProvider<ChatMutes, Set<String>>(ChatMutes.new);

/// One room's chat, live (LAM-63): follows the room's channel (`room:join`), loads the latest
/// page, adds every `chat:message`, and catches up after a reconnect. Sending throws `AppFailure`
/// with the server's code (`RATE_LIMITED` past 10 messages in 10 s).
class ChatController extends AutoDisposeFamilyAsyncNotifier<ChatState, String> {
  late String _roomId;

  @override
  Future<ChatState> build(String roomId) async {
    _roomId = roomId;
    final realtime = ref.watch(roomsRealtimeClientProvider);
    var wasConnected = realtime.status == RealtimeStatus.connected;
    final subscriptions = <StreamSubscription<Object?>>[
      realtime.on(ChatEvents.message).listen((message) {
        if (message.roomId == roomId) _add([message], live: true);
      }, onError: (Object _) {}),
      realtime.statusChanges.listen((status) {
        final connected = status == RealtimeStatus.connected;
        if (connected && !wasConnected && state.hasValue) unawaited(_catchUp());
        wasConnected = connected;
      }),
    ];
    ref.onDispose(() {
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });
    final page = await _latest();
    return ChatState(messages: page.messages, hasMore: page.hasMore);
  }

  /// Sends [body] (trimmed; 1 to [chatMaxLength] characters).
  Future<void> send(String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    final realtime = ref.read(roomsRealtimeClientProvider);
    await realtime.whenConnected();
    final message = decodeChatSendAck(
      await realtime.request(ChatEvents.send, (roomId: _roomId, body: text)),
    );
    _add([message], live: false);
  }

  /// Sends a sticker the player can see (`RATE_LIMITED` past 5 in 10 s, `NOT_FOUND` for one that
  /// is gone). It comes back as a chat message, which pops it over the player's own seat.
  Future<void> sendSticker(String stickerId) async {
    final realtime = ref.read(roomsRealtimeClientProvider);
    await realtime.whenConnected();
    final message = decodeChatSendAck(
      await realtime.request(StickerEvents.send, (roomId: _roomId, stickerId: stickerId)),
    );
    _add([message], live: false);
  }

  /// Loads the page before the oldest message shown.
  Future<void> loadOlder() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingOlder) return;
    state = AsyncData(current.copyWith(loadingOlder: true));
    try {
      final realtime = ref.read(roomsRealtimeClientProvider);
      final page = decodeChatHistoryAck(
        await realtime.request(ChatEvents.history, (
          roomId: _roomId,
          before: current.messages.isEmpty ? null : current.messages.first.id,
        )),
      );
      final now = state.valueOrNull ?? current;
      final known = {for (final m in now.messages) m.id};
      state = AsyncData(
        now.copyWith(
          messages: [...page.messages.where((m) => !known.contains(m.id)), ...now.messages],
          hasMore: page.hasMore,
          loadingOlder: false,
        ),
      );
    } on Object {
      final now = state.valueOrNull ?? current;
      state = AsyncData(now.copyWith(loadingOlder: false));
      rethrow;
    }
  }

  /// The sheet opened or closed. Opening marks everything read.
  void setOpen({required bool open}) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(current.copyWith(open: open, unread: open ? 0 : current.unread));
  }

  Future<ChatPage> _latest() async {
    final realtime = ref.read(roomsRealtimeClientProvider);
    await realtime.whenConnected();
    // Following the room's channel is what brings its messages to this connection.
    await ref.read(roomsSocketProvider).send(RoomsEvents.join, _roomId);
    return decodeChatHistoryAck(
      await realtime.request(ChatEvents.history, (roomId: _roomId, before: null)),
    );
  }

  /// After a reconnect: follow the room again and add what was said meanwhile.
  Future<void> _catchUp() async {
    try {
      final page = await _latest();
      _add(page.messages, live: true);
    } on Object {
      // Out of the room now: the chat keeps what it has.
    }
  }

  /// Adds [messages] not shown yet, in time order. A [live] message from someone else counts as
  /// unread while the chat is closed.
  void _add(List<ChatMessage> messages, {required bool live}) {
    final current = state.valueOrNull;
    if (current == null) return;
    final known = {for (final m in current.messages) m.id};
    final fresh = messages.where((m) => !known.contains(m.id)).toList();
    if (fresh.isEmpty) return;
    final myId = ref.read(sessionControllerProvider).user?.id;
    final muted = ref.read(chatMutesProvider);
    final unread =
        live && !current.open
            ? fresh.where((m) => m.userId != myId && !muted.contains(m.userId)).length
            : 0;
    final all = [...current.messages, ...fresh]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    state = AsyncData(current.copyWith(messages: all, unread: current.unread + unread));
  }
}

final AutoDisposeAsyncNotifierProviderFamily<ChatController, ChatState, String>
chatControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ChatController, ChatState, String>(ChatController.new);
