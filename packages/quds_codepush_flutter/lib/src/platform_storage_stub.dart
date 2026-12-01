import 'dart:typed_data';

import 'package:quds/interpreter.dart';

QudsCodePushStorage createDefaultCodePushStorage({
  required String appId,
  String? directoryPath,
}) =>
    QudsMemoryCodePushStorage();

QudsCodePushTransport createDefaultCodePushTransport(Uri serverUrl) =>
    _WebFallbackTransport();

class _WebFallbackTransport implements QudsCodePushTransport {
  @override
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  }) async =>
      const QudsCodePushCheckResponse(updateAvailable: false);

  @override
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  }) async =>
      Uint8List(0);

  @override
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  }) async =>
      null;

  @override
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  }) async {}
}
