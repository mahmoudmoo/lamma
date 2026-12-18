import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/network/error_mapper.dart';

/// Answers every request with [respond] and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.respond);

  final Future<ResponseBody> Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object? body, int status, {Map<String, List<String>> headers = const {}}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...headers,
      },
    );

ApiClient _client(_FakeAdapter adapter, {List<Interceptor> auth = const []}) =>
    ApiClient.create(baseUrl: 'http://api.test', adapter: adapter, authInterceptors: auth);

Future<AppFailure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on AppFailure catch (failure) {
    return failure;
  }
  fail('expected an AppFailure');
}

class _HeaderInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['authorization'] = 'Bearer t';
    handler.next(options);
  }
}

void main() {
  final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

  group('successful calls', () {
    test('get decodes the body and sends query, request id and auth slot headers', () async {
      final adapter = _FakeAdapter((_) async => _json({'status': 'ok'}, 200));
      final client = _client(adapter, auth: [_HeaderInterceptor()]);

      final status = await client.get(
        '/health',
        query: {'verbose': true},
        decode: (json) => (json! as Map<String, dynamic>)['status'] as String,
      );

      expect(status, 'ok');
      final sent = adapter.requests.single;
      expect(sent.uri.toString(), 'http://api.test/health?verbose=true');
      expect(sent.headers[requestIdHeader], matches(uuid));
      expect(sent.headers['authorization'], 'Bearer t');
      expect(sent.headers['accept'], 'application/json');
    });

    test('post, patch and delete send the method and body', () async {
      final adapter = _FakeAdapter(
        (options) async =>
            options.method == 'DELETE' ? ResponseBody.fromString('', 204) : _json({'id': 1}, 200),
      );
      final client = _client(adapter);

      expect(await client.post('/x', body: {'a': 1}, decode: (j) => (j! as Map)['id']), 1);
      expect(await client.patch('/x/1', body: {'a': 2}, decode: (j) => (j! as Map)['id']), 1);
      await client.delete('/x/1');

      expect(adapter.requests.map((r) => r.method), ['POST', 'PATCH', 'DELETE']);
      expect(adapter.requests.first.data, {'a': 1});
      client.close();
    });
  });

  group('error mapping', () {
    test('maps the API error envelope to a typed failure', () async {
      final adapter = _FakeAdapter(
        (_) async => _json({
          'error': {
            'code': 'VALIDATION_ERROR',
            'message': 'Invalid body',
            'requestId': 'req-1',
            'details': [
              {'path': 'username', 'message': 'Too short'},
              {'path': 1, 'message': 'ignored: bad shape'},
            ],
          },
        }, 400),
      );

      final failure = await _failureOf(_client(adapter).get('/x', decode: (j) => j));

      expect(failure.code, AppErrorCode.validationError);
      expect(failure.statusCode, 400);
      expect(failure.requestId, 'req-1');
      expect(failure.message, 'Invalid body');
      expect(failure.details.single.path, 'username');
      expect(failure.details.single.message, 'Too short');
    });

    test('an unknown envelope code falls back to the status, request id from the header', () async {
      final adapter = _FakeAdapter(
        (_) async => _json(
          {
            'error': {'code': 'SOMETHING_NEW', 'message': 'm'},
          },
          404,
          headers: {
            requestIdHeader: ['hdr-1'],
          },
        ),
      );

      final failure = await _failureOf(_client(adapter).get('/x', decode: (j) => j));

      expect(failure.code, AppErrorCode.notFound);
      expect(failure.requestId, 'hdr-1');
      expect(failure.details, isEmpty);
    });

    final statuses = {
      400: AppErrorCode.badRequest,
      401: AppErrorCode.unauthorized,
      403: AppErrorCode.forbidden,
      404: AppErrorCode.notFound,
      409: AppErrorCode.conflict,
      422: AppErrorCode.validationError,
      429: AppErrorCode.rateLimited,
      500: AppErrorCode.internalError,
      503: AppErrorCode.internalError,
      418: AppErrorCode.unknown,
    };
    for (final MapEntry(key: status, value: code) in statuses.entries) {
      test('a non-envelope $status maps to ${code.name}', () async {
        final adapter = _FakeAdapter(
          (_) async => ResponseBody.fromString('<html>bad gateway</html>', status),
        );
        final failure = await _failureOf(_client(adapter).get('/x', decode: (j) => j));
        expect(failure.code, code);
        expect(failure.statusCode, status);
      });
    }

    test('a connection failure maps to network', () async {
      final adapter = _FakeAdapter(
        (options) async =>
            throw DioException.connectionError(requestOptions: options, reason: 'refused'),
      );
      final failure = await _failureOf(_client(adapter).get('/x', decode: (j) => j));
      expect(failure.code, AppErrorCode.network);
    });

    test('a body that does not match the decoder is a typed unknown failure', () async {
      final adapter = _FakeAdapter(
        (_) async => _json(
          ['not', 'a', 'map'],
          200,
          headers: {
            requestIdHeader: ['req-9'],
          },
        ),
      );

      final typeError = await _failureOf(
        _client(adapter).get('/x', decode: (j) => (j! as Map<String, dynamic>)['a']),
      );
      expect(typeError.code, AppErrorCode.unknown);
      expect(typeError.requestId, 'req-9');

      final formatError = await _failureOf(
        _client(adapter).get('/x', decode: (j) => int.parse('nope')),
      );
      expect(formatError.code, AppErrorCode.unknown);
    });
  });

  group('mapDioException', () {
    final options = RequestOptions(path: '/x');

    test('timeouts are network failures', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        expect(
          mapDioException(DioException(requestOptions: options, type: type)).code,
          AppErrorCode.network,
        );
      }
    });

    test('unknown without a response (web CORS / offline) is a network failure', () {
      for (final type in [
        DioExceptionType.unknown,
        DioExceptionType.cancel,
        DioExceptionType.badCertificate,
      ]) {
        expect(
          mapDioException(DioException(requestOptions: options, type: type)).code,
          AppErrorCode.network,
        );
      }
    });

    test('unknown with a response is mapped from the response', () {
      final failure = mapDioException(
        DioException(
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: 403),
        ),
      );
      expect(failure.code, AppErrorCode.forbidden);
    });
  });

  test('RequestIdInterceptor keeps an existing id (retries keep their correlation)', () async {
    final adapter = _FakeAdapter((_) async => _json({}, 200));
    final dio =
        Dio(BaseOptions(baseUrl: 'http://api.test'))
          ..httpClientAdapter = adapter
          ..interceptors.add(RequestIdInterceptor(idGenerator: () => 'generated'));

    await dio.get<Object?>('/a');
    await dio.get<Object?>('/b', options: Options(headers: {requestIdHeader: 'kept'}));

    expect(adapter.requests[0].headers[requestIdHeader], 'generated');
    expect(adapter.requests[1].headers[requestIdHeader], 'kept');
  });

  test('apiClientProvider builds a client with the auth slot', () {
    final container = ProviderContainer(
      overrides: [
        authInterceptorsProvider.overrideWithValue([_HeaderInterceptor()]),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(apiClientProvider), isA<ApiClient>());
  });

  test('the auth slot is empty by default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(authInterceptorsProvider), isEmpty);
  });
}
