import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A minimal fake [HttpClientAdapter] - lets tests drive [ApiClient]'s
/// real request/response/error-mapping logic without any actual network
/// I/O. `handler` is called with the just-sent [RequestOptions] and
/// returns the canned status code + JSON body to respond with.
class FakeHttpClientAdapter implements HttpClientAdapter {
  FakeHttpClientAdapter(this.handler);

  final (int statusCode, Object? body) Function(RequestOptions options) handler;

  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    final (statusCode, body) = handler(options);
    final bytes = utf8.encode(jsonEncode(body));

    if (statusCode >= 400) {
      // Mirrors what Dio itself does for a non-2xx response: the ONLY
      // way `ApiClient` should ever see this is as a `DioException`
      // (`validateStatus` defaults to "2xx/3xx only") - constructing it
      // here directly is what a fake transport layer that skips Dio's
      // real HTTP stack has to do to stay faithful to that contract.
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: statusCode, data: body),
        type: DioExceptionType.badResponse,
      );
    }

    return ResponseBody.fromBytes(
      bytes,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
