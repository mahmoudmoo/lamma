import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/data/auth_interceptor.dart';

/// Answers from [respond], recording the `authorization` header of every request.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final int Function(String? authorization) respond;
  final seen = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final auth = options.headers['authorization'] as String?;
    seen.add(auth);
    return ResponseBody.fromString(
      jsonEncode({'ok': true}),
      respond(auth),
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late String? token;
  late List<String?> refreshCalls;
  late String? refreshResult;

  setUp(() {
    token = 'old';
    refreshCalls = [];
    refreshResult = 'new';
  });

  Dio build(_Adapter adapter) {
    final interceptor = AuthInterceptor(
      readAccessToken: () => token,
      refresh: (stale) async {
        refreshCalls.add(stale);
        if (refreshResult != null) token = refreshResult;
        return refreshResult;
      },
      // The retry goes through the same fake network.
      retry: (options) {
        final dio = Dio(BaseOptions(baseUrl: options.baseUrl))..httpClientAdapter = adapter;
        return dio.fetch<dynamic>(options);
      },
    );
    return Dio(BaseOptions(baseUrl: 'http://api.test'))
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);
  }

  test('adds the bearer token', () async {
    final adapter = _Adapter((_) => 200);

    await build(adapter).get<Object?>('/me');

    expect(adapter.seen, ['Bearer old']);
  });

  test('sends no authorization header when signed out', () async {
    token = null;
    final adapter = _Adapter((_) => 200);

    await build(adapter).get<Object?>('/health');

    expect(adapter.seen, [null]);
  });

  test('on 401 refreshes once and replays the request with the new token', () async {
    final adapter = _Adapter((auth) => auth == 'Bearer new' ? 200 : 401);

    final response = await build(adapter).get<Object?>('/me');

    expect(response.statusCode, 200);
    expect(adapter.seen, ['Bearer old', 'Bearer new']);
    expect(refreshCalls, ['old']);
  });

  test('replays with the current token when another request already refreshed', () async {
    // While this request is in flight, another one finishes the refresh.
    final adapter = _Adapter((auth) {
      if (auth == 'Bearer old') {
        token = 'newer';
        return 401;
      }
      return auth == 'Bearer newer' ? 200 : 401;
    });

    final response = await build(adapter).get<Object?>('/me');

    expect(response.statusCode, 200);
    expect(refreshCalls, isEmpty, reason: 'must not rotate the refresh token a second time');
    expect(adapter.seen, ['Bearer old', 'Bearer newer']);
  });

  test('a replay that is rejected again is not refreshed a second time', () async {
    final adapter = _Adapter((_) => 401);

    await expectLater(
      build(adapter).get<Object?>('/me'),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 401)),
    );

    expect(adapter.seen, hasLength(2));
    expect(refreshCalls, hasLength(1));
  });

  test('passes the 401 on when the session cannot be renewed', () async {
    refreshResult = null;
    final adapter = _Adapter((_) => 401);

    await expectLater(build(adapter).get<Object?>('/me'), throwsA(isA<DioException>()));

    expect(adapter.seen, hasLength(1));
  });

  test('does not refresh for a request that had no token (sign-in 401 is an answer)', () async {
    token = null;
    final adapter = _Adapter((_) => 401);

    await expectLater(build(adapter).get<Object?>('/x'), throwsA(isA<DioException>()));

    expect(refreshCalls, isEmpty);
  });

  test('does not refresh for other errors', () async {
    final adapter = _Adapter((_) => 500);

    await expectLater(build(adapter).get<Object?>('/me'), throwsA(isA<DioException>()));

    expect(refreshCalls, isEmpty);
  });
}
