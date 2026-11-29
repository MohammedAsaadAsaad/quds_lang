/// Hardened persistent state, RBAC, session management, brute-force lockout,
/// Ed25519 device pairing, path traversal guard, and append-only audit log
/// for `quds web panel` (`qweb panel`).
library;

import 'dart:convert';
import 'dart:io';

import 'env_loader.dart';
import 'panel_crypto.dart';

/// Role-based access control levels for `quds web panel`.
enum QudsPanelRole {
  viewer(1),
  operator(2),
  admin(3);

  const QudsPanelRole(this.level);

  final int level;

  bool canAtLeast(QudsPanelRole requiredRole) => level >= requiredRole.level;

  static QudsPanelRole? tryParse(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'viewer':
        return QudsPanelRole.viewer;
      case 'operator':
        return QudsPanelRole.operator;
      case 'admin':
        return QudsPanelRole.admin;
      default:
        return null;
    }
  }
}

/// Persisted user account for the web control panel.
class QudsPanelUser {
  QudsPanelUser({
    required this.username,
    required this.role,
    required this.passwordHash,
    required this.createdAtIso,
    this.totpSecret,
    this.totpPendingSecret,
    this.totpEnabled = false,
    this.lastTotpStep,
    this.disabled = false,
  });

  final String username;
  QudsPanelRole role;
  String passwordHash;
  final String createdAtIso;
  String? totpSecret;
  String? totpPendingSecret;
  bool totpEnabled;
  int? lastTotpStep;
  bool disabled;

  Map<String, Object?> toStorageJson() => {
        'username': username,
        'role': role.name,
        'passwordHash': passwordHash,
        'createdAtIso': createdAtIso,
        if (totpSecret != null) 'totpSecret': totpSecret,
        if (totpPendingSecret != null) 'totpPendingSecret': totpPendingSecret,
        'totpEnabled': totpEnabled,
        if (lastTotpStep != null) 'lastTotpStep': lastTotpStep,
        'disabled': disabled,
      };

  /// Safe representation sent to clients (never exposes password hash or TOTP secret).
  Map<String, Object?> toPublicJson() => {
        'username': username,
        'role': role.name,
        'createdAtIso': createdAtIso,
        'totpEnabled': totpEnabled,
        'disabled': disabled,
      };

  static QudsPanelUser fromStorageJson(Map<String, Object?> json) =>
      QudsPanelUser(
        username: '${json['username'] ?? ''}',
        role: QudsPanelRole.tryParse(json['role']?.toString()) ??
            QudsPanelRole.viewer,
        passwordHash: '${json['passwordHash'] ?? ''}',
        createdAtIso: '${json['createdAtIso'] ?? ''}',
        totpSecret: json['totpSecret']?.toString(),
        totpPendingSecret: json['totpPendingSecret']?.toString(),
        totpEnabled: json['totpEnabled'] == true,
        lastTotpStep: (json['lastTotpStep'] as num?)?.toInt(),
        disabled: json['disabled'] == true,
      );
}

/// Persisted Ed25519 paired client device (e.g. Quds Control Flutter app).
class QudsPanelDevice {
  QudsPanelDevice({
    required this.id,
    required this.name,
    required this.role,
    required this.publicKeyBase64Url,
    required this.fingerprint,
    required this.createdAtIso,
    required this.createdBy,
    this.lastSeenIso,
    this.lastIp,
    this.revoked = false,
  });

  final String id;
  final String name;
  final QudsPanelRole role;
  final String publicKeyBase64Url;
  final String fingerprint;
  final String createdAtIso;
  final String createdBy;
  String? lastSeenIso;
  String? lastIp;
  bool revoked;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'role': role.name,
        'publicKeyBase64Url': publicKeyBase64Url,
        'fingerprint': fingerprint,
        'createdAtIso': createdAtIso,
        'createdBy': createdBy,
        if (lastSeenIso != null) 'lastSeenIso': lastSeenIso,
        if (lastIp != null) 'lastIp': lastIp,
        'revoked': revoked,
      };

  static QudsPanelDevice fromJson(Map<String, Object?> json) => QudsPanelDevice(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? 'Device'}',
        role: QudsPanelRole.tryParse(json['role']?.toString()) ??
            QudsPanelRole.viewer,
        publicKeyBase64Url: '${json['publicKeyBase64Url'] ?? ''}',
        fingerprint: '${json['fingerprint'] ?? ''}',
        createdAtIso: '${json['createdAtIso'] ?? ''}',
        createdBy: '${json['createdBy'] ?? 'admin'}',
        lastSeenIso: json['lastSeenIso']?.toString(),
        lastIp: json['lastIp']?.toString(),
        revoked: json['revoked'] == true,
      );
}

/// Single-use, short-lived QR pairing challenge for onboarding a Flutter device.
class QudsPanelPairingChallenge {
  QudsPanelPairingChallenge({
    required this.code,
    required this.role,
    required this.createdBy,
    required this.expiresAt,
    this.label,
    this.used = false,
  });

  final String code;
  final QudsPanelRole role;
  final String createdBy;
  final DateTime expiresAt;
  final String? label;
  bool used;

  bool isExpired(DateTime now) => now.isAfter(expiresAt);
}

/// Active web UI session bound to an `HttpOnly` cookie and a CSRF token.
class QudsPanelSession {
  QudsPanelSession({
    required this.id,
    required this.username,
    required this.role,
    required this.csrfToken,
    required this.createdAt,
    required this.lastActivityAt,
    required this.expiresAt,
    required this.ip,
    required this.userAgent,
  });

  final String id;
  final String username;
  final QudsPanelRole role;
  final String csrfToken;
  final DateTime createdAt;
  DateTime lastActivityAt;
  final DateTime expiresAt;
  final String ip;
  final String userAgent;
}

/// Saved Quds Web site profile (allows restarting stopped sites from the panel).
class QudsPanelSiteProfile {
  const QudsPanelSiteProfile({
    required this.id,
    required this.name,
    required this.rootDir,
    required this.host,
    required this.port,
    this.mode = 'full',
    this.workers = 1,
    this.production = false,
    this.sandbox = false,
    this.cacheVersion,
    this.maxMemoryMb,
    this.maxConcurrentRequests,
  });

  final String id;
  final String name;
  final String rootDir;
  final String host;
  final int port;
  final String mode;
  final int workers;
  final bool production;
  final bool sandbox;
  final String? cacheVersion;
  final int? maxMemoryMb;
  final int? maxConcurrentRequests;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'rootDir': rootDir,
        'host': host,
        'port': port,
        'mode': mode,
        'workers': workers,
        'production': production,
        'sandbox': sandbox,
        if (cacheVersion != null) 'cacheVersion': cacheVersion,
        if (maxMemoryMb != null) 'maxMemoryMb': maxMemoryMb,
        if (maxConcurrentRequests != null)
          'maxConcurrentRequests': maxConcurrentRequests,
      };

  static QudsPanelSiteProfile fromJson(Map<String, Object?> json) =>
      QudsPanelSiteProfile(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        rootDir: '${json['rootDir'] ?? ''}',
        host: '${json['host'] ?? '127.0.0.1'}',
        port: (json['port'] as num?)?.toInt() ?? 8080,
        mode: '${json['mode'] ?? 'full'}',
        workers: (json['workers'] as num?)?.toInt() ?? 1,
        production: json['production'] == true,
        sandbox: json['sandbox'] == true,
        cacheVersion: json['cacheVersion']?.toString(),
        maxMemoryMb: (json['maxMemoryMb'] as num?)?.toInt(),
        maxConcurrentRequests: (json['maxConcurrentRequests'] as num?)?.toInt(),
      );
}

/// Structured append-only audit log entry.
class QudsPanelAuditEntry {
  const QudsPanelAuditEntry({
    required this.timestampIso,
    required this.event,
    required this.actor,
    required this.actorType,
    required this.role,
    required this.ip,
    required this.ok,
    this.target,
    this.detail,
  });

  final String timestampIso;
  final String event;
  final String actor;
  final String actorType; // web | device | anonymous | system
  final String role;
  final String ip;
  final bool ok;
  final String? target;
  final String? detail;

  Map<String, Object?> toJson() => {
        'timestampIso': timestampIso,
        'event': event,
        'actor': actor,
        'actorType': actorType,
        'role': role,
        'ip': ip,
        'ok': ok,
        if (target != null) 'target': target,
        if (detail != null) 'detail': detail,
      };
}

class _LockoutState {
  int consecutiveFailures = 0;
  DateTime? lockedUntil;
  DateTime lastFailureAt = DateTime.now().toUtc();
}

/// IPv4/IPv6 allowlist supporting exact addresses and IPv4 CIDR ranges.
class QudsIpAllowlist {
  QudsIpAllowlist(List<String> entries) : _rules = _parseRules(entries);

  final List<_IpRule> _rules;

  bool get isEmpty => _rules.isEmpty;

  bool allows(String remoteIp) {
    if (_rules.isEmpty) return true;
    final clean = _normalizeIp(remoteIp);
    for (final rule in _rules) {
      if (rule.matches(clean)) return true;
    }
    return false;
  }

  static String _normalizeIp(String raw) {
    var s = raw.trim();
    if (s.startsWith('::ffff:')) {
      s = s.substring('::ffff:'.length);
    }
    return s;
  }

  static List<_IpRule> _parseRules(List<String> entries) {
    final rules = <_IpRule>[];
    for (final entry in entries) {
      final raw = entry.trim();
      if (raw.isEmpty) continue;
      if (raw.contains('/')) {
        final parts = raw.split('/');
        if (parts.length == 2) {
          final ipInt = _parseIpv4(parts[0]);
          final prefix = int.tryParse(parts[1]);
          if (ipInt != null && prefix != null && prefix >= 0 && prefix <= 32) {
            final mask =
                prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
            rules.add(_IpRule.cidr(ipInt & mask, mask));
            continue;
          }
        }
      }
      rules.add(_IpRule.exact(_normalizeIp(raw)));
    }
    return rules;
  }

  static int? _parseIpv4(String ip) {
    final parts = ip.trim().split('.');
    if (parts.length != 4) return null;
    var out = 0;
    for (final p in parts) {
      final v = int.tryParse(p);
      if (v == null || v < 0 || v > 255) return null;
      out = (out << 8) | v;
    }
    return out;
  }
}

class _IpRule {
  _IpRule.exact(this.exactIp)
      : network = null,
        mask = null;

  _IpRule.cidr(this.network, this.mask) : exactIp = null;

  final String? exactIp;
  final int? network;
  final int? mask;

  bool matches(String ip) {
    if (exactIp != null) return ip == exactIp;
    final ipInt = QudsIpAllowlist._parseIpv4(ip);
    if (ipInt == null) return false;
    return (ipInt & mask!) == network!;
  }
}

/// Persistent security store for `quds web panel`.
class QudsPanelStore {
  QudsPanelStore({
    String? dataDir,
    List<String> allowedSiteRoots = const [],
    this.pbkdf2Iterations = kDefaultPanelPbkdf2Iterations,
    this.sessionIdleTimeout = const Duration(minutes: 30),
    this.sessionAbsoluteTimeout = const Duration(hours: 12),
  })  : dataDir = dataDir ?? _defaultDataDir(),
        _allowedRoots = _canonicalizeRoots(allowedSiteRoots) {
    _ensureDir();
    _loadState();
  }

  final String dataDir;
  final int pbkdf2Iterations;
  final Duration sessionIdleTimeout;
  final Duration sessionAbsoluteTimeout;
  final List<String> _allowedRoots;

  final Map<String, QudsPanelUser> _users = {};
  final Map<String, QudsPanelDevice> _devices = {};
  final Map<String, QudsPanelSiteProfile> _sites = {};
  final Map<String, QudsPanelSession> _sessions = {};
  final Map<String, QudsPanelPairingChallenge> _pairings = {};
  final Map<String, _LockoutState> _lockouts = {};
  final Map<String, DateTime> _seenNonces = {};

  static String _defaultDataDir() {
    final override = Platform.environment['QUDS_PANEL_DATA_DIR'];
    if (override != null && override.trim().isNotEmpty) {
      return override.trim();
    }
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    final sep = Platform.pathSeparator;
    return '$home$sep.quds${sep}web${sep}panel';
  }

  File get _usersFile => File('$dataDir${Platform.pathSeparator}users.json');
  File get _devicesFile =>
      File('$dataDir${Platform.pathSeparator}devices.json');
  File get _sitesFile => File('$dataDir${Platform.pathSeparator}sites.json');
  File get auditFile => File('$dataDir${Platform.pathSeparator}audit.jsonl');

  List<String> get allowedSiteRoots => List.unmodifiable(_allowedRoots);

  void _ensureDir() {
    final dir = Directory(dataDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _restrictUnixPermissions(dir.path, '700');
  }

  static void _restrictUnixPermissions(String path, String mode) {
    if (Platform.isWindows) return;
    try {
      Process.runSync('chmod', [mode, path]);
    } catch (_) {}
  }

  void _atomicWriteJson(File file, Object data) {
    _ensureDir();
    final tmp =
        File('${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp');
    tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
    _restrictUnixPermissions(tmp.path, '600');
    tmp.renameSync(file.path);
  }

  void _loadState() {
    if (_usersFile.existsSync()) {
      try {
        final decoded = jsonDecode(_usersFile.readAsStringSync());
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final user =
                  QudsPanelUser.fromStorageJson(item.cast<String, Object?>());
              if (user.username.isNotEmpty) {
                _users[user.username] = user;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (_devicesFile.existsSync()) {
      try {
        final decoded = jsonDecode(_devicesFile.readAsStringSync());
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final dev =
                  QudsPanelDevice.fromJson(item.cast<String, Object?>());
              if (dev.id.isNotEmpty) {
                _devices[dev.id] = dev;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (_sitesFile.existsSync()) {
      try {
        final decoded = jsonDecode(_sitesFile.readAsStringSync());
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              final site =
                  QudsPanelSiteProfile.fromJson(item.cast<String, Object?>());
              if (site.id.isNotEmpty) {
                _sites[site.id] = site;
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  void _saveUsers() {
    _atomicWriteJson(
      _usersFile,
      [for (final u in _users.values) u.toStorageJson()],
    );
  }

  void _saveDevices() {
    _atomicWriteJson(
      _devicesFile,
      [for (final d in _devices.values) d.toJson()],
    );
  }

  void _saveSites() {
    _atomicWriteJson(
      _sitesFile,
      [for (final s in _sites.values) s.toJson()],
    );
  }

  // -------------------------------------------------------------------------
  // Users & Bootstrap
  // -------------------------------------------------------------------------

  /// Ensures at least one admin user exists.
  ///
  /// Returns the generated initial password if a brand-new admin user was
  /// bootstrapped, or `null` if users already existed.
  String? ensureBootstrapAdmin({
    String username = 'admin',
    String? password,
  }) {
    if (_users.isNotEmpty) return null;
    final cleanUser = _validateUsername(username) ?? 'admin';
    final initialPassword = (password != null && password.trim().length >= 8)
        ? password.trim()
        : generateStrongPassword(length: 20);
    _users[cleanUser] = QudsPanelUser(
      username: cleanUser,
      role: QudsPanelRole.admin,
      passwordHash: hashPanelPassword(
        initialPassword,
        iterations: pbkdf2Iterations,
      ),
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _saveUsers();
    recordAudit(
      event: 'bootstrap_admin',
      actor: 'system',
      actorType: 'system',
      role: 'system',
      ip: '127.0.0.1',
      ok: true,
      target: cleanUser,
    );
    return initialPassword;
  }

  static String? _validateUsername(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{1,31}$').hasMatch(trimmed)) {
      return null;
    }
    return trimmed;
  }

  QudsPanelUser? getUser(String username) =>
      _users[username.trim().toLowerCase()];

  List<QudsPanelUser> listUsers() =>
      _users.values.toList()..sort((a, b) => a.username.compareTo(b.username));

  QudsPanelUser createUser({
    required String username,
    required String password,
    required QudsPanelRole role,
  }) {
    final clean = _validateUsername(username);
    if (clean == null) {
      throw ArgumentError(
        'Username must be 2–32 chars (lowercase letters, digits, ., _, -).',
      );
    }
    if (password.length < 10) {
      throw ArgumentError('Password must be at least 10 characters.');
    }
    if (_users.containsKey(clean)) {
      throw StateError('User "$clean" already exists.');
    }
    final user = QudsPanelUser(
      username: clean,
      role: role,
      passwordHash: hashPanelPassword(password, iterations: pbkdf2Iterations),
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _users[clean] = user;
    _saveUsers();
    return user;
  }

  bool deleteUser(String username, {required String actorUsername}) {
    final clean = username.trim().toLowerCase();
    if (clean == actorUsername.trim().toLowerCase()) {
      throw StateError('Cannot delete the currently logged-in user.');
    }
    final target = _users[clean];
    if (target == null) return false;
    if (target.role == QudsPanelRole.admin) {
      final activeAdmins = _users.values
          .where((u) => u.role == QudsPanelRole.admin && !u.disabled)
          .length;
      if (activeAdmins <= 1) {
        throw StateError('Cannot delete the last active admin user.');
      }
    }
    _users.remove(clean);
    revokeUserSessions(clean);
    _saveUsers();
    return true;
  }

  void updatePassword(String username, String newPassword) {
    if (newPassword.length < 10) {
      throw ArgumentError('New password must be at least 10 characters.');
    }
    final user = getUser(username);
    if (user == null) throw StateError('User not found.');
    user.passwordHash =
        hashPanelPassword(newPassword, iterations: pbkdf2Iterations);
    _saveUsers();
  }

  /// Starts TOTP 2FA enrollment for [username], returning the Base32 secret.
  String beginTotpSetup(String username) {
    final user = getUser(username);
    if (user == null) throw StateError('User not found.');
    final secret = generateTotpSecret();
    user.totpPendingSecret = secret;
    _saveUsers();
    return secret;
  }

  /// Verifies the first TOTP code and activates 2FA on [username].
  bool confirmTotpSetup(String username, String code, {DateTime? now}) {
    final user = getUser(username);
    if (user == null || user.totpPendingSecret == null) return false;
    final step = verifyTotp(user.totpPendingSecret!, code, timestamp: now);
    if (step == null) return false;
    user.totpSecret = user.totpPendingSecret;
    user.totpPendingSecret = null;
    user.totpEnabled = true;
    user.lastTotpStep = step;
    _saveUsers();
    return true;
  }

  void disableTotp(String username) {
    final user = getUser(username);
    if (user == null) return;
    user.totpEnabled = false;
    user.totpSecret = null;
    user.totpPendingSecret = null;
    user.lastTotpStep = null;
    _saveUsers();
  }

  /// Records accepted TOTP step to block code reuse within the same 30s window.
  void markTotpStepUsed(QudsPanelUser user, int step) {
    user.lastTotpStep = step;
    _saveUsers();
  }

  // -------------------------------------------------------------------------
  // Sessions & CSRF
  // -------------------------------------------------------------------------

  QudsPanelSession createSession({
    required QudsPanelUser user,
    required String ip,
    required String userAgent,
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    final session = QudsPanelSession(
      id: secureRandomBase64Url(32),
      username: user.username,
      role: user.role,
      csrfToken: secureRandomBase64Url(24),
      createdAt: ts,
      lastActivityAt: ts,
      expiresAt: ts.add(sessionAbsoluteTimeout),
      ip: ip,
      userAgent: userAgent,
    );
    _sessions[session.id] = session;
    return session;
  }

  QudsPanelSession? getValidSession(String? sessionId, {DateTime? now}) {
    if (sessionId == null || sessionId.isEmpty) return null;
    final s = _sessions[sessionId];
    if (s == null) return null;
    final ts = (now ?? DateTime.now()).toUtc();
    if (ts.isAfter(s.expiresAt) ||
        ts.difference(s.lastActivityAt) > sessionIdleTimeout) {
      _sessions.remove(sessionId);
      return null;
    }
    final user = getUser(s.username);
    if (user == null || user.disabled) {
      _sessions.remove(sessionId);
      return null;
    }
    s.lastActivityAt = ts;
    return s;
  }

  void revokeSession(String sessionId) {
    _sessions.remove(sessionId);
  }

  void revokeUserSessions(String username) {
    final clean = username.trim().toLowerCase();
    _sessions.removeWhere((_, s) => s.username == clean);
  }

  int revokeAllSessions() {
    final count = _sessions.length;
    _sessions.clear();
    return count;
  }

  int get activeSessionCount => _sessions.length;

  // -------------------------------------------------------------------------
  // Ed25519 Paired Devices & Single-Use QR Pairing
  // -------------------------------------------------------------------------

  QudsPanelPairingChallenge createPairingChallenge({
    required QudsPanelRole role,
    required String createdBy,
    String? label,
    Duration ttl = const Duration(seconds: 90),
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    _pairings.removeWhere((_, c) => c.used || c.isExpired(ts));
    final code = secureRandomBase64Url(24);
    final challenge = QudsPanelPairingChallenge(
      code: code,
      role: role,
      createdBy: createdBy,
      expiresAt: ts.add(ttl),
      label: label?.trim().isEmpty == true ? null : label?.trim(),
    );
    _pairings[code] = challenge;
    return challenge;
  }

  QudsPanelDevice? claimPairing({
    required String code,
    required String deviceName,
    required String publicKeyBase64Url,
    required String ip,
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    QudsPanelPairingChallenge? matched;
    for (final entry in _pairings.values) {
      if (!entry.used &&
          !entry.isExpired(ts) &&
          constantTimeStringEqual(entry.code, code.trim())) {
        matched = entry;
        break;
      }
    }
    if (matched == null) return null;

    // Validate 32-byte Ed25519 public key strictly.
    late final List<int> pubBytes;
    try {
      pubBytes = decodeBase64UrlStrict(publicKeyBase64Url.trim());
    } catch (_) {
      return null;
    }
    if (pubBytes.length != 32) return null;

    matched.used = true;
    _pairings.remove(matched.code);

    final cleanName = deviceName.replaceAll(RegExp(r'[\r\n\t]'), ' ').trim();
    final safeName = cleanName.isEmpty
        ? (matched.label ?? 'Quds Control Device')
        : (cleanName.length > 64 ? cleanName.substring(0, 64) : cleanName);
    final normPub = base64UrlEncode(pubBytes).replaceAll('=', '');
    final device = QudsPanelDevice(
      id: 'dev_${secureRandomHex(12)}',
      name: safeName,
      role: matched.role,
      publicKeyBase64Url: normPub,
      fingerprint: panelSha256Hex(pubBytes).substring(0, 16).toUpperCase(),
      createdAtIso: ts.toIso8601String(),
      createdBy: matched.createdBy,
      lastSeenIso: ts.toIso8601String(),
      lastIp: ip,
    );
    _devices[device.id] = device;
    _saveDevices();
    return device;
  }

  QudsPanelDevice? getActiveDevice(String deviceId) {
    final d = _devices[deviceId];
    if (d == null || d.revoked) return null;
    return d;
  }

  List<QudsPanelDevice> listDevices() => _devices.values.toList()
    ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));

  void touchDevice(QudsPanelDevice device, String ip) {
    device.lastSeenIso = DateTime.now().toUtc().toIso8601String();
    device.lastIp = ip;
    _saveDevices();
  }

  bool revokeDevice(String deviceId) {
    final d = _devices[deviceId];
    if (d == null) return false;
    d.revoked = true;
    _saveDevices();
    return true;
  }

  /// Tracks `(deviceId, nonce)` for 3 minutes to block HTTP replay attacks.
  bool consumeDeviceNonce(
    String deviceId,
    String nonce, {
    DateTime? now,
    Duration ttl = const Duration(minutes: 3),
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    if (nonce.length < 8 || nonce.length > 128) return false;
    if (_seenNonces.length > 4096) {
      _seenNonces.removeWhere((_, exp) => ts.isAfter(exp));
    }
    final key = '$deviceId:$nonce';
    final existing = _seenNonces[key];
    if (existing != null && !ts.isAfter(existing)) {
      return false;
    }
    _seenNonces[key] = ts.add(ttl);
    return true;
  }

  // -------------------------------------------------------------------------
  // Brute-Force Exponential Backoff Lockout
  // -------------------------------------------------------------------------

  Duration? getLockoutRemaining(String key, {DateTime? now}) {
    final state = _lockouts[key];
    if (state == null || state.lockedUntil == null) return null;
    final ts = (now ?? DateTime.now()).toUtc();
    if (ts.isAfter(state.lockedUntil!)) {
      state.lockedUntil = null;
      return null;
    }
    return state.lockedUntil!.difference(ts);
  }

  void recordAuthFailure(String key, {DateTime? now}) {
    final ts = (now ?? DateTime.now()).toUtc();
    final state = _lockouts.putIfAbsent(key, _LockoutState.new);
    if (ts.difference(state.lastFailureAt) > const Duration(minutes: 20)) {
      state.consecutiveFailures = 0;
    }
    state.consecutiveFailures++;
    state.lastFailureAt = ts;

    if (state.consecutiveFailures >= 15) {
      state.lockedUntil = ts.add(const Duration(minutes: 30));
    } else if (state.consecutiveFailures >= 10) {
      state.lockedUntil = ts.add(const Duration(minutes: 10));
    } else if (state.consecutiveFailures >= 8) {
      state.lockedUntil = ts.add(const Duration(minutes: 2));
    } else if (state.consecutiveFailures >= 5) {
      state.lockedUntil = ts.add(const Duration(seconds: 30));
    }
  }

  void recordAuthSuccess(String key) {
    _lockouts.remove(key);
  }

  // -------------------------------------------------------------------------
  // Saved Sites & Path Traversal Guard
  // -------------------------------------------------------------------------

  static List<String> _canonicalizeRoots(List<String> roots) {
    final out = <String>[];
    for (final raw in roots) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final dir = Directory(trimmed).absolute;
      String canon;
      try {
        canon = dir.existsSync() ? dir.resolveSymbolicLinksSync() : dir.path;
      } catch (_) {
        canon = dir.path;
      }
      final norm = _normalizePath(canon);
      if (!out.contains(norm)) out.add(norm);
    }
    return out;
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    if (p.isEmpty) p = '/';
    if (Platform.isWindows) p = p.toLowerCase();
    return p;
  }

  /// Dynamically registers an additional trusted site root (e.g. a server
  /// already registered in [QudsWebServerRegistry]).
  void addAllowedSiteRoot(String dirPath) {
    for (final norm in _canonicalizeRoots([dirPath])) {
      if (!_allowedRoots.contains(norm)) {
        _allowedRoots.add(norm);
      }
    }
  }

  /// Validates that [candidatePath] exists and resides inside one of
  /// [allowedSiteRoots] after resolving all symbolic links.
  String? resolveAllowedSiteDir(String candidatePath) {
    final trimmed = candidatePath.trim();
    if (trimmed.isEmpty || trimmed.contains('\x00')) return null;
    final dir = Directory(trimmed).absolute;
    if (!dir.existsSync()) return null;
    late final String resolved;
    try {
      resolved = dir.resolveSymbolicLinksSync();
    } catch (_) {
      return null;
    }
    final normCandidate = _normalizePath(resolved);
    if (_allowedRoots.isEmpty) return null;
    for (final root in _allowedRoots) {
      if (normCandidate == root ||
          normCandidate.startsWith(root == '/' ? '/' : '$root/')) {
        return resolved;
      }
    }
    return null;
  }

  List<QudsPanelSiteProfile> listSavedSites() =>
      _sites.values.toList()..sort((a, b) => a.port.compareTo(b.port));

  QudsPanelSiteProfile upsertSiteProfile(QudsPanelSiteProfile site) {
    _sites[site.id] = site;
    _saveSites();
    return site;
  }

  bool removeSiteProfile(String id) {
    final removed = _sites.remove(id) != null;
    if (removed) _saveSites();
    return removed;
  }

  // -------------------------------------------------------------------------
  // Write-Only Secret Masking & Safe .env Editor
  // -------------------------------------------------------------------------

  static const String maskedSecretSentinel = '••••••••';

  static final RegExp _secretKeyPattern = RegExp(
    r'(SECRET|PASSWORD|PASSWD|TOKEN|API_KEY|APP_KEY|PRIVATE_KEY|ACCESS_KEY|AUTH_KEY|DSN|CREDENTIAL|SIGNING)',
    caseSensitive: false,
  );

  /// Returns `true` if [key] should never be exposed in plaintext to UI/API clients.
  static bool isSecretEnvKey(String key) =>
      _secretKeyPattern.hasMatch(key.trim());

  static final RegExp _validEnvKeyPattern =
      RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$');

  /// Reads `.env` from [siteDir] and returns entries with secrets write-only masked.
  List<Map<String, Object?>> readMaskedEnvEntries(String siteDir) {
    final envFile = File('$siteDir${Platform.pathSeparator}.env');
    if (!envFile.existsSync()) return const [];
    final parsed = QudsEnvLoader.parse(envFile.readAsStringSync());
    final out = <Map<String, Object?>>[];
    for (final entry in parsed.entries) {
      final secret = isSecretEnvKey(entry.key);
      out.add({
        'key': entry.key,
        'value': secret ? maskedSecretSentinel : entry.value,
        'secret': secret,
        'hasValue': entry.value.isNotEmpty,
      });
    }
    return out;
  }

  /// Validates and atomically updates `.env` in [siteDir], preserving untouched
  /// masked secrets and rejecting control characters / line-injection attempts.
  ///
  /// Returns the list of modified key names (for safe audit logging without values).
  List<String> writeSafeEnvEntries(
    String siteDir,
    Map<String, String> updates, {
    Set<String> removeKeys = const {},
  }) {
    final envFile = File('$siteDir${Platform.pathSeparator}.env');
    final existing = envFile.existsSync()
        ? QudsEnvLoader.parse(envFile.readAsStringSync())
        : <String, String>{};
    final next = Map<String, String>.from(existing);
    final changedKeys = <String>[];

    for (final key in removeKeys) {
      if (!_validEnvKeyPattern.hasMatch(key)) {
        throw ArgumentError('Invalid .env key name: "$key"');
      }
      if (next.remove(key) != null) {
        changedKeys.add('-$key');
      }
    }

    for (final entry in updates.entries) {
      final k = entry.key.trim();
      final v = entry.value;
      if (!_validEnvKeyPattern.hasMatch(k)) {
        throw ArgumentError('Invalid .env key name: "$k"');
      }
      if (v.contains('\n') || v.contains('\r') || v.contains('\x00')) {
        throw ArgumentError(
          'Invalid control character in value for .env key "$k".',
        );
      }
      if (isSecretEnvKey(k) && v == maskedSecretSentinel) {
        // Unchanged write-only secret; preserve existing stored secret value.
        continue;
      }
      if (next[k] != v) {
        next[k] = v;
        changedKeys.add(k);
      }
    }

    final buf = StringBuffer()
      ..writeln('# Managed by quds web panel (live hot-swap enabled)');
    final sortedKeys = next.keys.toList()..sort();
    for (final k in sortedKeys) {
      final v = next[k]!;
      final needsQuotes = v.contains(' ') ||
          v.contains('#') ||
          v.contains('"') ||
          v.contains("'") ||
          v.contains('=');
      if (needsQuotes) {
        final escaped = v.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
        buf.writeln('$k="$escaped"');
      } else {
        buf.writeln('$k=$v');
      }
    }

    final tmp = File(
      '${envFile.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    tmp.writeAsStringSync(buf.toString());
    _restrictUnixPermissions(tmp.path, '600');
    tmp.renameSync(envFile.path);
    return changedKeys;
  }

  // -------------------------------------------------------------------------
  // Append-Only Audit Log
  // -------------------------------------------------------------------------

  void recordAudit({
    required String event,
    required String actor,
    required String actorType,
    required String role,
    required String ip,
    required bool ok,
    String? target,
    String? detail,
  }) {
    _ensureDir();
    final entry = QudsPanelAuditEntry(
      timestampIso: DateTime.now().toUtc().toIso8601String(),
      event: event,
      actor: actor,
      actorType: actorType,
      role: role,
      ip: ip,
      ok: ok,
      target: target,
      detail: detail,
    );
    auditFile.writeAsStringSync(
      '${jsonEncode(entry.toJson())}\n',
      mode: FileMode.append,
      flush: true,
    );
    _restrictUnixPermissions(auditFile.path, '600');
  }

  List<Map<String, Object?>> readRecentAudit({int limit = 100}) {
    if (!auditFile.existsSync()) return const [];
    final safeLimit = limit.clamp(1, 500);
    final lines =
        auditFile.readAsLinesSync().where((l) => l.trim().isNotEmpty).toList();
    final start = lines.length > safeLimit ? lines.length - safeLimit : 0;
    final out = <Map<String, Object?>>[];
    for (var i = lines.length - 1; i >= start; i--) {
      try {
        final decoded = jsonDecode(lines[i]);
        if (decoded is Map) {
          out.add(decoded.cast<String, Object?>());
        }
      } catch (_) {}
    }
    return out;
  }
}
