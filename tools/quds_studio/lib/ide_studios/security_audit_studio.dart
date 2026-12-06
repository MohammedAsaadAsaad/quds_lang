/// Workspace capability risk audit and hardcoded secrets scanner studio.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

// =============================================================================
// #5 — Security & Capability Audit Studio + Hardcoded Secrets Scanner
// =============================================================================

/// Single detected capability usage across the project.
class QudsDetectedCapability {
  const QudsDetectedCapability({
    required this.capability,
    required this.risk,
    required this.file,
    required this.line,
    required this.evidence,
  });

  final String capability;
  final String risk; // low, medium, high, critical
  final String file;
  final int line;
  final String evidence;
}

/// Hardcoded secret or sensitive token finding.
class QudsSecretFinding {
  const QudsSecretFinding({
    required this.kind,
    required this.severity,
    required this.file,
    required this.line,
    required this.maskedPreview,
  });

  final String kind;
  final String severity;
  final String file;
  final int line;
  final String maskedPreview;
}

/// Complete security & capability audit report.
class QudsSecurityAuditReport {
  const QudsSecurityAuditReport({
    required this.score,
    required this.filesScanned,
    required this.capabilities,
    required this.secrets,
    required this.recommendedPermissionsJson,
  });

  final int score;
  final int filesScanned;
  final List<QudsDetectedCapability> capabilities;
  final List<QudsSecretFinding> secrets;
  final String recommendedPermissionsJson;
}

/// Scans all workspace files for sensitive Quds capabilities (`net`, `fs`,
/// `shell`, `vault`, `hardware`, `web`) and hardcoded secrets.
QudsSecurityAuditReport auditQudsWorkspaceSecurity(
  Map<String, String> projectFiles,
) {
  final capabilities = <QudsDetectedCapability>[];
  final secrets = <QudsSecretFinding>[];
  final seenCaps = <String>{};

  final capRules = <({String cap, String risk, RegExp pattern})>[
    (
      cap: 'web.server',
      risk: 'medium',
      pattern: RegExp(r'quds:web|@web\.(get|post|put|delete)'),
    ),
    (
      cap: 'net.http',
      risk: 'medium',
      pattern: RegExp(r'quds:http|http\.(get|post|put|delete)|fetch\('),
    ),
    (
      cap: 'fs.write',
      risk: 'high',
      pattern: RegExp(r'quds:workdir|writeFile|writeText|File\('),
    ),
    (
      cap: 'shell.exec',
      risk: 'critical',
      pattern: RegExp(r'Process\.run|shell\.exec|quds:shell'),
    ),
    (
      cap: 'vault.secrets',
      risk: 'high',
      pattern: RegExp(r'quds:vault|vault\.(get|set|secret)'),
    ),
    (
      cap: 'hardware.sensors',
      risk: 'high',
      pattern: RegExp(r'quds:hardware|camera\.|gps\.|microphone\.'),
    ),
    (
      cap: 'storage.local',
      risk: 'low',
      pattern: RegExp(r'quds:storage|quds:data|storage\.'),
    ),
  ];

  final secretRules = <({String kind, String severity, RegExp pattern})>[
    (
      kind: 'API Key / Token',
      severity: 'critical',
      pattern: RegExp(
        r'''(api[_-]?key|secret[_-]?key|access[_-]?token)\s*[:=]\s*['"][A-Za-z0-9_\-]{12,}['"]''',
        caseSensitive: false,
      ),
    ),
    (
      kind: 'AWS Access Key',
      severity: 'critical',
      pattern: RegExp(r'AKIA[0-9A-Z]{16}'),
    ),
    (
      kind: 'Private Key Block',
      severity: 'critical',
      pattern: RegExp(r'-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----'),
    ),
    (
      kind: 'Hardcoded Password',
      severity: 'high',
      pattern: RegExp(
        r'''password\s*[:=]\s*['"][^'"]{6,}['"]''',
        caseSensitive: false,
      ),
    ),
  ];

  for (final entry in projectFiles.entries) {
    final lines = entry.value.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final rule in capRules) {
        if (rule.pattern.hasMatch(line)) {
          final key = '${rule.cap}@${entry.key}';
          if (seenCaps.add(key)) {
            capabilities.add(QudsDetectedCapability(
              capability: rule.cap,
              risk: rule.risk,
              file: entry.key,
              line: i + 1,
              evidence: line.trim(),
            ));
          }
        }
      }
      for (final sRule in secretRules) {
        final m = sRule.pattern.firstMatch(line);
        if (m != null) {
          final raw = m.group(0)!;
          final masked = raw.length > 10
              ? '${raw.substring(0, 6)}••••••${raw.substring(raw.length - 3)}'
              : '••••••••';
          secrets.add(QudsSecretFinding(
            kind: sRule.kind,
            severity: sRule.severity,
            file: entry.key,
            line: i + 1,
            maskedPreview: masked,
          ));
        }
      }
    }
  }

  var score = 100;
  for (final c in capabilities) {
    if (c.risk == 'critical') score -= 18;
    if (c.risk == 'high') score -= 8;
    if (c.risk == 'medium') score -= 3;
  }
  for (final s in secrets) {
    score -= s.severity == 'critical' ? 22 : 12;
  }
  score = score.clamp(12, 100);

  final uniqueCapNames = capabilities.map((c) => c.capability).toSet().toList()
    ..sort();
  final manifestSnippet = const JsonEncoder.withIndent('  ').convert({
    'permissions': uniqueCapNames,
    'sandbox': 'strict',
    'auditVersion': 'quds-1.2',
  });

  return QudsSecurityAuditReport(
    score: score,
    filesScanned: projectFiles.length,
    capabilities: capabilities,
    secrets: secrets,
    recommendedPermissionsJson: manifestSnippet,
  );
}

/// Feature #5 — Security & Capability Audit Studio.
class QudsSecurityAuditStudioWidget extends StatefulWidget {
  const QudsSecurityAuditStudioWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onSyncPermissions,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onSyncPermissions;
  final VoidCallback onClose;

  @override
  State<QudsSecurityAuditStudioWidget> createState() =>
      _QudsSecurityAuditStudioWidgetState();
}

class _QudsSecurityAuditStudioWidgetState
    extends State<QudsSecurityAuditStudioWidget> {
  bool _synced = false;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final report = auditQudsWorkspaceSecurity(widget.projectFiles);
    final scoreColor = report.score >= 85
        ? const Color(0xFF10B981)
        : report.score >= 60
            ? const Color(0xFFF59E0B)
            : const Color(0xFFEF4444);

    return Material(
      key: const Key('ide_security_audit_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: panel,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_rounded,
                    size: 18, color: Color(0xFF10B981)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو تدقيق الأمان والصلاحيات وكشف الأسرار'
                        : 'Security & Capability Audit Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilledButton.icon(
                  key: const Key('ide_security_sync_btn'),
                  onPressed: () {
                    widget.onSyncPermissions(report.recommendedPermissionsJson);
                    setState(() => _synced = true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                  icon: Icon(_synced ? Icons.check : Icons.sync_lock_rounded,
                      size: 14),
                  label: Text(
                    _synced
                        ? (widget.arabic
                            ? 'تمت مزامنة quds_app.json'
                            : 'Synced to quds_app.json')
                        : (widget.arabic
                            ? 'مزامنة الصلاحيات إلى quds_app.json'
                            : 'Sync to quds_app.json'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          // Score & KPI summary bar
          Container(
            margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: scoreColor, width: 4),
                    color: scoreColor.withValues(alpha: 0.12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${report.score}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: scoreColor,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _statBox(
                        widget.arabic ? 'الملفات المفحوصة' : 'Files Scanned',
                        '${report.filesScanned}',
                        const Color(0xFF38BDF8),
                        text,
                        muted,
                      ),
                      _statBox(
                        widget.arabic ? 'الصلاحيات المكتشفة' : 'Capabilities',
                        '${report.capabilities.length}',
                        const Color(0xFFA78BFA),
                        text,
                        muted,
                      ),
                      _statBox(
                        widget.arabic ? 'تنبيهات الأسرار' : 'Secret Alerts',
                        '${report.secrets.length}',
                        report.secrets.isEmpty
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                        text,
                        muted,
                      ),
                      _statBox(
                        widget.arabic ? 'مستوى العزل' : 'Sandbox Mode',
                        'Strict Ed25519',
                        const Color(0xFF10B981),
                        text,
                        muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Capabilities Risk Matrix
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.all(10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.arabic
                              ? 'مصفوفة الصلاحيات المكتشفة (Capability Audit)'
                              : 'Detected Capabilities Risk Matrix',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: report.capabilities.isEmpty
                              ? Center(
                                  child: Text(
                                    widget.arabic
                                        ? 'لا توجد صلاحيات حساسة مطلوبة — تطبيق معزول بالكامل ✓'
                                        : 'Zero privileged capabilities required ✓',
                                    style: const TextStyle(
                                        color: Color(0xFF10B981), fontSize: 12),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: report.capabilities.length,
                                  itemBuilder: (ctx, i) {
                                    final c = report.capabilities[i];
                                    final rColor = _riskColor(c.risk);
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 7),
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: rColor.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color:
                                                rColor.withValues(alpha: 0.35)),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: rColor,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              c.risk.toUpperCase(),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${c.capability}  (${c.file}:${c.line})',
                                                  style: TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12,
                                                    color: text,
                                                  ),
                                                ),
                                                Text(
                                                  c.evidence,
                                                  style: TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 11,
                                                    color: muted,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Secrets scanner & manifest preview
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.arabic
                              ? 'فحص الأسرار والمفاتيح المكشوفة'
                              : 'Hardcoded Secrets Scanner',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5),
                        ),
                        const SizedBox(height: 8),
                        if (report.secrets.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              widget.arabic
                                  ? '✓ لم يتم العثور على مفاتيح API أو كلمات مرور مكشوفة في ملفات المشروع.'
                                  : '✓ Zero hardcoded API keys or passwords detected.',
                              style: const TextStyle(
                                  color: Color(0xFF34D399), fontSize: 12),
                            ),
                          )
                        else
                          ...report.secrets.map(
                            (s) => Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: const Color(0xFFEF4444)
                                        .withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                '⚠ ${s.kind} @ ${s.file}:${s.line}  (${s.maskedPreview})',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  color: Color(0xFFFCA5A5),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 12),
                        Text(
                          widget.arabic
                              ? 'سياسة quds_app.json المقترحة'
                              : 'Recommended quds_app.json Policy',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                report.recommendedPermissionsJson,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  color: Color(0xFF7DD3FC),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _riskColor(String risk) {
    switch (risk) {
      case 'critical':
        return const Color(0xFFEF4444);
      case 'high':
        return const Color(0xFFF97316);
      case 'medium':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF10B981);
    }
  }

  Widget _statBox(
      String label, String value, Color accent, Color text, Color muted) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, color: muted)),
          Text(
            value,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800, color: accent),
          ),
        ],
      ),
    );
  }
}
