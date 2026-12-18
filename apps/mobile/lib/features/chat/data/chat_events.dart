import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';

/// Chat events on the `/rooms` namespace (`ChatClientEvent` / `ChatServerEvent` in
/// `packages/shared`). Every chat event names its room.
abstract final class ChatEvents {
  /// `{ roomId, body }`; answered with the stored message ([decodeChatSendAck]).
  static const send = RealtimeEvent<({String roomId, String body})>(
    'chat:send',
    encode: _send,
    decode: _clientOnly,
  );

  /// `{ roomId, before? }`; answered with up to 50 messages ([decodeChatHistoryAck]).
  static const history = RealtimeEvent<({String roomId, String? before})>(
    'chat:history',
    encode: _history,
    decode: _clientOnly,
  );

  /// A new message in a room this connection follows, the sender's own included.
  static const message = RealtimeEvent<ChatMessage>(
    'chat:message',
    encode: _serverOnly,
    decode: ChatMessage.fromJson,
  );
}

ChatMessage decodeChatSendAck(Object? json) => ChatMessage.fromJson(_ok(json)['message']);

ChatPage decodeChatHistoryAck(Object? json) {
  final map = _ok(json);
  return (
    messages: [
      for (final message in map['messages']! as List<Object?>) ChatMessage.fromJson(message),
    ],
    hasMore: map['hasMore']! as bool,
  );
}

/// The ack's fields, or the server's refusal as an [AppFailure].
Map<String, Object?> _ok(Object? json) {
  if (json is! Map) {
    throw const AppFailure(code: AppErrorCode.unknown, message: 'Malformed chat ack');
  }
  if (json['ok'] == true) return json.cast<String, Object?>();
  final error = json['error'];
  final code = error is Map ? error['code'] as String? : null;
  final message = error is Map ? error['message'] as String? : null;
  throw AppFailure(code: AppErrorCode.fromWire(code), message: message);
}

Object? _send(({String roomId, String body}) message) => {
  'roomId': message.roomId,
  'body': message.body,
};

Object? _history(({String roomId, String? before}) page) => {
  'roomId': page.roomId,
  if (page.before != null) 'before': page.before,
};

Never _clientOnly(Object? _) => throw UnsupportedError('Client-only event');
Never _serverOnly(Object? _) => throw UnsupportedError('Server-only event');
