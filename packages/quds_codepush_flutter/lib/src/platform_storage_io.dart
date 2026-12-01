import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/web_server.dart';

QudsCodePushStorage createDefaultCodePushStorage({
  required String appId,
  String? directoryPath,
}) {
  final safeApp = appId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final path = directoryPath != null && directoryPath.isNotEmpty
      ? directoryPath
      : '${Directory.systemTemp.path}/quds_codepush_$safeApp';
  return QudsFileCodePushStorage(path);
}

QudsCodePushTransport createDefaultCodePushTransport(Uri serverUrl) =>
    QudsHttpCodePushTransport(baseUri: serverUrl);
