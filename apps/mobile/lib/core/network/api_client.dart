import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/network/error_mapper.dart';
import 'package:lamma/core/network/request_id.dart';

/// Decodes a JSON response body (`Response.data`) into a domain value.
typedef JsonDecoder<T> = T Function(Object? json);

/// Adds a fresh `x-request-id` to every request so a failure the user reports can be matched to
/// the API's structured logs.
class RequestIdInterceptor extends Interceptor {
  RequestIdInterceptor({String Function()? idGenerator})
    : _idGenerator = idGenerator ?? newRequestId;

  final String Function() _idGenerator;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.putIfAbsent(requestIdHeader, _idGenerator);
    handler.next(options);
  }
}

/// Names the games this app can show (`SUPPORTED_GAMES_HEADER`, LAM-74).
const supportedGamesHeader = 'x-lamma-games';

/// The REST client every repository uses.
///
/// It is the boundary between dio and the rest of the app: callers pass a [JsonDecoder] and get
/// either a domain value or an [AppFailure] — never a `DioException`, a raw `Response`, or a
/// `TypeError` from a body that did not have the expected shape. Keeping that rule in one place
/// is what lets widgets branch on [AppErrorCode] alone.
class ApiClient {
  ApiClient(this._dio);

  /// Builds a client for [baseUrl].
  ///
  /// [authInterceptors] is the slot the auth feature fills (bearer token + refresh on 401); they
  /// run after the request id is set so a retried request keeps its correlation id.
  factory ApiClient.create({
    required String baseUrl,
    List<Interceptor> authInterceptors = const [],
    HttpClientAdapter? adapter,
    List<GameType> games = const [],
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: {
          'accept': 'application/json',
          if (games.isNotEmpty) supportedGamesHeader: games.map((game) => game.wire).join(','),
        },
      ),
    );
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors
      ..add(RequestIdInterceptor())
      ..addAll(authInterceptors);
    return ApiClient(dio);
  }

  final Dio _dio;

  Future<T> get<T>(String path, {required JsonDecoder<T> decode, Map<String, Object?>? query}) =>
      _send(() => _dio.get<Object?>(path, queryParameters: query), decode);

  Future<T> post<T>(String path, {required JsonDecoder<T> decode, Object? body}) =>
      _send(() => _dio.post<Object?>(path, data: body), decode);

  Future<T> put<T>(String path, {required JsonDecoder<T> decode, Object? body}) =>
      _send(() => _dio.put<Object?>(path, data: body), decode);

  Future<T> patch<T>(String path, {required JsonDecoder<T> decode, Object? body}) =>
      _send(() => _dio.patch<Object?>(path, data: body), decode);

  /// POST of a multipart form (a file upload). [onSendProgress] gets the bytes sent and the total.
  Future<T> upload<T>(
    String path, {
    required FormData data,
    required JsonDecoder<T> decode,
    void Function(int sent, int total)? onSendProgress,
  }) => _send(() => _dio.post<Object?>(path, data: data, onSendProgress: onSendProgress), decode);

  /// DELETE; most delete endpoints answer 204, so there is nothing to decode.
  Future<void> delete(String path) => _send(() => _dio.delete<Object?>(path), (_) {});

  /// Closes the underlying connections.
  void close() => _dio.close();

  Future<T> _send<T>(Future<Response<Object?>> Function() request, JsonDecoder<T> decode) async {
    final Response<Object?> response;
    try {
      response = await request();
    } on DioException catch (error) {
      throw mapDioException(error);
    }
    try {
      return decode(response.data);
      // A body that does not match the expected shape is an API/client contract break, not a
      // crash: report it as a typed failure with the request id so it can be traced.
      // ignore: avoid_catching_errors
    } on TypeError catch (error) {
      throw _contractBreak(response, error);
    } on FormatException catch (error) {
      throw _contractBreak(response, error);
    }
  }

  AppFailure _contractBreak(Response<Object?> response, Object error) => AppFailure(
    code: AppErrorCode.unknown,
    message: 'Unexpected response body: $error',
    statusCode: response.statusCode,
    requestId: response.headers.value(requestIdHeader),
  );
}

/// Auth interceptors for [apiClientProvider]. Empty here; the auth feature overrides it with the
/// bearer-token / refresh interceptor, so the network layer never imports auth state.
final authInterceptorsProvider = Provider<List<Interceptor>>((ref) => const []);

/// The app's shared REST client.
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient.create(
    baseUrl: Env.apiUrl,
    authInterceptors: ref.watch(authInterceptorsProvider),
    games: ref.watch(declaredGamesProvider),
  );
  ref.onDispose(client.close);
  return client;
});
