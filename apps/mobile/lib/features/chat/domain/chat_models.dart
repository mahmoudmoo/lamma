import 'package:flutter/foundation.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

/// Longest message the server takes, after trimming (`CHAT_MAX_LENGTH`).
const chatMaxLength = 300;

/// One message in a room's chat (LAM-63). The body is plain text: the app shows it as text and
/// never opens a link by itself. A sticker sent at the table (LAM-65) is a message too, with an
/// empty body.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.body,
    required this.createdAt,
    this.sticker,
    this.stickerSent = false,
  });

  factory ChatMessage.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return ChatMessage(
      id: map['id'] as String,
      roomId: map['roomId'] as String,
      userId: map['userId'] as String,
      body: map['body'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      sticker: map['sticker'] == null ? null : Sticker.fromJson(map['sticker']),
      stickerSent: map['stickerSent'] as bool? ?? false,
    );
  }

  final String id;
  final String roomId;
  final String userId;
  final String body;
  final DateTime createdAt;

  /// The sticker sent, while it still exists.
  final Sticker? sticker;

  /// The message was a sticker, even if its owner has deleted it since ([sticker] is then null).
  final bool stickerSent;

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.roomId == roomId &&
      other.userId == userId &&
      other.body == body &&
      other.createdAt == createdAt &&
      other.sticker == sticker &&
      other.stickerSent == stickerSent;

  @override
  int get hashCode => Object.hash(id, roomId, userId, body, createdAt, sticker, stickerSent);
}

/// A page of history, oldest first, and whether an older page exists.
typedef ChatPage = ({List<ChatMessage> messages, bool hasMore});

/// Someone the chat can name: a player of the room or the match.
@immutable
class ChatMember {
  const ChatMember({required this.userId, required this.name, this.avatarUrl});

  final String userId;
  final String name;
  final String? avatarUrl;
}
