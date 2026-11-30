/// Embedded local `QudsPanelServer` controller for Quds Control desktop app.
///
/// Allows starting, configuring (port, loopback vs remote `0.0.0.0`, TLS /
/// behind-TLS-proxy enforcement, IP/CIDR allowlist, sites root), stopping,
/// auto-pairing the local cockpit via Ed25519, and generating hardened remote
/// access credentials (90s single-use Ed25519 pairing codes + optional
/// PBKDF2-hashed web accounts) with explicit RBAC roles (`viewer`, `operator`,
/// `admin`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import 'panel_api_client.dart';

/// Persisted configuration for the local `qweb panel` server.
class QudsLocalPanelConfig {
  const QudsLocalPanelConfig({
    this.port = 9090,
    this.allowRemote = false,
    this.behindTlsProxy = false,
    this.tlsCertPath,
    this.tlsKeyPath,
    this.allowedIps = const [],
    this.sitesRoot = '',
    this.publicUrl,
  });

  final int port;
  final bool allowRemote;
  final bool behindTlsProxy;
  final String? tlsCertPath;
  final String? tlsKeyPath;
  final List<String> allowedIps;
  final String sitesRoot;
  final String? publicUrl;

  String get host => allowRemote ? '0.0.0.0' : '127.0.0.1';

  bool get hasTls =>
      tlsCertPath != null &&
      tlsCertPath!.trim().isNotEmpty &&
      tlsKeyPath != null &&
      tlsKeyPath!.trim().isNotEmpty;

  QudsLocalPanelConfig copyWith({
    int? port,
    bool? allowRemote,
    bool? behindTlsProxy,
    String? tlsCertPath,
    String? tlsKeyPath,
    bool clearTls = false,
    List<String>? allowedIps,
    String? sitesRoot,
    String? publicUrl,
    bool clearPublicUrl = false,
  }) {
    return QudsLocalPanelConfig(
      port: port ?? this.port,
      allowRemote: allowRemote ?? this.allowRemote,
      behindTlsProxy: behindTlsProxy ?? this.behindTlsProxy,
      tlsCertPath: clearTls ? null : (tlsCertPath ?? this.tlsCertPath),
      tlsKeyPath: clearTls ? null : (tlsKeyPath ?? this.tlsKeyPath),
      allowedIps: allowedIps ?? this.allowedIps,
      sitesRoot: sitesRoot ?? this.sitesRoot,
      publicUrl: clearPublicUrl ? null : (publicUrl ?? this.publicUrl),
    );
  }

  Map<String, Object?> toJson() => {
        'host': host,
        'port': port,
        'allowRemote': allowRemote,
        'behindTlsProxy': behindTlsProxy,
        if (tlsCertPath != null && tlsCertPath!.isNotEmpty)
          'tlsCertPath': tlsCertPath,
        if (tlsKeyPath != null && tlsKeyPath!.isNotEmpty)
          'tlsKeyPath': tlsKeyPath,
        'allowedIps': allowedIps,
        'sitesRoot': sitesRoot,
        if (publicUrl != null && publicUrl!.isNotEmpty) 'publicUrl': publicUrl,
      };

  static QudsLocalPanelConfig fromJson(
    Map<String, Object?> json, {
    required String defaultSitesRoot,
  }) {
    final rawHost = '${json['host'] ?? '127.0.0.1'}'.trim();
    final allowRemote = json['allowRemote'] is bool
        ? json['allowRemote'] as bool
        : (rawHost == '0.0.0.0' || rawHost == '::');
    final rawIps = json['allowedIps'];
    final ips = <String>[];
    if (rawIps is List) {
      for (final item in rawIps) {
        final s = '$item'.trim();
        if (s.isNotEmpty) ips.add(s);
      }
    }
    final rawRoot = '${json['sitesRoot'] ?? ''}'.trim();
    return QudsLocalPanelConfig(
      port: (json['port'] as num?)?.toInt() ?? 9090,
      allowRemote: allowRemote,
      behindTlsProxy: json['behindTlsProxy'] == true,
      tlsCertPath: json['tlsCertPath']?.toString(),
      tlsKeyPath: json['tlsKeyPath']?.toString(),
      allowedIps: ips,
      sitesRoot: rawRoot.isEmpty ? defaultSitesRoot : rawRoot,
      publicUrl: json['publicUrl']?.toString(),
    );
  }
}

/// Generated single-use 90s Ed25519 pairing credentials for a remote device.
class QudsRemotePairingBundle {
  const QudsRemotePairingBundle({
    required this.code,
    required this.url,
    required this.role,
    required this.label,
    required this.expiresAt,
    required this.qrPayloadJson,
  });

  final String code;
  final String url;
  final QudsPanelRole role;
  final String label;
  final DateTime expiresAt;
  final String qrPayloadJson;
}

/// One-time web dashboard login credentials generated for a remote operator/viewer.
class QudsRemoteWebUserCredential {
  const QudsRemoteWebUserCredential({
    required this.username,
    required this.password,
    required this.role,
    required this.panelUrl,
  });

  final String username;
  final String password;
  final QudsPanelRole role;
  final String panelUrl;
}

/// Manages an embedded local [QudsPanelServer] directly inside Quds Control
/// with full Zero-Trust hardening, port/LAN configuration, and remote credential
/// generation.
class QudsLocalPanelController extends ChangeNotifier {
  QudsLocalPanelController({
    String? customHomeDir,
    QudsWebServerRegistry? registry,
  })  : _customHomeDir = customHomeDir,
        _registryOverride = registry;

  final String? _customHomeDir;
  final QudsWebServerRegistry? _registryOverride;

  QudsLocalPanelConfig _config = const QudsLocalPanelConfig();
  QudsPanelServer? _server;
  QudsPanelStore? _store;
  List<String> _lanIps = const [];
  bool _busy = false;
  String? _lastError;

  bool get isRunning => _server != null;
  bool get isBusy => _busy;
  String? get lastError => _lastError;
  QudsLocalPanelConfig get config => _config;
  QudsPanelServer? get server => _server;
  QudsPanelStore? get store => _store;
  List<String> get lanIps => _lanIps;

  bool get isDesktopSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  String get homeDir {
    final custom = _customHomeDir;
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    if (Platform.isWindows) {
      return Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          Directory.current.path;
    }
    return Platform.environment['HOME'] ?? Directory.current.path;
  }

  String get defaultSitesRoot {
    final sep = Platform.pathSeparator;
    return '$homeDir${sep}quds_sites';
  }

  String get _panelDataDir {
    final sep = Platform.pathSeparator;
    return '$homeDir$sep.quds${sep}web${sep}panel';
  }

  String get _configFilePath {
    final sep = Platform.pathSeparator;
    return '$homeDir$sep.quds${sep}web${sep}qweb.conf.json';
  }

  /// Local loopback URI used by this desktop app to talk to its own panel.
  String get localBaseUrl {
    final srv = _server;
    if (srv != null) return srv.uri.toString();
    final scheme = _config.hasTls ? 'https' : 'http';
    return '$scheme://127.0.0.1:${_config.port}';
  }

  /// Best reachable URL to share with a remote device.
  String get suggestedRemoteUrl {
    final custom = _config.publicUrl?.trim();
    if (custom != null && custom.isNotEmpty) {
      return custom.replaceAll(RegExp(r'/+$'), '');
    }
    final scheme =
        (_config.hasTls || _config.behindTlsProxy) ? 'https' : 'http';
    final port = _server?.boundPort ?? _config.port;
    if (_config.allowRemote && _lanIps.isNotEmpty) {
      return '$scheme://${_lanIps.first}:$port';
    }
    return '$scheme://127.0.0.1:$port';
  }

  /// Loads persisted configuration and discovers host LAN IPv4 addresses.
  Future<void> initialize() async {
    _config = _config.copyWith(sitesRoot: defaultSitesRoot);
    final f = File(_configFilePath);
    if (f.existsSync()) {
      try {
        final decoded = jsonDecode(f.readAsStringSync());
        if (decoded is Map) {
          _config = QudsLocalPanelConfig.fromJson(
            decoded.cast<String, Object?>(),
            defaultSitesRoot: defaultSitesRoot,
          );
        }
      } catch (_) {}
    }
    await refreshNetworkInterfaces();
    notifyListeners();
  }

  Future<void> refreshNetworkInterfaces() async {
    final ips = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address.trim();
          if (ip.isEmpty || ip.startsWith('169.254.')) continue;
          if (!ips.contains(ip)) ips.add(ip);
        }
      }
    } catch (_) {}
    _lanIps = List.unmodifiable(ips);
    notifyListeners();
  }

  Future<void> saveConfig(QudsLocalPanelConfig next) async {
    _config = next;
    try {
      final f = File(_configFilePath);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(next.toJson()),
      );
    } catch (_) {}
    notifyListeners();
  }

  /// Starts (or restarts) the embedded local [QudsPanelServer] and optionally
  /// pairs this local Quds Control instance as an Ed25519 `admin` node.
  Future<QudsControlNode?> start({
    QudsLocalPanelConfig? overrideConfig,
    QudsPanelApiClient? apiClient,
    bool autoPairLocalAdmin = true,
  }) async {
    if (_busy) return null;
    _busy = true;
    _lastError = null;
    notifyListeners();

    try {
      final cfg = (overrideConfig ?? _config).copyWith(
        sitesRoot:
            (overrideConfig?.sitesRoot ?? _config.sitesRoot).trim().isEmpty
                ? defaultSitesRoot
                : (overrideConfig?.sitesRoot ?? _config.sitesRoot).trim(),
      );

      // Fail-closed validation matching QudsPanelServer security contract.
      if (cfg.port < 1024 || cfg.port > 65535) {
        throw StateError('Port must be between 1024 and 65535.');
      }
      if (cfg.allowRemote && !cfg.hasTls && !cfg.behindTlsProxy) {
        throw StateError(
          'Remote access (0.0.0.0) requires either a TLS certificate/key '
          'or enabling "Behind HTTPS Reverse Proxy / Tunnel".',
        );
      }

      if (_server != null) {
        await _server!.close(force: true);
        _server = null;
      }

      await saveConfig(cfg);
      Directory(cfg.sitesRoot).createSync(recursive: true);
      Directory(_panelDataDir).createSync(recursive: true);

      final store = QudsPanelStore(
        dataDir: _panelDataDir,
        allowedSiteRoots: [cfg.sitesRoot],
      );
      if (store.listUsers().isEmpty) {
        store.ensureBootstrapAdmin(
          username: 'admin',
          password: _generateStrongPassword(20),
        );
      }

      final registry = _registryOverride ?? QudsWebServerRegistry();
      final cliEntry = _resolveQudsCliEntrypoint();
      final dartExe = _resolveDartExecutable();

      final server = QudsPanelServer(
        store: store,
        registry: registry,
        host: cfg.host,
        port: cfg.port,
        tlsCertPath: cfg.hasTls ? cfg.tlsCertPath!.trim() : null,
        tlsKeyPath: cfg.hasTls ? cfg.tlsKeyPath!.trim() : null,
        behindTlsProxy: cfg.behindTlsProxy,
        allowedIps: cfg.allowedIps,
        qudsCliEntrypoint: cliEntry,
        panelVersion: '0.1.0-alpha.9',
        serverStarter: ({
          required String rootDir,
          required String host,
          required int port,
          required QudsWebMode mode,
          required int workers,
          required bool production,
          required bool sandbox,
          int? maxMemoryMb,
          int? maxConcurrentRequests,
        }) {
          if (cliEntry == null) {
            throw StateError(
              'Quds CLI (`quds`) was not found on this machine. '
              'Install it via Quds Installer or `dart pub global activate quds`.',
            );
          }
          return registry.spawnDetachedServer(
            projectDir: rootDir,
            qudsCliEntrypoint: cliEntry,
            dartExecutable: dartExe,
            host: host,
            port: port,
            mode: mode,
            workers: workers,
            production: production,
            sandbox: sandbox,
            maxMemoryMb: maxMemoryMb,
            maxConcurrentRequests: maxConcurrentRequests,
          );
        },
      );

      await server.start();
      _store = store;
      _server = server;
      await refreshNetworkInterfaces();

      QudsControlNode? pairedLocal;
      if (autoPairLocalAdmin && apiClient != null) {
        final challenge = store.createPairingChallenge(
          role: QudsPanelRole.admin,
          createdBy: 'local_cockpit',
          label: 'Local Panel (:${server.boundPort})',
        );
        String? certPin;
        if (cfg.hasTls) {
          certPin = _tryComputePemCertSha256(cfg.tlsCertPath!.trim());
        }
        pairedLocal = await apiClient.pairWithNode(
          baseUrl: server.uri.toString(),
          code: challenge.code,
          deviceName: 'Quds Web Control (Local)',
          nodeLabel: 'Local Panel (:${server.boundPort})',
          pinnedCertSha256: certPin,
        );
      }

      return pairedLocal;
    } catch (e) {
      _lastError = '$e'.replaceFirst('Bad state: ', '');
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    if (_server == null) return;
    _busy = true;
    notifyListeners();
    try {
      await _server!.close(force: true);
      _server = null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Generates a single-use 90-second Ed25519 pairing challenge for a remote
  /// device with explicit RBAC [role] (`viewer`, `operator`, or `admin`).
  QudsRemotePairingBundle generateRemotePairing({
    required QudsPanelRole role,
    required String label,
    String? overrideUrl,
  }) {
    final activeStore = _store;
    final activeServer = _server;
    if (activeStore == null || activeServer == null) {
      throw StateError('Start the local panel first.');
    }
    final cleanLabel = label.trim().isEmpty ? 'Remote Device' : label.trim();
    final targetUrl = (overrideUrl != null && overrideUrl.trim().isNotEmpty)
        ? overrideUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : suggestedRemoteUrl;

    final challenge = activeStore.createPairingChallenge(
      role: role,
      createdBy: 'local_cockpit',
      label: cleanLabel,
    );
    activeStore.recordAudit(
      event: 'pairing_created_local_ui',
      actor: 'local_cockpit',
      actorType: 'device',
      role: QudsPanelRole.admin.name,
      ip: '127.0.0.1',
      ok: true,
      detail: 'role=${role.name}, label=$cleanLabel',
    );
    final qrPayloadJson = const JsonEncoder.withIndent('  ').convert({
      'v': 1,
      'type': 'quds-panel-pair',
      'url': targetUrl,
      'code': challenge.code,
      'role': role.name,
      'label': cleanLabel,
    });
    return QudsRemotePairingBundle(
      code: challenge.code,
      url: targetUrl,
      role: role,
      label: cleanLabel,
      expiresAt: challenge.expiresAt,
      qrPayloadJson: qrPayloadJson,
    );
  }

  /// Creates a PBKDF2-HMAC-SHA256 web dashboard user account with a strong
  /// randomly generated password and explicit RBAC [role].
  QudsRemoteWebUserCredential generateRemoteWebUser({
    required String username,
    required QudsPanelRole role,
    String? overrideUrl,
  }) {
    final activeStore = _store;
    if (activeStore == null || _server == null) {
      throw StateError('Start the local panel first.');
    }
    final cleanUser = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_.-]{3,32}$').hasMatch(cleanUser)) {
      throw StateError(
        'Username must be 3–32 chars (letters, digits, _, ., -).',
      );
    }
    final password = _generateStrongPassword(18);
    activeStore.createUser(
      username: cleanUser,
      password: password,
      role: role,
    );
    activeStore.recordAudit(
      event: 'remote_user_created_local_ui',
      actor: 'local_cockpit',
      actorType: 'device',
      role: QudsPanelRole.admin.name,
      ip: '127.0.0.1',
      ok: true,
      detail: 'user=$cleanUser, role=${role.name}',
    );
    final url = (overrideUrl != null && overrideUrl.trim().isNotEmpty)
        ? overrideUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : suggestedRemoteUrl;
    return QudsRemoteWebUserCredential(
      username: cleanUser,
      password: password,
      role: role,
      panelUrl: url,
    );
  }

  /// Generates a self-signed PEM certificate & key via `openssl` (when installed)
  /// inside `~/.quds/web/panel/tls/` so native HTTPS on `0.0.0.0` works in 1 click.
  Future<({String certPath, String keyPath})> generateSelfSignedTls({
    String? hostOrIp,
  }) async {
    final sep = Platform.pathSeparator;
    final tlsDir = Directory('$_panelDataDir${sep}tls')
      ..createSync(recursive: true);
    final certPath = '${tlsDir.path}${sep}panel_cert.pem';
    final keyPath = '${tlsDir.path}${sep}panel_key.pem';
    final cn = (hostOrIp != null && hostOrIp.trim().isNotEmpty)
        ? hostOrIp.trim()
        : (_lanIps.isNotEmpty ? _lanIps.first : '127.0.0.1');
    final openssl = _findOpensslExecutable();
    if (openssl == null) {
      throw StateError(
        'OpenSSL was not found on this machine. Provide your own PEM cert/key '
        'or enable "Behind HTTPS Reverse Proxy / Tunnel".',
      );
    }
    final res = await Process.run(openssl, [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-keyout',
      keyPath,
      '-out',
      certPath,
      '-days',
      '365',
      '-nodes',
      '-subj',
      '/CN=$cn',
    ]);
    if (res.exitCode != 0) {
      throw StateError('OpenSSL failed: ${res.stderr}');
    }
    return (certPath: certPath, keyPath: keyPath);
  }

  String? _findOpensslExecutable() {
    final candidates = <String>[
      if (Platform.isWindows) ...[
        r'C:\Program Files\Git\usr\bin\openssl.exe',
        r'C:\Program Files\OpenSSL-Win64\bin\openssl.exe',
      ] else ...[
        '/usr/bin/openssl',
        '/usr/local/bin/openssl',
        '/opt/homebrew/bin/openssl',
      ],
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return null;
  }

  String? _resolveQudsCliEntrypoint() {
    final sep = Platform.pathSeparator;
    final pubCache = Platform.environment['PUB_CACHE'] ??
        (Platform.isWindows
            ? '${Platform.environment['LOCALAPPDATA'] ?? '$homeDir\\AppData\\Local'}\\Pub\\Cache'
            : '$homeDir/.pub-cache');
    final globalBin =
        Directory('$pubCache${sep}global_packages${sep}quds${sep}bin');
    if (globalBin.existsSync()) {
      final snaps = globalBin
          .listSync()
          .whereType<File>()
          .where((f) =>
              f.path.toLowerCase().contains('quds.dart') &&
              f.path.toLowerCase().endsWith('.snapshot'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (snaps.isNotEmpty) return snaps.first.path;
      final dartFile = File('${globalBin.path}${sep}quds.dart');
      if (dartFile.existsSync()) return dartFile.path;
    }
    // Check if running inside a local quds_lang checkout
    var cur = Directory.current.absolute;
    for (var i = 0; i < 5; i++) {
      final candidate = File('${cur.path}${sep}bin${sep}quds.dart');
      if (candidate.existsSync()) return candidate.path;
      final parent = cur.parent;
      if (parent.path == cur.path) break;
      cur = parent;
    }
    return null;
  }

  String? _resolveDartExecutable() {
    final sep = Platform.pathSeparator;
    final pathEnv =
        Platform.environment['PATH'] ?? Platform.environment['Path'] ?? '';
    final pathSep = Platform.isWindows ? ';' : ':';
    final exts =
        Platform.isWindows ? const ['.exe', '.bat', '.cmd'] : const [''];
    for (final dir in pathEnv.split(pathSep)) {
      final clean = dir.trim().replaceAll('"', '');
      if (clean.isEmpty) continue;
      for (final ext in exts) {
        final cand = '$clean${sep}dart$ext';
        if (File(cand).existsSync()) {
          if (Platform.isWindows && cand.toLowerCase().endsWith(r'\dart.bat')) {
            final nativeExe = '$clean\\cache\\dart-sdk\\bin\\dart.exe';
            if (File(nativeExe).existsSync()) return nativeExe;
          }
          return cand;
        }
      }
    }
    return null;
  }

  static String? _tryComputePemCertSha256(String certPath) {
    try {
      final text = File(certPath).readAsStringSync();
      final match = RegExp(
        r'-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----',
        dotAll: true,
      ).firstMatch(text);
      if (match == null) return null;
      final b64 = match.group(1)!.replaceAll(RegExp(r'\s+'), '');
      final der = base64Decode(b64);
      return panelSha256Hex(der).toLowerCase();
    } catch (_) {
      return null;
    }
  }

  static String _generateStrongPassword(int length) {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const symbols = '!@#%^&*-_=+';
    const all = '$upper$lower$digits$symbols';
    final rng = Random.secure();
    final chars = <String>[
      upper[rng.nextInt(upper.length)],
      lower[rng.nextInt(lower.length)],
      digits[rng.nextInt(digits.length)],
      symbols[rng.nextInt(symbols.length)],
      for (var i = 4; i < length; i++) all[rng.nextInt(all.length)],
    ]..shuffle(rng);
    return chars.join();
  }

  @override
  void dispose() {
    final s = _server;
    _server = null;
    if (s != null) {
      unawaited(s.close(force: true));
    }
    super.dispose();
  }
}
