import 'package:flutter/foundation.dart';

/// Machine-readable failure categories. The first group mirrors the API's `ErrorCode`
/// (`packages/shared/src/errors.ts`) one to one; feature issues add their codes to both. The
/// rest are client-side conditions the API never sends. UI code branches on this, never on
/// messages.
enum AppErrorCode {
  badRequest('BAD_REQUEST'),
  validationError('VALIDATION_ERROR'),
  unauthorized('UNAUTHORIZED'),
  forbidden('FORBIDDEN'),
  notFound('NOT_FOUND'),
  conflict('CONFLICT'),
  emailTaken('EMAIL_TAKEN'),
  invalidCredentials('INVALID_CREDENTIALS'),
  sessionExpired('SESSION_EXPIRED'),
  usernameTaken('USERNAME_TAKEN'),
  usernameCooldown('USERNAME_COOLDOWN'),
  payloadTooLarge('PAYLOAD_TOO_LARGE'),
  unsupportedMediaType('UNSUPPORTED_MEDIA_TYPE'),
  alreadyInRoom('ALREADY_IN_ROOM'),
  roomFull('ROOM_FULL'),
  roomStarted('ROOM_STARTED'),
  notHost('NOT_HOST'),
  seatTaken('SEAT_TAKEN'),
  notFriends('NOT_FRIENDS'),
  playersNotReady('PLAYERS_NOT_READY'),
  matchNotFound('MATCH_NOT_FOUND'),
  notInMatch('NOT_IN_MATCH'),
  rateLimited('RATE_LIMITED'),
  stickerQuotaExceeded('STICKER_QUOTA_EXCEEDED'),
  internalError('INTERNAL_ERROR'),

  /// No response at all: offline, DNS, refused connection, timeout, CORS rejection, or a
  /// realtime intent sent while the socket is down.
  network(null),

  /// A response we could not interpret (unknown code, non-envelope body, unexpected shape).
  unknown(null);

  const AppErrorCode(this.wireValue);

  /// The value of `error.code` in the API envelope, or `null` for client-side codes.
  final String? wireValue;

  /// Maps an API `error.code` to a known code; anything unrecognised is [unknown] so a new
  /// server code degrades to a generic error instead of crashing the client.
  static AppErrorCode fromWire(String? value) {
    for (final code in values) {
      if (code.wireValue != null && code.wireValue == value) return code;
    }
    return unknown;
  }
}

/// A typed, user-presentable failure. Repositories and the realtime client throw only this, so
/// widgets and notifiers never see dio or socket types.
@immutable
class AppFailure implements Exception {
  const AppFailure({
    required this.code,
    this.message,
    this.statusCode,
    this.requestId,
    this.details = const [],
  });

  final AppErrorCode code;

  /// Server message, English and developer-oriented. Never shown verbatim to users.
  final String? message;

  /// HTTP status, when there was a response.
  final int? statusCode;

  /// Correlation id from the API so a user-reported error can be found in the logs.
  final String? requestId;

  /// Field-level validation problems (`VALIDATION_ERROR` only).
  final List<FieldIssue> details;

  @override
  String toString() =>
      'AppFailure(${code.name}, status: $statusCode, requestId: $requestId, message: $message)';
}

/// One invalid field reported by the API's Zod validation.
@immutable
class FieldIssue {
  const FieldIssue({required this.path, required this.message});

  final String path;
  final String message;
}
