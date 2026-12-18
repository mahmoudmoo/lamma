import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/match/domain/match_models.dart';

/// Socket.IO namespace of a live match (`MATCH_NAMESPACE`).
const matchNamespace = '/match';

/// A move as sent: the match, the move and the client's own counter for it.
typedef MatchMove = ({String matchId, MatchAction action, int clientSeq});

/// Match events on the `/match` namespace (`MatchClientEvent` / `MatchServerEvent` in
/// `packages/shared`).
abstract final class MatchEvents {
  // Client → server.
  /// Answered by an ack with the player's seat; `match:view` follows.
  static const join = RealtimeEvent<String>('match:join', encode: _matchId, decode: _clientOnly);

  /// Not answered unless refused (`match:error`); the next `match:view` shows it.
  static const action = RealtimeEvent<MatchMove>(
    'match:action',
    encode: _move,
    decode: _clientOnly,
  );

  // Server → client.
  static const view = RealtimeEvent<MatchView>(
    'match:view',
    encode: _serverOnly,
    decode: MatchView.fromJson,
  );
  static const event = RealtimeEvent<MatchEvent>(
    'match:event',
    encode: _serverOnly,
    decode: MatchEvent.fromJson,
  );
  static const error = RealtimeEvent<MatchRefusal>(
    'match:error',
    encode: _serverOnly,
    decode: MatchRefusal.fromJson,
  );
}

/// Reads a `MatchAck`: the player's seat, or throws the server's refusal as an [AppFailure].
int decodeMatchAck(Object? json) {
  final map = json! as Map<String, dynamic>;
  if (map['ok'] == true) return map['seat'] as int;
  final error = map['error'] as Map<String, dynamic>;
  throw AppFailure(
    code: AppErrorCode.fromWire(error['code'] as String?),
    message: error['message'] as String?,
  );
}

Object? _matchId(String matchId) => {'matchId': matchId};

Object? _move(MatchMove move) => {
  'matchId': move.matchId,
  'action': move.action.toJson(),
  'clientSeq': move.clientSeq,
};

Never _clientOnly(Object? _) => throw UnsupportedError('Client-only event');
Never _serverOnly(Object? _) => throw UnsupportedError('Server-only event');
