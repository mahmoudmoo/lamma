import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';

void main() {
  test('every API code maps from its wire value', () {
    const wire = {
      'BAD_REQUEST': AppErrorCode.badRequest,
      'VALIDATION_ERROR': AppErrorCode.validationError,
      'UNAUTHORIZED': AppErrorCode.unauthorized,
      'FORBIDDEN': AppErrorCode.forbidden,
      'NOT_FOUND': AppErrorCode.notFound,
      'CONFLICT': AppErrorCode.conflict,
      'EMAIL_TAKEN': AppErrorCode.emailTaken,
      'INVALID_CREDENTIALS': AppErrorCode.invalidCredentials,
      'SESSION_EXPIRED': AppErrorCode.sessionExpired,
      'USERNAME_TAKEN': AppErrorCode.usernameTaken,
      'USERNAME_COOLDOWN': AppErrorCode.usernameCooldown,
      'GOOGLE_TOKEN_INVALID': AppErrorCode.googleTokenInvalid,
      'GOOGLE_EMAIL_UNVERIFIED': AppErrorCode.googleEmailUnverified,
      'GOOGLE_SIGN_IN_DISABLED': AppErrorCode.googleSignInDisabled,
      'GOOGLE_ACCOUNT_CONFLICT': AppErrorCode.googleAccountConflict,
      'APP_UPDATE_REQUIRED': AppErrorCode.appUpdateRequired,
      'RATE_LIMITED': AppErrorCode.rateLimited,
      'INTERNAL_ERROR': AppErrorCode.internalError,
    };
    for (final MapEntry(key: value, value: code) in wire.entries) {
      expect(AppErrorCode.fromWire(value), code);
    }
  });

  test('unknown or missing wire values degrade to unknown, never to a client-side code', () {
    expect(AppErrorCode.fromWire('NEW_CODE'), AppErrorCode.unknown);
    expect(AppErrorCode.fromWire(null), AppErrorCode.unknown);
  });

  test('toString names the code, status and request id for logs', () {
    const failure = AppFailure(
      code: AppErrorCode.conflict,
      statusCode: 409,
      requestId: 'r1',
      message: 'taken',
    );
    expect(failure.toString(), 'AppFailure(conflict, status: 409, requestId: r1, message: taken)');
  });
}
