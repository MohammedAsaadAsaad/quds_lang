/// Pure-Dart length-prefixed Binary Framed RPC service registry and wire codec
/// (`5-byte header: 1-byte flags + 4-byte big-endian length + payload`)
/// compatible with `application/grpc-web+json` and `application/quds-rpc+json`
/// transports over HTTP/1.1 and HTTP/2 proxies.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'web_types.dart';

typedef QudsRpcUnaryHandler = FutureOr<Object?> Function(
  Map<String, Object?> payload,
  QudsWebRequest request,
);

/// Binary length-prefixed framing codec (`[flags:1][length:4 BE][payload:N]`).
class QudsRpcFrameCodec {
  const QudsRpcFrameCodec._();

  static const int flagData = 0x00;
  static const int flagTrailer = 0x80;

  static Uint8List encodeFrame(Uint8List payload, {int flags = flagData}) {
    final out = Uint8List(5 + payload.length);
    out[0] = flags & 0xff;
    final bd = ByteData.sublistView(out);
    bd.setUint32(1, payload.length, Endian.big);
    out.setRange(5, out.length, payload);
    return out;
  }

  static Uint8List encodeJsonFrame(Object? data) =>
      encodeFrame(Uint8List.fromList(utf8.encode(jsonEncode(data))));

  static Uint8List encodeTrailerFrame(Map<String, String> trailers) {
    final buf = StringBuffer();
    trailers.forEach((k, v) => buf.write('$k:$v\r\n'));
    return encodeFrame(
      Uint8List.fromList(utf8.encode(buf.toString())),
      flags: flagTrailer,
    );
  }

  /// Decodes all frames from a length-prefixed binary RPC message.
  static List<({int flags, Uint8List payload})> decodeFrames(Uint8List bytes) {
    final frames = <({int flags, Uint8List payload})>[];
    var offset = 0;
    while (offset + 5 <= bytes.length) {
      final flags = bytes[offset];
      final bd = ByteData.sublistView(bytes, offset, offset + 5);
      final len = bd.getUint32(1, Endian.big);
      offset += 5;
      if (offset + len > bytes.length) {
        throw const FormatException('Truncated RPC frame payload.');
      }
      frames.add((
        flags: flags,
        payload: Uint8List.fromList(bytes.sublist(offset, offset + len)),
      ));
      offset += len;
    }
    return frames;
  }
}

/// Registry for binary-framed RPC services mounted under `/rpc/<Service>/<Method>`.
class QudsRpcRegistry {
  final Map<String, QudsRpcUnaryHandler> _methods = {};

  void register(
    String service,
    String method,
    QudsRpcUnaryHandler handler,
  ) {
    final key = '${service.trim()}/${method.trim()}';
    _methods[key] = handler;
  }

  bool get isEmpty => _methods.isEmpty;

  List<String> get registeredMethods => _methods.keys.toList()..sort();

  /// Dispatches a framed RPC request matching `/rpc/<Service>/<Method>` or
  /// returns `null` if [request.path] does not target a registered RPC method.
  Future<QudsWebResponse?> dispatch(QudsWebRequest request) async {
    if (!request.path.startsWith('/rpc/')) return null;
    final key = request.path.substring(5).replaceAll(RegExp(r'^/+|/+$'), '');
    final handler = _methods[key];
    final res = QudsWebResponse(contentType: 'application/grpc-web+json');

    if (handler == null) {
      res.statusCode = 200;
      res.headers['grpc-status'] = '12'; // UNIMPLEMENTED
      res.headers['grpc-message'] =
          Uri.encodeComponent('Unknown RPC method "$key"');
      final trailer = QudsRpcFrameCodec.encodeTrailerFrame({
        'grpc-status': '12',
        'grpc-message': 'Unknown RPC method "$key"',
      });
      res.setBodyBytes(trailer, contentType: 'application/grpc-web+json');
      return res;
    }

    try {
      final payload = _decodeRequestPayload(request);
      final result = await handler(payload, request);
      final dataFrame = QudsRpcFrameCodec.encodeJsonFrame(result ?? const {});
      final trailerFrame = QudsRpcFrameCodec.encodeTrailerFrame({
        'grpc-status': '0',
      });
      final combined = Uint8List(dataFrame.length + trailerFrame.length)
        ..setRange(0, dataFrame.length, dataFrame)
        ..setRange(dataFrame.length, dataFrame.length + trailerFrame.length,
            trailerFrame);

      res.statusCode = 200;
      res.headers['grpc-status'] = '0';
      res.setBodyBytes(combined, contentType: 'application/grpc-web+json');
      return res;
    } catch (e) {
      res.statusCode = 200;
      res.headers['grpc-status'] = '13'; // INTERNAL
      res.headers['grpc-message'] = Uri.encodeComponent('$e');
      final trailerFrame = QudsRpcFrameCodec.encodeTrailerFrame({
        'grpc-status': '13',
        'grpc-message': '$e',
      });
      res.setBodyBytes(trailerFrame, contentType: 'application/grpc-web+json');
      return res;
    }
  }

  Map<String, Object?> _decodeRequestPayload(QudsWebRequest request) {
    final ct = (request.header('content-type') ?? '').toLowerCase();
    if (ct.contains('grpc-web') || ct.contains('quds-rpc')) {
      if (request.bodyBytes.isEmpty) return const {};
      final frames = QudsRpcFrameCodec.decodeFrames(request.bodyBytes);
      for (final f in frames) {
        if ((f.flags & QudsRpcFrameCodec.flagTrailer) == 0 &&
            f.payload.isNotEmpty) {
          final dec = jsonDecode(utf8.decode(f.payload));
          if (dec is Map) return dec.cast<String, Object?>();
        }
      }
      return const {};
    }
    if (request.jsonBody is Map) {
      return (request.jsonBody as Map).cast<String, Object?>();
    }
    return const {};
  }
}
