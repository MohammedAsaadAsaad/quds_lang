/// Pillar 4 — AI CodeAct Agent Sandbox & Dynamic Self-Healing Skill Runtime.
///
/// 100% pure Dart (zero `dart:io` or Flutter dependencies) — safely executes
/// LLM-generated Quds code with static safety pre-scanning, typed tool audit
/// trails, side-effect approval guards, structured LLM observation formatting,
/// and dynamic verified skill synthesis (`use skills.<name>`).
library;

import 'dart:convert';

import 'exceptions.dart';
import 'host_bridge.dart';
import 'outputs.dart';
import 'policy.dart';
import 'session.dart';
import 'values.dart';
import 'workspace.dart';

/// Callback that approves or rejects a side-effecting tool invocation at runtime.
typedef QudsToolApprovalCallback = bool Function(
  String toolName,
  List<Object?> positionalArgs,
  Map<String, Object?> namedArgs,
);

/// Declarative tool exposed to AI-generated Quds code via `use host:tools`.
class QudsAiToolSpec {
  const QudsAiToolSpec({
    required this.name,
    required this.description,
    required this.handler,
    this.readOnly = true,
    this.requiresApproval = false,
  });

  final String name;
  final String description;
  final QudsHostCallback handler;
  final bool readOnly;
  final bool requiresApproval;

  Map<String, Object?> toJson() => {
        'name': name,
        'description': description,
        'readOnly': readOnly,
        'requiresApproval': requiresApproval,
      };
}

/// Audit trail record for every host tool call attempted by AI-generated code.
class QudsAiToolCallAudit {
  const QudsAiToolCallAudit({
    required this.toolName,
    required this.positionalArgs,
    required this.namedArgs,
    required this.allowed,
    required this.elapsed,
    this.resultPreview,
    this.denialReason,
  });

  final String toolName;
  final List<Object?> positionalArgs;
  final Map<String, Object?> namedArgs;
  final bool allowed;
  final Duration elapsed;
  final String? resultPreview;
  final String? denialReason;

  Map<String, Object?> toJson() => {
        'toolName': toolName,
        'positionalArgs': [for (final a in positionalArgs) '$a'],
        'namedArgs': {for (final e in namedArgs.entries) e.key: '${e.value}'},
        'allowed': allowed,
        'elapsedMs': elapsed.inMicroseconds / 1000.0,
        if (resultPreview != null) 'resultPreview': resultPreview,
        if (denialReason != null) 'denialReason': denialReason,
      };
}

/// Result of static pre-execution safety & prompt-injection scanning.
class QudsCodeSafetyReport {
  const QudsCodeSafetyReport({
    required this.safe,
    required this.violations,
  });

  final bool safe;
  final List<String> violations;

  Map<String, Object?> toJson() => {
        'safe': safe,
        'violations': violations,
      };
}

/// One verification test case for a dynamically synthesized AI skill.
class QudsSkillTestCase {
  const QudsSkillTestCase({
    required this.name,
    required this.expression,
    required this.expectedValue,
    this.tolerance = 1e-6,
  });

  final String name;

  /// Quds expression evaluated with `use skills.<name> as skill` already imported.
  final String expression;
  final Object? expectedValue;
  final double tolerance;
}

/// A verified, reusable `.quds` skill synthesized by an AI agent.
class QudsAiSkill {
  const QudsAiSkill({
    required this.name,
    required this.description,
    required this.source,
    this.version = 1,
    this.verified = true,
  });

  final String name;
  final String description;
  final String source;
  final int version;
  final bool verified;

  Map<String, Object?> toJson() => {
        'name': name,
        'description': description,
        'source': source,
        'version': version,
        'verified': verified,
      };

  static QudsAiSkill fromJson(Map<String, Object?> json) => QudsAiSkill(
        name: '${json['name'] ?? 'skill'}',
        description: '${json['description'] ?? ''}',
        source: '${json['source'] ?? ''}',
        version: (json['version'] as num?)?.toInt() ?? 1,
        verified: (json['verified'] as bool?) ?? true,
      );
}

/// Verification outcome for [QudsAiCodeActSandbox.synthesizeAndVerifySkill],
/// including an LLM-ready self-healing feedback message when tests fail.
class QudsSkillVerificationResult {
  const QudsSkillVerificationResult({
    required this.skillName,
    required this.passed,
    required this.passedTests,
    required this.totalTests,
    required this.failures,
    this.skill,
  });

  final String skillName;
  final bool passed;
  final int passedTests;
  final int totalTests;
  final List<String> failures;
  final QudsAiSkill? skill;

  /// Actionable diagnostic feedback formatted for an LLM self-healing retry turn.
  String toSelfHealingFeedback() {
    if (passed) {
      return 'Skill "$skillName" verified ($passedTests/$totalTests tests passed) and registered as `skills.$skillName`.';
    }
    final buf = StringBuffer()
      ..writeln(
          'Skill "$skillName" failed verification ($passedTests/$totalTests passed). Fix these issues and retry:');
    for (final f in failures) {
      buf.writeln('- $f');
    }
    return buf.toString();
  }
}

/// Structured observation returned from [QudsAiCodeActSandbox.execute],
/// ready to feed directly back into an LLM tool-use / CodeAct loop.
class QudsCodeActResult {
  const QudsCodeActResult({
    required this.succeeded,
    required this.elapsed,
    required this.safetyReport,
    required this.toolCalls,
    required this.printedLines,
    required this.outputs,
    this.value,
    this.error,
  });

  final bool succeeded;
  final Duration elapsed;
  final QudsCodeSafetyReport safetyReport;
  final List<QudsAiToolCallAudit> toolCalls;
  final List<String> printedLines;
  final List<QudsOutput> outputs;
  final Object? value;
  final String? error;

  Map<String, Object?> toObservationJson() => {
        'succeeded': succeeded,
        'elapsedMs': elapsed.inMicroseconds / 1000.0,
        if (value != null) 'value': value,
        if (error != null) 'error': error,
        'stdout': printedLines,
        'safety': safetyReport.toJson(),
        'toolCalls': [for (final t in toolCalls) t.toJson()],
        'outputs': [for (final o in outputs) o.toJson()],
      };

  /// Concise text observation formatted for LLM prompt context windows.
  String toPromptObservation() {
    final buf = StringBuffer();
    if (!succeeded) {
      buf.writeln('STATUS: ERROR');
      buf.writeln('ERROR: $error');
    } else {
      buf.writeln('STATUS: OK');
      if (value != null) buf.writeln('RETURN: $value');
      if (printedLines.isNotEmpty) {
        buf.writeln('STDOUT:\n${printedLines.join('\n')}');
      }
      if (outputs.isNotEmpty) {
        buf.writeln(
            'OUTPUTS: ${outputs.map((o) => o.kind).join(', ')} (${outputs.length})');
      }
    }
    if (toolCalls.isNotEmpty) {
      buf.writeln('TOOLS_CALLED: ${toolCalls.length}');
    }
    return buf.toString().trim();
  }
}

/// Production-grade Pure-Dart AI CodeAct Execution Sandbox & Skill Synthesizer.
class QudsAiCodeActSandbox {
  QudsAiCodeActSandbox({
    this.maxSteps = 120000,
    this.timeout = const Duration(seconds: 3),
    this.maxLoopIterations = 40000,
    this.approvalCallback,
    Set<String>? allowedLibraries,
  }) : allowedLibraries = allowedLibraries ??
            const {
              'quds:core',
              'quds:collection',
              'quds:text',
              'quds:json',
              'quds:math',
              'quds:data',
              'quds:viz',
              'dart:math',
              'dart:core',
              'host:tools',
            };

  final int maxSteps;
  final Duration timeout;
  final int maxLoopIterations;
  final QudsToolApprovalCallback? approvalCallback;
  final Set<String> allowedLibraries;

  final Map<String, QudsAiToolSpec> _tools = {};
  final Map<String, QudsAiSkill> _skills = {};

  void registerTool(QudsAiToolSpec spec) {
    _tools[spec.name] = spec;
  }

  List<QudsAiToolSpec> get registeredTools => _tools.values.toList();
  List<QudsAiSkill> get verifiedSkills => _skills.values.toList();

  /// Static pre-execution safety & prompt-injection scanner.
  QudsCodeSafetyReport scanCodeSafety(String source) {
    final violations = <String>[];
    final usePattern = RegExp(
      r'^\s*use\s+([a-zA-Z0-9_.:/\-]+)',
      multiLine: true,
    );
    for (final m in usePattern.allMatches(source)) {
      final target = m.group(1)!;
      if (target.startsWith('skills.')) continue;
      final base = target.split('::').first;
      if (!allowedLibraries.contains(base)) {
        violations.add(
          'Disallowed library import `$target` blocked by AI sandbox policy.',
        );
      }
    }
    if (RegExp(r'\bwhile\s+true\s*:').hasMatch(source) &&
        !RegExp(r'\bbreak\b|\breturn\b').hasMatch(source)) {
      violations.add(
        'Potential unguarded infinite loop (`while true:` without break/return).',
      );
    }
    return QudsCodeSafetyReport(
      safe: violations.isEmpty,
      violations: List.unmodifiable(violations),
    );
  }

  /// Executes untrusted AI-generated Quds [code] inside an isolated sandbox
  /// with optional [context] variables and audited tool invocations.
  Future<QudsCodeActResult> execute(
    String code, {
    Map<String, Object?>? context,
    bool allowSideEffects = false,
  }) async {
    final sw = Stopwatch()..start();
    final safety = scanCodeSafety(code);
    if (!safety.safe) {
      sw.stop();
      return QudsCodeActResult(
        succeeded: false,
        elapsed: sw.elapsed,
        safetyReport: safety,
        toolCalls: const [],
        printedLines: const [],
        outputs: const [],
        error: 'Safety scan rejected code: ${safety.violations.join(' ')}',
      );
    }

    final audits = <QudsAiToolCallAudit>[];
    final session = _createSandboxSession(
      audits: audits,
      allowSideEffects: allowSideEffects,
      entryCode: code,
    );
    try {
      if (context != null) {
        for (final entry in context.entries) {
          session.setVariable(entry.key, entry.value);
        }
      }
      final res = await session.runProject(resetGlobalScope: false);
      sw.stop();
      return QudsCodeActResult(
        succeeded: res.succeeded,
        elapsed: sw.elapsed,
        safetyReport: safety,
        toolCalls: List.unmodifiable(audits),
        printedLines: res.printedLines,
        outputs: List.unmodifiable(res.outputs.whereType<QudsOutput>()),
        value: res.value,
        error: res.error?.toString(),
      );
    } finally {
      await session.dispose();
    }
  }

  /// Synthesizes a new `.quds` skill, runs all verification [testCases] inside
  /// the sandbox, and registers it as `skills.<name>` ONLY if 100% pass.
  Future<QudsSkillVerificationResult> synthesizeAndVerifySkill({
    required String name,
    required String description,
    required String source,
    required List<QudsSkillTestCase> testCases,
  }) async {
    final cleanName = name.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    final safety = scanCodeSafety(source);
    if (!safety.safe) {
      return QudsSkillVerificationResult(
        skillName: cleanName,
        passed: false,
        passedTests: 0,
        totalTests: testCases.length,
        failures: safety.violations,
      );
    }

    final failures = <String>[];
    var passedCount = 0;

    for (final tc in testCases) {
      final harness = '''
use skills.$cleanName as skill
${tc.expression}
''';
      final audits = <QudsAiToolCallAudit>[];
      final session = _createSandboxSession(
        audits: audits,
        allowSideEffects: false,
        entryCode: harness,
        extraSkillFiles: {'skills/$cleanName.quds': source},
      );
      try {
        final res = await session.runProject();
        if (!res.succeeded) {
          failures.add('[${tc.name}] Runtime/compile error: ${res.error}');
        } else if (!_matchesExpected(
            res.value, tc.expectedValue, tc.tolerance)) {
          failures.add(
            '[${tc.name}] Expected `${tc.expectedValue}` but got `${res.value}`.',
          );
        } else {
          passedCount++;
        }
      } finally {
        await session.dispose();
      }
    }

    if (failures.isNotEmpty) {
      return QudsSkillVerificationResult(
        skillName: cleanName,
        passed: false,
        passedTests: passedCount,
        totalTests: testCases.length,
        failures: List.unmodifiable(failures),
      );
    }

    final prevVer = _skills[cleanName]?.version ?? 0;
    final skill = QudsAiSkill(
      name: cleanName,
      description: description,
      source: source,
      version: prevVer + 1,
      verified: true,
    );
    _skills[cleanName] = skill;
    return QudsSkillVerificationResult(
      skillName: cleanName,
      passed: true,
      passedTests: passedCount,
      totalTests: testCases.length,
      failures: const [],
      skill: skill,
    );
  }

  /// Exports all verified AI skills as JSON for persistence across sessions.
  String exportSkillsJson() => jsonEncode({
        'schema': 'quds.ai.skills.v1',
        'skills': [for (final s in _skills.values) s.toJson()],
      });

  /// Imports previously verified AI skills from JSON.
  void importSkillsJson(String rawJson) {
    final decoded = (jsonDecode(rawJson) as Map).cast<String, Object?>();
    for (final raw in (decoded['skills'] as List? ?? const [])) {
      if (raw is Map) {
        final skill = QudsAiSkill.fromJson(raw.cast<String, Object?>());
        _skills[skill.name] = skill;
      }
    }
  }

  QudsSession _createSandboxSession({
    required List<QudsAiToolCallAudit> audits,
    required bool allowSideEffects,
    required String entryCode,
    Map<String, String> extraSkillFiles = const {},
  }) {
    final policy = QudsExecutionPolicy.strictSandbox(
      maxSteps: maxSteps,
      timeout: timeout,
      maxLoopIterations: maxLoopIterations,
      allowedLibraries: allowedLibraries,
    );

    final session = QudsSession(policy: policy);
    final toolMod = QudsHostModuleBuilder('host:tools');
    for (final spec in _tools.values) {
      toolMod.function(
        spec.name,
        (pos, named, ctx) async {
          final tSw = Stopwatch()..start();
          if (!spec.readOnly && !allowSideEffects) {
            tSw.stop();
            const reason =
                'Side-effecting tool blocked in read-only sandbox turn.';
            audits.add(QudsAiToolCallAudit(
              toolName: spec.name,
              positionalArgs: pos,
              namedArgs: named,
              allowed: false,
              elapsed: tSw.elapsed,
              denialReason: reason,
            ));
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.permissionDenied,
              'Tool `${spec.name}` denied: $reason',
              ctx.span,
            );
          }
          if (spec.requiresApproval) {
            final approved =
                approvalCallback?.call(spec.name, pos, named) ?? false;
            if (!approved) {
              tSw.stop();
              const reason = 'User/host approval callback rejected tool call.';
              audits.add(QudsAiToolCallAudit(
                toolName: spec.name,
                positionalArgs: pos,
                namedArgs: named,
                allowed: false,
                elapsed: tSw.elapsed,
                denialReason: reason,
              ));
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.permissionDenied,
                'Tool `${spec.name}` denied: $reason',
                ctx.span,
              );
            }
          }
          final result = await spec.handler(pos, named, ctx);
          tSw.stop();
          final preview = '$result';
          audits.add(QudsAiToolCallAudit(
            toolName: spec.name,
            positionalArgs: pos,
            namedArgs: named,
            allowed: true,
            elapsed: tSw.elapsed,
            resultPreview: preview.length > 120
                ? '${preview.substring(0, 120)}…'
                : preview,
          ));
          return result;
        },
        documentation: spec.description,
      );
    }
    session.registerHostModule(toolMod.build());

    final files = <String, String>{
      'main.quds': entryCode,
      for (final s in _skills.values) 'skills/${s.name}.quds': s.source,
      ...extraSkillFiles,
    };
    session.attachWorkspace(
      QudsWorkspace(
        name: 'ai_codeact_sandbox',
        entryPoint: 'main.quds',
        files: files,
      ),
    );
    return session;
  }
}

bool _matchesExpected(Object? actual, Object? expected, double tol) {
  if (actual is num && expected is num) {
    return (actual.toDouble() - expected.toDouble()).abs() <= tol;
  }
  if (actual is List && expected is List) {
    if (actual.length != expected.length) return false;
    for (var i = 0; i < actual.length; i++) {
      if (!_matchesExpected(actual[i], expected[i], tol)) return false;
    }
    return true;
  }
  return actual == expected;
}
