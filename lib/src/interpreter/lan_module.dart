/// **Quds Offline LAN & Mobile Hotspot Networking Module (`quds:lan`)**.
///
/// 100% general-purpose peer-to-peer / host-client networking over local Wi-Fi
/// or Mobile Hotspot with zero internet dependency — usable by ANY `.qapp`
/// (multiplayer card/board/action games, collaborative tools, local chat,
/// classroom apps, or device sync).
///
/// ```quds
/// use quds:lan as lan
///
/// # Host a room on Wi-Fi or Mobile Hotspot
/// info = await lan.host(appId: "my.app", roomName: "Room 1", hostName: "Ali")
///
/// # Join from another device
/// await lan.scan(appId: "my.app")
/// rooms = lan.rooms()
/// ok = await lan.connect(ip: "192.168.43.1", port: 41975)
/// ```
library;

import 'host_bridge.dart';
import 'lan_backend_stub.dart'
    if (dart.library.io) 'lan_backend_io.dart' as lan_impl;

/// Abstract backend interface for `quds:lan` (IO implementation on VM/Mobile/Desktop,
/// safe stub on Web).
abstract class QudsLanBackend {
  Future<List<String>> localIps();
  Future<String> guessGateway();

  Future<Map<String, Object?>> host({
    required String appId,
    required String roomName,
    required String hostName,
    int maxPeers = 8,
    int port = 41975,
    bool discovery = true,
  });

  void setMeta({int? players, int? maxPlayers, String? roomName});

  Future<bool> scan({required String appId, int port = 41975});

  List<Map<String, Object?>> rooms();

  Future<bool> connect({required String ip, int port = 41975});

  bool send({required Map<String, Object?> data, String peerId = ''});

  bool broadcast({required Map<String, Object?> data});

  List<Map<String, Object?>> poll();

  Map<String, Object?> status();

  Future<void> stop();
}

/// Creates the default platform-appropriate `QudsLanBackend`.
QudsLanBackend createDefaultLanBackend() => lan_impl.createPlatformLanBackend();

Object? _sanitizeJson(Object? v) {
  if (v == null || v is bool || v is num || v is String) return v;
  if (v is List) return [for (final x in v) _sanitizeJson(x)];
  if (v is Map) {
    return {for (final e in v.entries) '${e.key}': _sanitizeJson(e.value)};
  }
  return '$v';
}

Map<String, Object?> _asStringMap(Object? raw) {
  if (raw is Map) {
    return {for (final e in raw.entries) '${e.key}': _sanitizeJson(e.value)};
  }
  return <String, Object?>{'value': _sanitizeJson(raw)};
}

/// Builds the built-in general-purpose `quds:lan` host module.
QudsHostModule buildQudsLanModule({QudsLanBackend? backend}) {
  final be = backend ?? createDefaultLanBackend();
  final b = QudsHostModuleBuilder('quds:lan');

  b.function(
    'localIps',
    (pos, named, _) => be.localIps(),
    documentation:
        'Returns local IPv4 addresses sorted with Mobile Hotspot and Wi-Fi LAN subnets first.',
  );

  b.function(
    'guessGateway',
    (pos, named, _) => be.guessGateway(),
    documentation:
        'Guesses the probable Mobile Hotspot host gateway IPv4 address (e.g. 192.168.43.1).',
  );

  b.function(
    'host',
    (pos, named, _) => be.host(
      appId: '${named['appId'] ?? (pos.isNotEmpty ? pos[0] : 'quds.lan')}',
      roomName: '${named['roomName'] ?? (pos.length > 1 ? pos[1] : 'LAN Room')}',
      hostName: '${named['hostName'] ?? (pos.length > 2 ? pos[2] : 'Host')}',
      maxPeers: ((named['maxPeers'] ?? named['maxPlayers'] ?? 8) as num).toInt(),
      port: ((named['port'] ?? 41975) as num).toInt(),
      discovery: named['discovery'] != false,
    ),
    documentation:
        'Starts a local offline WebSocket host + UDP/HTTP discovery beacon on Wi-Fi LAN or Mobile Hotspot.',
  );

  b.function(
    'setMeta',
    (pos, named, _) {
      be.setMeta(
        players: named['players'] is num ? (named['players'] as num).toInt() : null,
        maxPlayers: named['maxPlayers'] is num
            ? (named['maxPlayers'] as num).toInt()
            : null,
        roomName: named['roomName'] != null ? '${named['roomName']}' : null,
      );
      return true;
    },
    documentation: 'Updates advertised LAN room metadata for discovery beacons.',
  );

  b.function(
    'scan',
    (pos, named, _) => be.scan(
      appId: '${named['appId'] ?? (pos.isNotEmpty ? pos[0] : 'quds.lan')}',
      port: ((named['port'] ?? 41975) as num).toInt(),
    ),
    documentation:
        'Scans the local Wi-Fi LAN and Mobile Hotspot gateway (.1) for active host rooms matching appId.',
  );

  b.function(
    'rooms',
    (pos, named, _) => be.rooms(),
    documentation: 'Returns the list of currently discovered LAN/Hotspot rooms.',
  );

  b.function(
    'connect',
    (pos, named, _) {
      final ip = '${named['ip'] ?? (pos.isNotEmpty ? pos[0] : '')}';
      final port = ((named['port'] ?? (pos.length > 1 ? pos[1] : 41975)) as num).toInt();
      return be.connect(ip: ip, port: port);
    },
    documentation: 'Connects as a client to a LAN/Hotspot host at ws://ip:port.',
  );

  b.function(
    'send',
    (pos, named, _) {
      final raw = named.containsKey('data')
          ? named['data']
          : (pos.isNotEmpty ? pos[0] : const <String, Object?>{});
      final peerId = '${named['peerId'] ?? (pos.length > 1 ? pos[1] : '')}';
      return be.send(data: _asStringMap(raw), peerId: peerId);
    },
    documentation:
        'Sends a JSON message: from Host to specific peerId (or broadcast if empty), or from Client to Host.',
  );

  b.function(
    'broadcast',
    (pos, named, _) {
      final raw = named.containsKey('data')
          ? named['data']
          : (pos.isNotEmpty ? pos[0] : const <String, Object?>{});
      return be.broadcast(data: _asStringMap(raw));
    },
    documentation: 'Broadcasts a JSON message from Host to all connected peers.',
  );

  b.function(
    'poll',
    (pos, named, _) => be.poll(),
    documentation:
        'Drains and returns queued incoming LAN events (peer_joined, peer_left, message, connected, disconnected).',
  );

  b.function(
    'status',
    (pos, named, _) => be.status(),
    documentation:
        'Returns current LAN session status (role, connected, ip, port, peerCount, peers).',
  );

  b.function(
    'stop',
    (pos, named, _) async {
      await be.stop();
      return true;
    },
    documentation:
        'Closes all active LAN host servers, client WebSockets, and UDP discovery sockets.',
  );

  return b.build();
}
