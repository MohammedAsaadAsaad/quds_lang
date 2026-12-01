/// Pure-Dart in-memory HTTP integration test client (`QudsWebTestClient`) for
/// testing [QudsWebEngine] routes, guards, templates, auth, multipart uploads,
/// cookies, and Framed RPC endpoints without opening a network TCP port.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'rpc_bridge.dart';
import 'web_engine.dart';
import 'web_types.dart';

/// Ergonomic response wrapper returned by [QudsWebTestClient].
class QudsTestResponse {
  const QudsTestResponse(this.raw);

  final QudsWebResponse raw;

  int get statusCode => raw.statusCode;
  String get contentType => raw.contentType;
  Map<String, String> get headers => raw.headers;
  String get text => raw.bodyText;
  Uint8List get bytes => raw.buildBodyBytes();

  String? header(String name) => raw.headers[name.toLowerCase()];

  Object? json() => jsonDecode(text);

  Map<String, Object?> jsonMap() =>
      (jsonDecode(text) as Map).cast<String, Object?>();
}

/// In-memory HTTP test client bound to a [QudsWebEngine] with an automatic
/// cookie jar, optional default Bearer JWT, multipart form builder, and
/// Framed RPC helper.
class QudsWebTestClient {
  QudsWebTestClient(
    this.engine, {
    this.remoteAddress = '127.0.0.1',
  });

  final QudsWebEngine engine;
  final String remoteAddress;
  final Map<String, String> cookies = {};
  final Map<String, String> defaultHeaders = {};

  /// Sets or clears the `Authorization: Bearer <token>` header for subsequent requests.
  void setBearerToken(String? token) {
    if (token == null || token.isEmpty) {
      defaultHeaders.remove('authorization');
    } else {
      defaultHeaders['authorization'] = 'Bearer $token';
    }
  }

  /// Sets an `Accept-Language` default header for subsequent requests.
  void setLocaleHeader(String acceptLanguage) {
    defaultHeaders['accept-language'] = acceptLanguage;
  }

  void clearCookies() => cookies.clear();

  Future<QudsTestResponse> get(
    String pathAndQuery, {
    Map<String, String> headers = const {},
  }) =>
      send('GET', pathAndQuery, headers: headers);

  Future<QudsTestResponse> post(
    String pathAndQuery, {
    Object? jsonBody,
    Map<String, String>? formFields,
    String? rawBody,
    Uint8List? bodyBytes,
    Map<String, String> headers = const {},
  }) =>
      send(
        'POST',
        pathAndQuery,
        jsonBody: jsonBody,
        formFields: formFields,
        rawBody: rawBody,
        bodyBytes: bodyBytes,
        headers: headers,
      );

  Future<QudsTestResponse> put(
    String pathAndQuery, {
    Object? jsonBody,
    Map<String, String> headers = const {},
  }) =>
      send('PUT', pathAndQuery, jsonBody: jsonBody, headers: headers);

  Future<QudsTestResponse> patch(
    String pathAndQuery, {
    Object? jsonBody,
    Map<String, String> headers = const {},
  }) =>
      send('PATCH', pathAndQuery, jsonBody: jsonBody, headers: headers);

  Future<QudsTestResponse> delete(
    String pathAndQuery, {
    Map<String, String> headers = const {},
  }) =>
      send('DELETE', pathAndQuery, headers: headers);

  /// Sends a `multipart/form-data` request containing text [fields] and
  /// uploaded binary [files] (`fieldName`, `filename`, `bytes`, `contentType`).
  Future<QudsTestResponse> postMultipart(
    String pathAndQuery, {
    Map<String, String> fields = const {},
    List<({String field, String filename, Uint8List bytes, String contentType})>
        files = const [],
    Map<String, String> headers = const {},
  }) {
    const boundary = '----QudsTestBoundary7f3a9c';
    final builder = BytesBuilder(copy: false);

    fields.forEach((name, value) {
      builder.add(utf8.encode('--$boundary\r\n'));
      builder.add(utf8.encode(
        'Content-Disposition: form-data; name="$name"\r\n\r\n$value\r\n',
      ));
    });
    for (final f in files) {
      builder.add(utf8.encode('--$boundary\r\n'));
      builder.add(utf8.encode(
        'Content-Disposition: form-data; name="${f.field}"; filename="${f.filename}"\r\n'
        'Content-Type: ${f.contentType}\r\n\r\n',
      ));
      builder.add(f.bytes);
      builder.add(utf8.encode('\r\n'));
    }
    builder.add(utf8.encode('--$boundary--\r\n'));

    return send(
      'POST',
      pathAndQuery,
      bodyBytes: builder.toBytes(),
      headers: {
        ...headers,
        'content-type': 'multipart/form-data; boundary=$boundary',
      },
    );
  }

  /// Sends a length-prefixed binary Framed RPC call to `/rpc/<service>/<method>`
  /// and decodes the response payload + `grpc-status`.
  Future<({String grpcStatus, Object? payload, QudsTestResponse raw})> callRpc(
    String service,
    String method,
    Map<String, Object?> payload, {
    Map<String, String> headers = const {},
  }) async {
    final encoded = QudsRpcFrameCodec.encodeJsonFrame(payload);
    final res = await send(
      'POST',
      '/rpc/$service/$method',
      bodyBytes: encoded,
      headers: {
        ...headers,
        'content-type': 'application/grpc-web+json',
      },
    );
    final frames = QudsRpcFrameCodec.decodeFrames(res.bytes);
    Object? decoded;
    for (final f in frames) {
      if ((f.flags & QudsRpcFrameCodec.flagTrailer) == 0 &&
          f.payload.isNotEmpty) {
        decoded = jsonDecode(utf8.decode(f.payload));
      }
    }
    return (
      grpcStatus: res.header('grpc-status') ?? '0',
      payload: decoded,
      raw: res,
    );
  }

  /// Dispatches a raw HTTP request directly through [engine.handle] without
  /// touching any TCP socket.
  Future<QudsTestResponse> send(
    String method,
    String pathAndQuery, {
    Object? jsonBody,
    Map<String, String>? formFields,
    String? rawBody,
    Uint8List? bodyBytes,
    Map<String, String> headers = const {},
  }) async {
    final uri = Uri.parse(
      pathAndQuery.startsWith('/')
          ? 'http://test.local$pathAndQuery'
          : 'http://test.local/$pathAndQuery',
    );
    final mergedHeaders = <String, String>{
      for (final e in defaultHeaders.entries) e.key.toLowerCase(): e.value,
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    };

    var effectiveRawBody = rawBody ?? '';
    Uint8List? effectiveBytes = bodyBytes;

    if (jsonBody != null) {
      effectiveRawBody = jsonEncode(jsonBody);
      mergedHeaders.putIfAbsent('content-type', () => 'application/json');
    } else if (formFields != null) {
      effectiveRawBody = formFields.entries
          .map((e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
          .join('&');
      mergedHeaders.putIfAbsent(
          'content-type', () => 'application/x-www-form-urlencoded');
    }

    final req = QudsWebRequest(
      method: method.toUpperCase(),
      path: uri.path.isEmpty ? '/' : uri.path,
      queryParams: uri.queryParameters,
      headers: mergedHeaders,
      cookies: Map<String, String>.from(cookies),
      rawBody: effectiveRawBody,
      bodyBytes: effectiveBytes,
      remoteAddress: remoteAddress,
    );

    final resp = await engine.handle(req);
    for (final c in resp.setCookies) {
      if (c.maxAge == 0) {
        cookies.remove(c.name);
      } else {
        cookies[c.name] = c.value;
      }
    }
    return QudsTestResponse(resp);
  }
}
