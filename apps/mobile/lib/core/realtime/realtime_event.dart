import 'package:flutter/foundation.dart';

/// A named Socket.IO event with its payload codec, so `emit` and `on` are typed end to end.
///
/// Feature issues declare one constant per event in `packages/shared` order, e.g.
/// `const playCard = RealtimeEvent<PlayCardIntent>('game:playCard', encode: …, decode: …)`.
/// The server's Zod schema is the contract; [decode] mirrors it and throws on a mismatch.
@immutable
class RealtimeEvent<T> {
  const RealtimeEvent(this.name, {required this.encode, required this.decode});

  /// The wire event name.
  final String name;

  /// Payload → JSON-compatible value sent over the socket.
  final Object? Function(T payload) encode;

  /// JSON value received from the socket → payload. Throws when the shape is wrong.
  final T Function(Object? json) decode;

  @override
  String toString() => 'RealtimeEvent($name)';
}
