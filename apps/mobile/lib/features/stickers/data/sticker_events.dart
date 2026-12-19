import 'package:lamma/core/realtime/realtime_event.dart';

/// Sticker events on the `/rooms` namespace (`StickerClientEvent` in `packages/shared`).
abstract final class StickerEvents {
  /// `{ roomId, stickerId }`; answered like `chat:send`, with the stored chat message
  /// (`decodeChatSendAck`). Everyone at the table also gets it as `chat:message`, which is what
  /// pops it over the sender's seat.
  static const send = RealtimeEvent<({String roomId, String stickerId})>(
    'sticker:send',
    encode: _send,
    decode: _clientOnly,
  );
}

Object? _send(({String roomId, String stickerId}) sticker) => {
  'roomId': sticker.roomId,
  'stickerId': sticker.stickerId,
};

Never _clientOnly(Object? _) => throw UnsupportedError('Client-only event');
