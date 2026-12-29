import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Discovered LAN / Hotspot Host Room announced over UDP broadcast or direct
/// Hotspot gateway unicast probe.
class LanDiscoveredRoom {
  const LanDiscoveredRoom({
    required this.roomName,
    required this.hostName,
    required this.ip,
    required this.port,
    required this.players,
    required this.maxPlayers,
    required this.gameId,
    required this.lastSeenMs,
  });

  final String roomName;
  final String hostName;
  final String ip;
  final int port;
  final int players;
  final int maxPlayers;
  final String gameId;
  final int lastSeenMs;

  String get address => '$ip:$port';
}

/// Reusable, 100% offline Wi-Fi LAN & Android/iOS Hotspot Multiplayer Transport.
///
/// - **Host Mode**: Opens a local `HttpServer` + WebSocket hub (`ws://ip:port`)
///   and broadcasts UDP discovery beacons on port `41974` + replies instantly
///   to client UDP `DISCOVER` probes (works even on Personal Hotspots!).
/// - **Client Mode**: Scans UDP `41974` + probes both `255.255.255.255` and
///   subnet gateway `.1` (Android Hotspot host IP!), and connects via WebSocket
///   with full-duplex JSON messaging.
class QudsLanTransport {
  QudsLanTransport({
    this.gameId = 'quds_hand_v1',
    this.discoveryPort = 41974,
    this.defaultWsPort = 41975,
  });

  final String gameId;
  final int discoveryPort;
  final int defaultWsPort;

  // Host resources
  HttpServer? _server;
  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;
  final Map<String, WebSocket> _clients = <String, WebSocket>{};
  int _clientSeq = 0;

  // Client resources
  WebSocket? _clientWs;
  RawDatagramSocket? _scanSocket;
  Timer? _scanTimer;
  final Map<String, LanDiscoveredRoom> _discovered = <String, LanDiscoveredRoom>{};

  bool isHost = false;
  bool isConnected = false;
  String hostIp = '127.0.0.1';
  int hostPort = 41975;
  List<String> localIps = const [];
  String roomName = 'غرفة هاند';
  String hostName = 'المضيف';
  int currentPlayers = 1;
  int maxPlayers = 4;

  // Callbacks
  void Function(String clientId, Map<String, Object?> msg)? onHostMessage;
  void Function(String clientId)? onClientConnected;
  void Function(String clientId)? onClientDisconnected;
  void Function(Map<String, Object?> msg)? onClientMessage;
  void Function(List<LanDiscoveredRoom> rooms)? onRoomsUpdated;
  void Function(String status)? onConnectionChanged;

  /// Enumerates local IPv4 addresses, prioritizing Hotspot & Wi-Fi subnets.
  static Future<List<String>> detectLocalIpv4Addresses() async {
    final ips = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (!ips.contains(ip) && !ip.startsWith('127.')) {
            ips.add(ip);
          }
        }
      }
    } catch (_) {}

    int priority(String ip) {
      // Android Hotspot (192.168.43.x / 192.168.x.1), iOS Hotspot (172.20.10.x), Windows Hotspot (192.168.137.x)
      if (ip.startsWith('192.168.43.') ||
          ip.startsWith('192.168.137.') ||
          ip.startsWith('192.168.49.') ||
          ip.startsWith('172.20.10.')) {
        return 0;
      }
      if (ip.startsWith('192.168.')) return 1;
      if (ip.startsWith('10.')) return 2;
      if (ip.startsWith('172.')) return 3;
      return 4;
    }

    ips.sort((a, b) => priority(a).compareTo(priority(b)));
    return ips;
  }

  /// Derives likely Hotspot Host gateway IP (`x.x.x.1`) from this device's IP.
  static String? guessHotspotGateway(List<String> ips) {
    for (final ip in ips) {
      final parts = ip.split('.');
      if (parts.length == 4 && parts[3] != '1') {
        return '${parts[0]}.${parts[1]}.${parts[2]}.1';
      }
    }
    return null;
  }

  /// Starts hosting a LAN/Hotspot room on [preferredPort] (or ephemeral port if 0/busy).
  Future<bool> startHost({
    required String hostPlayerName,
    required String title,
    int maxSeats = 4,
    int? preferredPort,
    bool enableDiscovery = true,
  }) async {
    await stopAll();
    hostName = hostPlayerName;
    roomName = title;
    maxPlayers = maxSeats;
    currentPlayers = 1;

    localIps = await detectLocalIpv4Addresses();
    hostIp = localIps.isNotEmpty ? localIps.first : '127.0.0.1';

    final bindPort = preferredPort ?? defaultWsPort;
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, bindPort, shared: true);
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    }
    hostPort = _server!.port;
    isHost = true;
    isConnected = true;

    _server!.listen((HttpRequest req) async {
      if (WebSocketTransformer.isUpgradeRequest(req)) {
        try {
          final ws = await WebSocketTransformer.upgrade(req);
          final cid = 'c_${++_clientSeq}';
          _clients[cid] = ws;
          onClientConnected?.call(cid);
          ws.listen(
            (data) {
              if (data is String) {
                try {
                  final decoded = jsonDecode(data);
                  if (decoded is Map) {
                    onHostMessage?.call(
                      cid,
                      decoded.map((k, v) => MapEntry('$k', v)),
                    );
                  }
                } catch (_) {}
              }
            },
            onDone: () {
              _clients.remove(cid);
              onClientDisconnected?.call(cid);
            },
            onError: (_) {
              _clients.remove(cid);
              onClientDisconnected?.call(cid);
            },
          );
        } catch (_) {}
      } else {
        // Lightweight HTTP probe endpoint for Hotspot quick-discovery!
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(_announcementPayload()));
        await req.response.close();
      }
    });

    if (enableDiscovery) {
      await _startHostBeacon();
    }
    onConnectionChanged?.call('hosting');
    return true;
  }

  Map<String, Object?> _announcementPayload() => {
        'proto': 'quds_lan_v1',
        'kind': 'announce',
        'gameId': gameId,
        'roomName': roomName,
        'hostName': hostName,
        'ip': hostIp,
        'port': hostPort,
        'players': currentPlayers,
        'maxPlayers': maxPlayers,
      };

  Future<void> _startHostBeacon() async {
    try {
      _beaconSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _beaconSocket!.broadcastEnabled = true;
      _beaconSocket!.listen((ev) {
        if (ev == RawSocketEvent.read) {
          final dg = _beaconSocket?.receive();
          if (dg == null) return;
          try {
            final decoded = jsonDecode(utf8.decode(dg.data));
            if (decoded is Map && decoded['kind'] == 'discover' && decoded['gameId'] == gameId) {
              final bytes = utf8.encode(jsonEncode(_announcementPayload()));
              _beaconSocket?.send(bytes, dg.address, dg.port);
            }
          } catch (_) {}
        }
      });
    } catch (_) {
      try {
        _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        _beaconSocket!.broadcastEnabled = true;
      } catch (_) {}
    }

    void broadcastOnce() {
      if (_beaconSocket == null || !isHost) return;
      final bytes = utf8.encode(jsonEncode(_announcementPayload()));
      try {
        _beaconSocket!.send(bytes, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
      for (final ip in localIps) {
        final parts = ip.split('.');
        if (parts.length == 4) {
          try {
            _beaconSocket!.send(
              bytes,
              InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255'),
              discoveryPort,
            );
          } catch (_) {}
        }
      }
    }

    broadcastOnce();
    _beaconTimer = Timer.periodic(const Duration(milliseconds: 1300), (_) => broadcastOnce());
  }

  /// Sends a private JSON message to one specific client [clientId].
  void sendToClient(String clientId, Map<String, Object?> msg) {
    final ws = _clients[clientId];
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(msg));
    } catch (_) {}
  }

  /// Broadcasts a JSON message to all connected clients.
  void broadcastToClients(Map<String, Object?> msg) {
    final raw = jsonEncode(msg);
    for (final ws in _clients.values) {
      if (ws.readyState == WebSocket.open) {
        try {
          ws.add(raw);
        } catch (_) {}
      }
    }
  }

  /// Starts scanning the LAN & Hotspot gateway for active rooms.
  Future<void> startDiscovery() async {
    _stopDiscovery();
    _discovered.clear();
    localIps = await detectLocalIpv4Addresses();

    try {
      _scanSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _scanSocket!.broadcastEnabled = true;
    } catch (_) {
      try {
        _scanSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        _scanSocket!.broadcastEnabled = true;
      } catch (_) {}
    }

    _scanSocket?.listen((ev) {
      if (ev != RawSocketEvent.read) return;
      final dg = _scanSocket?.receive();
      if (dg == null) return;
      try {
        final decoded = jsonDecode(utf8.decode(dg.data));
        if (decoded is Map &&
            decoded['proto'] == 'quds_lan_v1' &&
            decoded['kind'] == 'announce' &&
            decoded['gameId'] == gameId) {
          final ip = dg.address.address.isNotEmpty
              ? dg.address.address
              : '${decoded['ip'] ?? ''}';
          final port = (decoded['port'] as num?)?.toInt() ?? defaultWsPort;
          final key = '$ip:$port';
          _discovered[key] = LanDiscoveredRoom(
            roomName: '${decoded['roomName'] ?? 'Hand Room'}',
            hostName: '${decoded['hostName'] ?? 'Host'}',
            ip: ip,
            port: port,
            players: (decoded['players'] as num?)?.toInt() ?? 1,
            maxPlayers: (decoded['maxPlayers'] as num?)?.toInt() ?? 4,
            gameId: gameId,
            lastSeenMs: DateTime.now().millisecondsSinceEpoch,
          );
          _emitDiscovered();
        }
      } catch (_) {}
    });

    Future<void> probeOnce() async {
      final probeBytes = utf8.encode(jsonEncode({
        'proto': 'quds_lan_v1',
        'kind': 'discover',
        'gameId': gameId,
      }));
      try {
        _scanSocket?.send(probeBytes, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
      final gw = guessHotspotGateway(localIps);
      if (gw != null) {
        try {
          _scanSocket?.send(probeBytes, InternetAddress(gw), discoveryPort);
        } catch (_) {}
        // Direct HTTP probe to Hotspot Gateway (.1) in case Android blocks UDP!
        await _probeHttpHost(gw, defaultWsPort);
      }
      // Also prune stale rooms (>7s old)
      final now = DateTime.now().millisecondsSinceEpoch;
      _discovered.removeWhere((_, r) => now - r.lastSeenMs > 7000);
      _emitDiscovered();
    }

    await probeOnce();
    _scanTimer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      probeOnce();
    });
  }

  Future<void> _probeHttpHost(String ip, int port) async {
    HttpClient? http;
    try {
      http = HttpClient()..connectionTimeout = const Duration(milliseconds: 450);
      final req = await http.getUrl(Uri.parse('http://$ip:$port/'));
      final res = await req.close().timeout(const Duration(milliseconds: 500));
      final body = await utf8.decoder.bind(res).join();
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['proto'] == 'quds_lan_v1' && decoded['gameId'] == gameId) {
        final key = '$ip:$port';
        _discovered[key] = LanDiscoveredRoom(
          roomName: '${decoded['roomName'] ?? 'Hand Room'}',
          hostName: '${decoded['hostName'] ?? 'Host'}',
          ip: ip,
          port: port,
          players: (decoded['players'] as num?)?.toInt() ?? 1,
          maxPlayers: (decoded['maxPlayers'] as num?)?.toInt() ?? 4,
          gameId: gameId,
          lastSeenMs: DateTime.now().millisecondsSinceEpoch,
        );
        _emitDiscovered();
      }
    } catch (_) {
    } finally {
      http?.close(force: true);
    }
  }

  void _emitDiscovered() {
    onRoomsUpdated?.call(_discovered.values.toList());
  }

  /// Connects as a Client to `ws://ip:port`.
  Future<bool> connectToHost(String ip, {int? port}) async {
    await stopAll();
    final targetPort = port ?? defaultWsPort;
    final cleanIp = ip.trim();
    if (cleanIp.isEmpty) return false;

    try {
      _clientWs = await WebSocket.connect('ws://$cleanIp:$targetPort')
          .timeout(const Duration(seconds: 4));
      isHost = false;
      isConnected = true;
      hostIp = cleanIp;
      hostPort = targetPort;

      _clientWs!.listen(
        (data) {
          if (data is String) {
            try {
              final decoded = jsonDecode(data);
              if (decoded is Map) {
                onClientMessage?.call(
                  decoded.map((k, v) => MapEntry('$k', v)),
                );
              }
            } catch (_) {}
          }
        },
        onDone: () {
          isConnected = false;
          onConnectionChanged?.call('disconnected');
        },
        onError: (_) {
          isConnected = false;
          onConnectionChanged?.call('error');
        },
      );

      onConnectionChanged?.call('connected');
      return true;
    } catch (_) {
      isConnected = false;
      onConnectionChanged?.call('failed');
      return false;
    }
  }

  /// Sends a JSON message from Client to Host.
  void sendToHost(Map<String, Object?> msg) {
    if (_clientWs == null || _clientWs!.readyState != WebSocket.open) return;
    try {
      _clientWs!.add(jsonEncode(msg));
    } catch (_) {}
  }

  void _stopDiscovery() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _scanSocket?.close();
    _scanSocket = null;
  }

  Future<void> stopAll() async {
    _stopDiscovery();
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _beaconSocket?.close();
    _beaconSocket = null;

    for (final ws in _clients.values) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _clients.clear();

    try {
      await _clientWs?.close();
    } catch (_) {}
    _clientWs = null;

    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;

    isHost = false;
    isConnected = false;
  }
}
