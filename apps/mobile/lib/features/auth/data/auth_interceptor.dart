import 'package:dio/dio.dart';

/// Adds `Authorization: Bearer <access token>` and, on a 401, refreshes the session once and
/// replays the request.
///
/// Rules that keep this safe:
/// - The token a request was sent with is compared with the current one: when another request
///   already refreshed in the meantime, this one just replays with the new token instead of
///   rotating the refresh token a second time (a double rotation would look like token reuse to
///   the API and revoke the whole session).
/// - A request is replayed at most once (`_retriedKey`), so a persistent 401 cannot loop.
/// - If the refresh fails the original 401 is passed on; the session controller has already
///   signed the player out, which sends them to the sign-in screen.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required String? Function() readAccessToken,
    required Future<String?> Function(String? staleToken) refresh,
    Future<Response<dynamic>> Function(RequestOptions options)? retry,
  }) : _readAccessToken = readAccessToken,
       _refresh = refresh,
       _retry = retry ?? ((options) => Dio().fetch<dynamic>(options));

  static const _retriedKey = 'auth.retried';

  final String? Function() _readAccessToken;
  final Future<String?> Function(String? staleToken) _refresh;
  final Future<Response<dynamic>> Function(RequestOptions options) _retry;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _readAccessToken();
    if (token != null) options.headers['authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final sentWith = _bearerOf(options);
    if (err.response?.statusCode != 401 || sentWith == null || options.extra[_retriedKey] == true) {
      handler.next(err);
      return;
    }
    final current = _readAccessToken();
    final fresh = current != null && current != sentWith ? current : await _refresh(sentWith);
    if (fresh == null) {
      handler.next(err);
      return;
    }
    options
      ..headers['authorization'] = 'Bearer $fresh'
      ..extra[_retriedKey] = true;
    try {
      handler.resolve(await _retry(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  static String? _bearerOf(RequestOptions options) {
    final header = options.headers['authorization'];
    return header is String && header.startsWith('Bearer ') ? header.substring(7) : null;
  }
}
