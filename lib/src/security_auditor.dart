import 'dart:io';

import 'ast.dart';
import 'lexer.dart';
import 'parser.dart';

/// Risk level of a discovered capability usage during `quds audit`.
enum QudsAuditRisk { low, medium, high }

/// One capability/security finding discovered in a Quds source file.
class QudsSecurityFinding {
  const QudsSecurityFinding({
    required this.capability,
    required this.risk,
    required this.file,
    required this.line,
    required this.reason,
  });

  final String capability;
  final QudsAuditRisk risk;
  final String file;
  final int line;
  final String reason;

  @override
  String toString() =>
      '[${risk.name.toUpperCase()}] $file:$line ($capability) — $reason';
}

/// Full capability & security audit report for a Quds project or file set.
class QudsSecurityAuditReport {
  const QudsSecurityAuditReport({
    required this.filesScanned,
    required this.findings,
  });

  final int filesScanned;
  final List<QudsSecurityFinding> findings;

  int get highRiskCount =>
      findings.where((f) => f.risk == QudsAuditRisk.high).length;
  int get mediumRiskCount =>
      findings.where((f) => f.risk == QudsAuditRisk.medium).length;
  int get lowRiskCount =>
      findings.where((f) => f.risk == QudsAuditRisk.low).length;

  String formatSummary() {
    final buf = StringBuffer();
    buf.writeln('Quds Security Audit ($filesScanned file(s) scanned):');
    if (findings.isEmpty) {
      buf.writeln('  No elevated capabilities detected (pure sandbox-safe).');
      return buf.toString();
    }
    for (final f in findings) {
      buf.writeln('  $f');
    }
    buf.writeln(
      'Summary: $highRiskCount high, $mediumRiskCount medium, $lowRiskCount low risk finding(s).',
    );
    return buf.toString();
  }
}

const Map<String, (String cap, QudsAuditRisk risk, String reason)>
    _auditedImports = {
  'quds:ffi': (
    'native.ffi',
    QudsAuditRisk.high,
    'Imports native C FFI bridge (requires allowFfi: true in policy).'
  ),
  'dart:ffi': (
    'native.ffi',
    QudsAuditRisk.high,
    'Imports Dart native FFI directly.'
  ),
  'dart:io': (
    'sys.io',
    QudsAuditRisk.high,
    'Imports direct OS filesystem, process, and socket I/O.'
  ),
  'quds:workdir': (
    'fs.workdir',
    QudsAuditRisk.medium,
    'Reads or writes files in the application working directory.'
  ),
  'quds:storage': (
    'storage.kv',
    QudsAuditRisk.low,
    'Uses persistent key-value storage.'
  ),
  'quds:web': (
    'net.http',
    QudsAuditRisk.medium,
    'Uses HTTP server/client networking capabilities.'
  ),
  'quds:workers': (
    'sys.workers',
    QudsAuditRisk.low,
    'Spawns background compute workers.'
  ),
  'quds:mcp': (
    'ai.mcp',
    QudsAuditRisk.medium,
    'Exposes or invokes MCP AI tools.'
  ),
};

/// Audits [qudsFiles] by parsing their AST imports and capability annotations.
QudsSecurityAuditReport auditQudsFiles(List<File> qudsFiles) {
  final findings = <QudsSecurityFinding>[];
  for (final file in qudsFiles) {
    final src = file.readAsStringSync();
    final tokens = const Lexer().tokenize(src, file: file.path);
    final program = Parser(tokens).parse();

    for (final stmt in program.statements) {
      if (stmt is ImportDeclaration) {
        final base = stmt.uri.contains('::')
            ? stmt.uri.substring(0, stmt.uri.indexOf('::'))
            : stmt.uri;
        final hit = _auditedImports[base];
        if (hit != null) {
          findings.add(QudsSecurityFinding(
            capability: hit.$1,
            risk: hit.$2,
            file: file.path,
            line: stmt.span.line,
            reason: hit.$3,
          ));
        } else if (base.startsWith('host:')) {
          findings.add(QudsSecurityFinding(
            capability: base,
            risk: QudsAuditRisk.medium,
            file: file.path,
            line: stmt.span.line,
            reason: 'Imports host bridge module `$base`.',
          ));
        }
      }
    }
  }
  return QudsSecurityAuditReport(
    filesScanned: qudsFiles.length,
    findings: findings,
  );
}
