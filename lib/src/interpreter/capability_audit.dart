/// Point 14: Live Capability Audit Trail & Timed / One-Time Capability Leases.
///
/// Records every sensitive capability authorization attempt with exact `.quds`
/// `file:line:column` coordinates, argument summaries, allow/deny verdicts,
/// and supports dynamic time-bounded or use-counted leases with instant revocation.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:convert';

import '../source.dart';
import 'host_bridge.dart';
import 'values.dart';

/// Single audit record emitted when interpreted Quds code invokes a
/// capability-gated host function or MCP tool.
class QudsAuditEntry {
  const QudsAuditEntry({
    required this.timestampMicros,
    required this.capability,
    required this.functionName,
    required this.file,
    required this.line,
    required this.column,
    required this.allowed,
    this.argsSummary = '',
    this.reason,
    this.leaseId,
  });

  final int timestampMicros;
  final String capability;
  final String functionName;
  final String file;
  final int line;
  final int column;
  final bool allowed;
  final String argsSummary;
  final String? reason;
  final String? leaseId;

  Map<String, Object?> toJson() => {
        'timestampMicros': timestampMicros,
        'capability': capability,
        'functionName': functionName,
        'file': file,
        'line': line,
        'column': column,
        'allowed': allowed,
        'argsSummary': argsSummary,
        if (reason != null) 'reason': reason,
        if (leaseId != null) 'leaseId': leaseId,
      };
}

/// Time-limited or use-counted dynamic capability lease (e.g. 1-time file write
/// or 5-minute camera access) with instant revocation.
class QudsCapabilityLease {
  QudsCapabilityLease({
    required this.id,
    required this.capability,
    required this.grantedAtMicros,
    this.expiresAtMicros,
    this.maxUses,
    this.scope = const {},
  }) : _remainingUses = maxUses;

  final String id;
  final String capability;
  final int grantedAtMicros;
  final int? expiresAtMicros;
  final int? maxUses;
  final Map<String, Object?> scope;

  int? _remainingUses;
  bool _revoked = false;

  bool get revoked => _revoked;
  int? get remainingUses => _remainingUses;

  bool isActiveAt(int nowMicros) {
    if (_revoked) return false;
    if (expiresAtMicros != null && nowMicros > expiresAtMicros!) return false;
    if (_remainingUses != null && _remainingUses! <= 0) return false;
    return true;
  }

  bool matches(String capabilityName) {
    if (capability == capabilityName || capability == '*') return true;
    if (capability.endsWith('.*')) {
      final prefix = capability.substring(0, capability.length - 1);
      return capabilityName.startsWith(prefix);
    }
    return false;
  }

  void consumeUse() {
    if (_remainingUses != null && _remainingUses! > 0) {
      _remainingUses = _remainingUses! - 1;
    }
  }

  void revoke() {
    _revoked = true;
  }

  Map<String, Object?> toJson({int? nowMicros}) {
    final now = nowMicros ?? DateTime.now().toUtc().microsecondsSinceEpoch;
    return {
      'id': id,
      'capability': capability,
      'grantedAtMicros': grantedAtMicros,
      if (expiresAtMicros != null) 'expiresAtMicros': expiresAtMicros,
      if (maxUses != null) 'maxUses': maxUses,
      if (_remainingUses != null) 'remainingUses': _remainingUses,
      'revoked': _revoked,
      'active': isActiveAt(now),
    };
  }
}

/// Live capability audit log & dynamic lease manager attached to a policy/session.
class QudsCapabilityAuditLog {
  QudsCapabilityAuditLog({this.maxEntries = 1000, this.clockMicros});

  final int maxEntries;
  final int Function()? clockMicros;

  final List<QudsAuditEntry> _entries = [];
  final List<QudsCapabilityLease> _leases = [];
  int _nextLeaseSeq = 1;

  int get _now =>
      clockMicros?.call() ?? DateTime.now().toUtc().microsecondsSinceEpoch;

  List<QudsAuditEntry> get entries => List.unmodifiable(_entries);

  List<QudsCapabilityLease> get activeLeases {
    final now = _now;
    return _leases.where((l) => l.isActiveAt(now)).toList(growable: false);
  }

  /// Grants a dynamic timed and/or use-counted lease for [capability].
  QudsCapabilityLease grantLease(
    String capability, {
    Duration? ttl,
    int? maxUses,
    Map<String, Object?> scope = const {},
  }) {
    final now = _now;
    final lease = QudsCapabilityLease(
      id: 'lease_${_nextLeaseSeq++}',
      capability: capability,
      grantedAtMicros: now,
      expiresAtMicros: ttl != null ? now + ttl.inMicroseconds : null,
      maxUses: maxUses,
      scope: scope,
    );
    _leases.add(lease);
    return lease;
  }

  /// Revokes a specific lease by [leaseId].
  bool revokeLease(String leaseId) {
    for (final l in _leases) {
      if (l.id == leaseId && !l.revoked) {
        l.revoke();
        return true;
      }
    }
    return false;
  }

  /// Immediately revokes all active leases matching [capabilityName].
  int revokeCapability(String capabilityName) {
    final now = _now;
    var count = 0;
    for (final l in _leases) {
      if (l.isActiveAt(now) && l.matches(capabilityName)) {
        l.revoke();
        count++;
      }
    }
    return count;
  }

  /// Revokes every active lease in one click.
  void revokeAll() {
    for (final l in _leases) {
      l.revoke();
    }
  }

  /// Checks for an active lease matching [capabilityName] (optionally consuming 1 use).
  QudsCapabilityLease? matchActiveLease(
    String capabilityName, {
    bool consume = false,
  }) {
    final now = _now;
    for (final l in _leases) {
      if (l.isActiveAt(now) && l.matches(capabilityName)) {
        if (consume) l.consumeUse();
        return l;
      }
    }
    return null;
  }

  /// Appends an audit entry with bounded ring-buffer retention.
  QudsAuditEntry record({
    required String capability,
    required String functionName,
    required SourceSpan span,
    required bool allowed,
    String argsSummary = '',
    String? reason,
    String? leaseId,
  }) {
    final entry = QudsAuditEntry(
      timestampMicros: _now,
      capability: capability,
      functionName: functionName,
      file: span.file,
      line: span.line,
      column: span.column,
      allowed: allowed,
      argsSummary: argsSummary,
      reason: reason,
      leaseId: leaseId,
    );
    if (_entries.length >= maxEntries) {
      _entries.removeAt(0);
    }
    _entries.add(entry);
    return entry;
  }

  String exportJson() => jsonEncode({
        'entries': [for (final e in _entries) e.toJson()],
        'activeLeases': [
          for (final l in activeLeases) l.toJson(nowMicros: _now)
        ],
      });

  void clear() => _entries.clear();
}

/// Builds the read-only `quds:audit` introspection module for a session's audit log.
QudsHostModule buildQudsAuditModule(QudsCapabilityAuditLog Function() getLog) {
  return QudsHostModule(
    uri: 'quds:audit',
    description:
        'Live capability audit trail & active lease inspection (entries, activeLeases, exportJson).',
    exports: {
      'entries': QudsNativeFunction(
        'audit.entries',
        (pos, named, ctx) => [for (final e in getLog().entries) e.toJson()],
        isSync: true,
      ),
      'activeLeases': QudsNativeFunction(
        'audit.activeLeases',
        (pos, named, ctx) =>
            [for (final l in getLog().activeLeases) l.toJson()],
        isSync: true,
      ),
      'count': QudsNativeFunction(
        'audit.count',
        (pos, named, ctx) => getLog().entries.length,
        isSync: true,
      ),
      'exportJson': QudsNativeFunction(
        'audit.exportJson',
        (pos, named, ctx) => getLog().exportJson(),
        isSync: true,
      ),
    },
  );
}
