/// Shareable URL fragment codec (`#code=...`) for QudsPad snippets.
///
/// Pure Dart (zero `dart:io`) — encodes Quds source into compact base64url
/// fragments so users can share runnable links without any backend database.
library;

import 'dart:convert';

/// Encodes [source] into a URL-safe `#code=...` fragment value.
String encodeQudsPadShareCode(String source) {
  final bytes = utf8.encode(source);
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Decodes a URL-safe `#code=...` fragment back into Quds source, or `null`
/// if malformed or absent.
String? decodeQudsPadShareCode(String? encoded) {
  if (encoded == null || encoded.trim().isEmpty) return null;
  try {
    var normalized = encoded.trim();
    final mod = normalized.length % 4;
    if (mod == 2) {
      normalized += '==';
    } else if (mod == 3) {
      normalized += '=';
    } else if (mod == 1) {
      return null;
    }
    final bytes = base64Url.decode(normalized);
    return utf8.decode(bytes);
  } catch (_) {
    return null;
  }
}

/// Extracts `code` from a URI fragment (`#code=...`) or query (`?code=...`).
String? extractShareCodeFromUri(Uri uri) {
  if (uri.fragment.isNotEmpty) {
    final frag =
        uri.fragment.startsWith('/') ? uri.fragment.substring(1) : uri.fragment;
    for (final part in frag.split('&')) {
      final eq = part.indexOf('=');
      if (eq > 0 && part.substring(0, eq) == 'code') {
        return decodeQudsPadShareCode(
          Uri.decodeComponent(part.substring(eq + 1)),
        );
      }
    }
  }
  final q = uri.queryParameters['code'];
  if (q != null && q.isNotEmpty) {
    return decodeQudsPadShareCode(q);
  }
  return null;
}

/// Builds a full shareable URL pointing to [baseUri] with `#code=<encoded>`.
String buildQudsPadShareUrl(Uri baseUri, String source) {
  final clean = baseUri.replace(query: '', fragment: '');
  final encoded = encodeQudsPadShareCode(source);
  return '${clean.toString().replaceAll('#', '')}#code=$encoded';
}
