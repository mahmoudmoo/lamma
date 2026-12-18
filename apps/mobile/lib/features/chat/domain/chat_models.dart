import 'package:flutter/foundation.dart';

/// Longest message the server takes, after trimming (`CHAT_MAX_LENGTH`).
const chatMaxLength = 300;

/// One message in a room's chat (LAM-63). The body is plain text: the app shows it as text and
/// never opens a link by itself.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.body,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return ChatMessage(
      id: map['id'] as String,
      roomId: map['roomId'] as String,
      userId: map['userId'] as String,
      body: map['body'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  final String id;
  final String roomId;
  final String userId;
  final String body;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.roomId == roomId &&
      other.userId == userId &&
      other.body == body &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, roomId, userId, body, createdAt);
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
