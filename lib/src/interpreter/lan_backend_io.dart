import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_module.dart';

/// General-purpose Dart `dart:io` backend for `quds:lan`.
///
/// Works 100% offline over Wi-Fi LAN or Android/iOS/Desktop Mobile Hotspot
/// using `HttpServer` + `WebSocketTransformer` + `RawDatagramSocket` UDP
/// discovery + automatic Hotspot gateway (`.1`) HTTP/UDP probing.
class IoQudsLanBackend implements QudsLanBackend {
  static const int discoveryPort = 41974;
  static const int _maxQueuedEvents = 256;

  HttpServer? _server;
  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;
  final Map<String, WebSocket> _peers = <String, WebSocket>{};
  int _peerSeq = 0;

  WebSocket? _clientWs;
  RawDatagramSocket? _scanSocket;
  Timer? _scanTimer;
  final Map<String, Map<String, Object?>> _discovered =
      <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> _events = <Map<String, Object?>>[];

  String _role = 'none'; // none, host, client
  bool _connected = false;
  String _appId = 'quds.lan';
  String _roomName = 'LAN Room';
  String _hostName = 'Host';
  String _ip = '127.0.0.1';
  int _port = 41975;
  int _players = 1;
  int _maxPlayers = 8;
  List<String> _localIps = const <String>[];

  void _pushEvent(Map<String, Object?> ev) {
    if (_events.length >= _maxQueuedEvents) {
      _events.removeAt(0);
    }
    _events.add(ev);
  }

  @override
  Future<List<String>> localIps() async {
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

    int prio(String ip) {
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

    ips.sort((a, b) => prio(a).compareTo(prio(b)));
    _localIps = ips;
    return ips;
  }

  @override
  Future<String> guessGateway() async {
    final ips = _localIps.isNotEmpty ? _localIps : await localIps();
    for (final ip in ips) {
      final parts = ip.split('.');
      if (parts.length == 4 && parts[3] != '1') {
        return '${parts[0]}.${parts[1]}.${parts[2]}.1';
      }
    }
    return '192.168.43.1';
  }

  Map<String, Object?> _announceMap() => {
        'proto': 'quds_lan_v1',
        'kind': 'announce',
        'appId': _appId,
        'roomName': _roomName,
        'hostName': _hostName,
        'ip': _ip,
        'port': _port,
        'players': _players,
        'maxPlayers': _maxPlayers,
      };

  @override
  Future<Map<String, Object?>> host({
    required String appId,
    required String roomName,
    required String hostName,
    int maxPeers = 8,
    int port = 41975,
    bool discovery = true,
  }) async {
    await stop();
    _appId = appId;
    _roomName = roomName;
    _hostName = hostName;
    _maxPlayers = maxPeers.clamp(1, 64);
    _players = 1;

    final ips = await localIps();
    _ip = ips.isNotEmpty ? ips.first : '127.0.0.1';

    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    } catch (_) {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    }
    _port = _server!.port;
    _role = 'host';
    _connected = true;

    _server!.listen((HttpRequest req) async {
      if (WebSocketTransformer.isUpgradeRequest(req)) {
        try {
          final ws = await WebSocketTransformer.upgrade(req);
          final pid = 'p_${++_peerSeq}';
          _peers[pid] = ws;
          _players = 1 + _peers.length;
          _pushEvent({'type': 'peer_joined', 'peerId': pid, 'data': const <String, Object?>{}});

          ws.listen(
            (raw) {
              if (raw is String) {
                try {
                  final decoded = jsonDecode(raw);
                  if (decoded is Map) {
                    _pushEvent({
                      'type': 'message',
                      'peerId': pid,
                      'data': {for (final e in decoded.entries) '${e.key}': e.value},
                    });
                  }
                } catch (_) {}
              }
            },
            onDone: () {
              if (_peers.remove(pid) != null) {
                _players = 1 + _peers.length;
                _pushEvent({'type': 'peer_left', 'peerId': pid, 'data': const <String, Object?>{}});
              }
            },
            onError: (_) {
              if (_peers.remove(pid) != null) {
                _players = 1 + _peers.length;
                _pushEvent({'type': 'peer_left', 'peerId': pid, 'data': const <String, Object?>{}});
              }
            },
          );
        } catch (_) {}
      } else {
        // Lightweight HTTP probe endpoint for Hotspot quick-discovery!
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(_announceMap()));
        await req.response.close();
      }
    });

    if (discovery) {
      await _startBeacon();
    }

    return {
      'ok': true,
      'ip': _ip,
      'port': _port,
      'ips': ips,
    };
  }

  Future<void> _startBeacon() async {
    try {
      _beaconSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _beaconSocket!.broadcastEnabled = true;
      _beaconSocket!.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = _beaconSocket?.receive();
        if (dg == null) return;
        try {
          final decoded = jsonDecode(utf8.decode(dg.data));
          if (decoded is Map &&
              decoded['kind'] == 'discover' &&
              decoded['appId'] == _appId) {
            final bytes = utf8.encode(jsonEncode(_announceMap()));
            _beaconSocket?.send(bytes, dg.address, dg.port);
          }
        } catch (_) {}
      });
    } catch (_) {
      try {
        _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
        _beaconSocket!.broadcastEnabled = true;
      } catch (_) {}
    }

    void emitOnce() {
      if (_beaconSocket == null || _role != 'host') return;
      final bytes = utf8.encode(jsonEncode(_announceMap()));
      try {
        _beaconSocket!.send(bytes, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
      for (final ip in _localIps) {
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

    emitOnce();
    _beaconTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) => emitOnce());
  }

  @override
  void setMeta({int? players, int? maxPlayers, String? roomName}) {
    if (players != null) _players = players;
    if (maxPlayers != null) _maxPlayers = maxPlayers;
    if (roomName != null && roomName.trim().isNotEmpty) _roomName = roomName;
  }

  @override
  Future<bool> scan({required String appId, int port = 41975}) async {
    _stopScan();
    _appId = appId;
    _discovered.clear();
    await localIps();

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
            decoded['appId'] == _appId) {
          final ip = dg.address.address.isNotEmpty
              ? dg.address.address
              : '${decoded['ip'] ?? ''}';
          final p = (decoded['port'] as num?)?.toInt() ?? port;
          _recordRoom(ip, p, decoded);
        }
      } catch (_) {}
    });

    Future<void> probeOnce() async {
      final bytes = utf8.encode(jsonEncode({
        'proto': 'quds_lan_v1',
        'kind': 'discover',
        'appId': _appId,
      }));
      try {
        _scanSocket?.send(bytes, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
      final gw = await guessGateway();
      if (gw.isNotEmpty) {
        try {
          _scanSocket?.send(bytes, InternetAddress(gw), discoveryPort);
        } catch (_) {}
        await _probeHttp(gw, port);
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      _discovered.removeWhere((_, r) => now - ((r['_seen'] as int?) ?? 0) > 8000);
    }

    await probeOnce();
    _scanTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
      probeOnce();
    });
    return true;
  }

  void _recordRoom(String ip, int port, Map<Object?, Object?> raw) {
    _discovered['$ip:$port'] = {
      'roomName': '${raw['roomName'] ?? 'LAN Room'}',
      'hostName': '${raw['hostName'] ?? 'Host'}',
      'ip': ip,
      'port': port,
      'players': (raw['players'] as num?)?.toInt() ?? 1,
      'maxPlayers': (raw['maxPlayers'] as num?)?.toInt() ?? 8,
      '_seen': DateTime.now().millisecondsSinceEpoch,
    };
  }

  Future<void> _probeHttp(String ip, int port) async {
    HttpClient? http;
    try {
      http = HttpClient()..connectionTimeout = const Duration(milliseconds: 420);
      final req = await http.getUrl(Uri.parse('http://$ip:$port/'));
      final res = await req.close().timeout(const Duration(milliseconds: 480));
      final body = await utf8.decoder.bind(res).join();
      final decoded = jsonDecode(body);
      if (decoded is Map &&
          decoded['proto'] == 'quds_lan_v1' &&
          decoded['appId'] == _appId) {
        _recordRoom(ip, port, decoded);
      }
    } catch (_) {
    } finally {
      http?.close(force: true);
    }
  }

  @override
  List<Map<String, Object?>> rooms() {
    return _discovered.values
        .map((r) => {
              'roomName': r['roomName'],
              'hostName': r['hostName'],
              'ip': r['ip'],
              'port': r['port'],
              'players': r['players'],
              'maxPlayers': r['maxPlayers'],
            })
        .toList();
  }

  @override
  Future<bool> connect({required String ip, int port = 41975}) async {
    await stop();
    final cleanIp = ip.trim();
    if (cleanIp.isEmpty) return false;
    try {
      _clientWs = await WebSocket.connect('ws://$cleanIp:$port')
          .timeout(const Duration(seconds: 4));
      _role = 'client';
      _connected = true;
      _ip = cleanIp;
      _port = port;
      _pushEvent({'type': 'connected', 'peerId': 'host', 'data': const <String, Object?>{}});

      _clientWs!.listen(
        (raw) {
          if (raw is String) {
            try {
              final decoded = jsonDecode(raw);
              if (decoded is Map) {
                _pushEvent({
                  'type': 'message',
                  'peerId': 'host',
                  'data': {for (final e in decoded.entries) '${e.key}': e.value},
                });
              }
            } catch (_) {}
          }
        },
        onDone: () {
          _connected = false;
          _pushEvent({'type': 'disconnected', 'peerId': 'host', 'data': const <String, Object?>{}});
        },
        onError: (_) {
          _connected = false;
          _pushEvent({'type': 'disconnected', 'peerId': 'host', 'data': const <String, Object?>{}});
        },
      );
      return true;
    } catch (_) {
      _role = 'none';
      _connected = false;
      return false;
    }
  }

  @override
  bool send({required Map<String, Object?> data, String peerId = ''}) {
    if (_role == 'client') {
      if (_clientWs == null || _clientWs!.readyState != WebSocket.open) {
        return false;
      }
      try {
        _clientWs!.add(jsonEncode(data));
        return true;
      } catch (_) {
        return false;
      }
    }
    if (_role == 'host') {
      if (peerId.isEmpty) return broadcast(data: data);
      final ws = _peers[peerId];
      if (ws == null || ws.readyState != WebSocket.open) return false;
      try {
        ws.add(jsonEncode(data));
        return true;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  @override
  bool broadcast({required Map<String, Object?> data}) {
    if (_role != 'host') return false;
    final raw = jsonEncode(data);
    var sent = 0;
    for (final ws in _peers.values) {
      if (ws.readyState == WebSocket.open) {
        try {
          ws.add(raw);
          sent++;
        } catch (_) {}
      }
    }
    return sent > 0 || _peers.isEmpty;
  }

  @override
  List<Map<String, Object?>> poll() {
    if (_events.isEmpty) return const <Map<String, Object?>>[];
    final out = List<Map<String, Object?>>.from(_events);
    _events.clear();
    return out;
  }

  @override
  Map<String, Object?> status() => {
        'role': _role,
        'connected': _connected,
        'ip': _ip,
        'port': _port,
        'peerCount': _peers.length,
        'peers': _peers.keys.toList(),
      };

  void _stopScan() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _scanSocket?.close();
    _scanSocket = null;
  }

  @override
  Future<void> stop() async {
    _stopScan();
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _beaconSocket?.close();
    _beaconSocket = null;

    for (final ws in _peers.values) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _peers.clear();

    try {
      await _clientWs?.close();
    } catch (_) {}
    _clientWs = null;

    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;

    _role = 'none';
    _connected = false;
  }
}

QudsLanBackend createPlatformLanBackend() => IoQudsLanBackend();
