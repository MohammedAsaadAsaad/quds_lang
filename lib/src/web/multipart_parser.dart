/// Pure-Dart `multipart/form-data` upload parser and HTTP byte-range (`Range`)
/// parser for streaming partial content (`206 Partial Content`).
library;

import 'dart:convert';
import 'dart:typed_data';

/// Single uploaded file extracted from a `multipart/form-data` HTTP body.
class QudsUploadedFile {
  const QudsUploadedFile({
    required this.fieldName,
    required this.filename,
    required this.contentType,
    required this.bytes,
  });

  final String fieldName;
  final String filename;
  final String contentType;
  final Uint8List bytes;

  int get size => bytes.length;

  /// Safe base filename stripped of any directory components.
  String get safeFilename {
    final clean = filename.replaceAll('\\', '/').split('/').last.trim();
    return clean.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  String get extension {
    final dot = safeFilename.lastIndexOf('.');
    return dot >= 0 ? safeFilename.substring(dot + 1).toLowerCase() : '';
  }

  String readAsString() => utf8.decode(bytes, allowMalformed: true);
}

/// Result of parsing a `multipart/form-data` request body.
class QudsMultipartResult {
  const QudsMultipartResult({
    required this.fields,
    required this.files,
  });

  final Map<String, String> fields;
  final List<QudsUploadedFile> files;
}

/// Pure-Dart RFC 7578 `multipart/form-data` parser with size/count caps.
class QudsMultipartParser {
  const QudsMultipartParser._();

  static String? extractBoundary(String contentType) {
    final lower = contentType.toLowerCase();
    if (!lower.contains('multipart/form-data')) return null;
    final match =
        RegExp(r'boundary\s*=\s*(?:"([^"]+)"|([^;\s]+))', caseSensitive: false)
            .firstMatch(contentType);
    if (match == null) return null;
    return (match.group(1) ?? match.group(2))?.trim();
  }

  static QudsMultipartResult parse({
    required String contentType,
    required Uint8List bodyBytes,
    int maxFiles = 32,
    int maxFileSizeBytes = 25 * 1024 * 1024,
  }) {
    final boundary = extractBoundary(contentType);
    if (boundary == null || boundary.isEmpty || bodyBytes.isEmpty) {
      return const QudsMultipartResult(fields: {}, files: []);
    }

    final fields = <String, String>{};
    final files = <QudsUploadedFile>[];

    final delim = utf8.encode('--$boundary');
    final crlfCrlf = const <int>[13, 10, 13, 10];
    final positions = _findAllOccurrences(bodyBytes, delim);
    if (positions.length < 2) {
      return const QudsMultipartResult(fields: {}, files: []);
    }

    for (var i = 0; i < positions.length - 1; i++) {
      var partStart = positions[i] + delim.length;
      final partEndRaw = positions[i + 1];
      if (partStart >= bodyBytes.length) break;

      // Closing boundary `--boundary--`
      if (partStart + 1 < bodyBytes.length &&
          bodyBytes[partStart] == 45 &&
          bodyBytes[partStart + 1] == 45) {
        break;
      }

      // Skip leading CRLF or LF right after boundary.
      if (partStart + 1 < partEndRaw &&
          bodyBytes[partStart] == 13 &&
          bodyBytes[partStart + 1] == 10) {
        partStart += 2;
      } else if (partStart < partEndRaw && bodyBytes[partStart] == 10) {
        partStart += 1;
      }

      // Trim trailing CRLF or LF right before next boundary.
      var partEnd = partEndRaw;
      if (partEnd >= 2 &&
          bodyBytes[partEnd - 2] == 13 &&
          bodyBytes[partEnd - 1] == 10) {
        partEnd -= 2;
      } else if (partEnd >= 1 && bodyBytes[partEnd - 1] == 10) {
        partEnd -= 1;
      }
      if (partStart >= partEnd) continue;

      final headerSep = _indexOfBytes(bodyBytes, crlfCrlf, partStart, partEnd);
      if (headerSep < 0) continue;

      final headerText = utf8.decode(bodyBytes.sublist(partStart, headerSep),
          allowMalformed: true);
      final dataStart = headerSep + 4;
      final partBytes =
          Uint8List.fromList(bodyBytes.sublist(dataStart, partEnd));

      final partHeaders = <String, String>{};
      for (final line in headerText.split('\r\n')) {
        final colon = line.indexOf(':');
        if (colon <= 0) continue;
        partHeaders[line.substring(0, colon).trim().toLowerCase()] =
            line.substring(colon + 1).trim();
      }

      final disp = partHeaders['content-disposition'] ?? '';
      final fieldName = _extractDispParam(disp, 'name');
      if (fieldName == null || fieldName.isEmpty) continue;
      final filename = _extractDispParam(disp, 'filename');

      if (filename != null) {
        if (files.length >= maxFiles) {
          throw FormatException(
              'Exceeded maximum uploaded files limit ($maxFiles).');
        }
        if (partBytes.length > maxFileSizeBytes) {
          throw FormatException(
            'Uploaded file "$filename" exceeds limit of $maxFileSizeBytes bytes.',
          );
        }
        files.add(QudsUploadedFile(
          fieldName: fieldName,
          filename: filename,
          contentType:
              partHeaders['content-type'] ?? 'application/octet-stream',
          bytes: partBytes,
        ));
      } else {
        fields[fieldName] = utf8.decode(partBytes, allowMalformed: true);
      }
    }

    return QudsMultipartResult(fields: fields, files: files);
  }

  static String? _extractDispParam(String disp, String key) {
    final m =
        RegExp('$key\\s*=\\s*(?:"([^"]*)"|([^;\\s]+))', caseSensitive: false)
            .firstMatch(disp);
    if (m == null) return null;
    return m.group(1) ?? m.group(2);
  }

  static List<int> _findAllOccurrences(Uint8List haystack, List<int> needle) {
    final out = <int>[];
    var idx = 0;
    while (idx <= haystack.length - needle.length) {
      final found = _indexOfBytes(haystack, needle, idx, haystack.length);
      if (found < 0) break;
      out.add(found);
      idx = found + needle.length;
    }
    return out;
  }

  static int _indexOfBytes(
    Uint8List haystack,
    List<int> needle,
    int start,
    int end,
  ) {
    final limit = end - needle.length;
    for (var i = start; i <= limit; i++) {
      var ok = true;
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return i;
    }
    return -1;
  }
}

/// Parsed single inclusive byte range `[start..end]` for `206 Partial Content`.
class QudsByteRange {
  const QudsByteRange({
    required this.start,
    required this.end,
    required this.totalLength,
  });

  final int start;
  final int end;
  final int totalLength;

  int get length => end - start + 1;
  String get contentRangeHeader => 'bytes $start-$end/$totalLength';

  /// Parses an HTTP `Range: bytes=start-end` header against [totalLength].
  /// Returns `null` when no range header is present.
  /// Throws [RangeError] if the requested range is unsatisfiable (`416`).
  static QudsByteRange? parse(String? rangeHeader, int totalLength) {
    if (rangeHeader == null || rangeHeader.trim().isEmpty) return null;
    final trimmed = rangeHeader.trim().toLowerCase();
    if (!trimmed.startsWith('bytes=')) return null;
    final spec = trimmed.substring(6).split(',').first.trim();
    final dash = spec.indexOf('-');
    if (dash < 0) throw RangeError('Malformed Range header');
    if (totalLength <= 0) throw RangeError('Empty resource');

    final startStr = spec.substring(0, dash).trim();
    final endStr = spec.substring(dash + 1).trim();

    int start;
    int end;
    if (startStr.isEmpty) {
      // Suffix range: bytes=-500 (last 500 bytes)
      final suffix = int.tryParse(endStr);
      if (suffix == null || suffix <= 0) {
        throw RangeError('Invalid suffix range');
      }
      start = (totalLength - suffix).clamp(0, totalLength - 1);
      end = totalLength - 1;
    } else {
      final parsedStart = int.tryParse(startStr);
      if (parsedStart == null ||
          parsedStart < 0 ||
          parsedStart >= totalLength) {
        throw RangeError('Range start out of bounds');
      }
      start = parsedStart;
      if (endStr.isEmpty) {
        end = totalLength - 1;
      } else {
        final parsedEnd = int.tryParse(endStr);
        if (parsedEnd == null || parsedEnd < start) {
          throw RangeError('Range end out of bounds');
        }
        end = parsedEnd >= totalLength ? totalLength - 1 : parsedEnd;
      }
    }
    return QudsByteRange(start: start, end: end, totalLength: totalLength);
  }
}
