import 'package:quds/interpreter.dart';

import 'platform_storage_stub.dart'
    if (dart.library.io) 'platform_storage_io.dart' as impl;

/// Creates the default persistent storage for the current platform
/// (atomic temp+rename filesystem storage on Android/iOS/Desktop,
/// in-memory storage on Web).
QudsCodePushStorage createDefaultCodePushStorage({
  required String appId,
  String? directoryPath,
}) =>
    impl.createDefaultCodePushStorage(
      appId: appId,
      directoryPath: directoryPath,
    );

/// Creates the default HTTP transport for [serverUrl] with HTTP `Range`
/// resumable downloads and Delta patch support.
QudsCodePushTransport createDefaultCodePushTransport(Uri serverUrl) =>
    impl.createDefaultCodePushTransport(serverUrl);
