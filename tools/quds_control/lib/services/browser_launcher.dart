/// Cross-platform system browser launcher & browsable URL resolver for
/// `Quds Web Control`.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/panel_node.dart';

/// Resolves a directly browsable HTTP URL for [server] managed by [node].
///
/// Wildcard bind addresses (`0.0.0.0`, `::`, empty) are mapped to the host of
/// [node.baseUrl] (or `127.0.0.1` for local panels). Similarly, if the server
/// listens on loopback (`127.0.0.1` / `localhost`) on a remote node, we prefer
/// the node's reachable host if it isn't loopback.
String resolveBrowsableServerUrl(
  QudsControlNode node,
  QudsManagedServer server, {
  String path = '',
}) {
  final nodeUri = Uri.tryParse(node.baseUrl);
  final nodeHost = (nodeUri?.host ?? '').trim();
  final rawHost = server.host.trim();

  bool isWildcard(String h) =>
      h.isEmpty || h == '0.0.0.0' || h == '::' || h == '[::]' || h == '*';
  bool isLoopback(String h) =>
      h == '127.0.0.1' ||
      h.toLowerCase() == 'localhost' ||
      h == '::1' ||
      h == '[::1]';

  String host;
  if (isWildcard(rawHost)) {
    host =
        nodeHost.isNotEmpty && !isWildcard(nodeHost) ? nodeHost : '127.0.0.1';
  } else if (isLoopback(rawHost) &&
      nodeHost.isNotEmpty &&
      !isLoopback(nodeHost) &&
      !isWildcard(nodeHost)) {
    host = nodeHost;
  } else {
    host = rawHost;
  }

  final formattedHost =
      host.contains(':') && !host.startsWith('[') ? '[$host]' : host;
  final cleanPath =
      path.isEmpty ? '' : (path.startsWith('/') ? path : '/$path');
  return 'http://$formattedHost:${server.port}$cleanPath';
}

/// Opens [url] in the OS default web browser (Windows, macOS, Linux, Android).
Future<bool> openUrlInSystemBrowser(String url) async {
  if (kIsWeb) return false;
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return false;
  }

  if (Platform.isAndroid) {
    try {
      const ch = MethodChannel('quds_control/browser');
      final ok = await ch.invokeMethod<bool>('openUrl', {'url': url});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  try {
    if (Platform.isWindows) {
      try {
        await Process.start(
          'rundll32.exe',
          ['url.dll,FileProtocolHandler', url],
          mode: ProcessStartMode.detached,
        );
        return true;
      } catch (_) {
        await Process.start(
          'explorer.exe',
          [url],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    }
    if (Platform.isMacOS) {
      await Process.start('open', [url], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isLinux) {
      await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
      return true;
    }
  } catch (_) {}
  return false;
}

/// Promotes or stops the Android Foreground Service keeping embedded local
/// `QudsHttpServer` instances responsive while the user browses in an external
/// browser (preventing Android / Samsung One UI Cached Apps Freezer stalls).
Future<bool> setAndroidWebForegroundService({
  required bool running,
  String url = '',
}) async {
  if (kIsWeb || !Platform.isAndroid) return false;
  try {
    const ch = MethodChannel('quds_control/browser');
    if (running) {
      final ok =
          await ch.invokeMethod<bool>('startForegroundServer', {'url': url});
      return ok == true;
    } else {
      final ok = await ch.invokeMethod<bool>('stopForegroundServer');
      return ok == true;
    }
  } catch (_) {
    return false;
  }
}

/// Opens [url] in the default browser or falls back to copying it to clipboard,
/// displaying a concise bilingual confirmation snackbar.
Future<void> openOrCopyUrlInBrowser(
  BuildContext context, {
  required String url,
  required bool isArabic,
}) async {
  final opened = await openUrlInSystemBrowser(url);
  if (!opened) {
    await Clipboard.setData(ClipboardData(text: url));
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF047857),
        content: Text(
          opened
              ? (isArabic
                  ? 'تم فتح الموقع في المتصفح: $url'
                  : 'Opened in browser: $url')
              : (isArabic
                  ? 'تم نسخ رابط الموقع: $url — الصقه في المتصفح'
                  : 'Copied site URL: $url — paste in your browser'),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
}
