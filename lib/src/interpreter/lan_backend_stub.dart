import 'lan_module.dart';

class _StubLanBackend implements QudsLanBackend {
  @override
  Future<List<String>> localIps() async => const <String>[];

  @override
  Future<String> guessGateway() async => '';

  @override
  Future<Map<String, Object?>> host({
    required String appId,
    required String roomName,
    required String hostName,
    int maxPeers = 8,
    int port = 41975,
    bool discovery = true,
  }) async =>
      const {'ok': false, 'error': 'LAN sockets unavailable on Web'};

  @override
  void setMeta({int? players, int? maxPlayers, String? roomName}) {}

  @override
  Future<bool> scan({required String appId, int port = 41975}) async => false;

  @override
  List<Map<String, Object?>> rooms() => const <Map<String, Object?>>[];

  @override
  Future<bool> connect({required String ip, int port = 41975}) async => false;

  @override
  bool send({required Map<String, Object?> data, String peerId = ''}) => false;

  @override
  bool broadcast({required Map<String, Object?> data}) => false;

  @override
  List<Map<String, Object?>> poll() => const <Map<String, Object?>>[];

  @override
  Map<String, Object?> status() => const {
        'role': 'none',
        'connected': false,
        'ip': '',
        'port': 0,
        'peerCount': 0,
        'peers': <String>[],
      };

  @override
  Future<void> stop() async {}
}

QudsLanBackend createPlatformLanBackend() => _StubLanBackend();
