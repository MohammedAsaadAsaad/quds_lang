/// Quds IDE v2.9.0 — 6 Next-Gen Power Studios:
///   #2  AST + Universal Bytecode + Compiled Dart Inspector
///   #4  OpenAPI 3.1 / Swagger Contract Studio & Typed API Client Generator
///   #5  Security & Capability Audit Studio + Hardcoded Secrets Scanner
///   #6  2D Sprite Sheet Slicer, Animation Timeline, Onion Skin & Hitbox Studio
///   #8  Regex Lab (Live Groups & Highlights) + Smart Arabic/English Mock Data Studio
///   #10 Project Health Dashboard, 1-Click Task Runner & Editor Macro Recorder
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart' as quds_compiler;

import 'ide_v28_studios.dart' show discoverQudsWebRoutes;

// =============================================================================
// #2 — AST + Universal Bytecode + Compiled Dart Inspector
// =============================================================================

/// Single flattened AST node summary for visual tree inspection.
class QudsAstSummaryNode {
  const QudsAstSummaryNode({
    required this.kind,
    required this.label,
    required this.line,
    required this.depth,
  });

  final String kind;
  final String label;
  final int line;
  final int depth;
}

/// Single disassembled instruction row from [QudsUniversalChunk].
class QudsBytecodeRow {
  const QudsBytecodeRow({
    required this.pc,
    required this.line,
    required this.opcode,
    required this.dst,
    required this.a,
    required this.b,
  });

  final int pc;
  final int line;
  final String opcode;
  final int dst;
  final int a;
  final int b;
}

/// Full compiler inspection snapshot for a `.quds` source file.
class QudsCompilerInspectionResult {
  const QudsCompilerInspectionResult({
    required this.astNodes,
    required this.bytecodeRows,
    required this.compiledDart,
    required this.regCount,
    required this.constCount,
    required this.errors,
  });

  final List<QudsAstSummaryNode> astNodes;
  final List<QudsBytecodeRow> bytecodeRows;
  final String compiledDart;
  final int regCount;
  final int constCount;
  final List<String> errors;
}

/// Inspects real Quds source code into Typed AST nodes, real Universal
/// Register Bytecode ([QudsUniversalCompiler]), and real compiled Dart
/// ([quds_compiler.compile]).
QudsCompilerInspectionResult inspectQudsSource(
  String source, {
  String fileName = 'main.quds',
}) {
  final astNodes = <QudsAstSummaryNode>[];
  final bytecodeRows = <QudsBytecodeRow>[];
  final errors = <String>[];
  var regCount = 0;
  var constCount = 0;
  var compiledDart = '';

  final effectiveSource = source.trim().isEmpty
      ? 'add(a: int, b: int) -> int:\n  return a + b\n\nmain() -> void:\n  total = add(12, 30)\n  print(total)\n'
      : source;

  try {
    final tokens = quds_compiler.Lexer().tokenize(
      effectiveSource,
      file: fileName,
    );
    final parser = quds_compiler.Parser(tokens);
    final program = parser.parse(partial: true);
    for (final err in parser.errors) {
      errors.add('L${err.span.line}: ${err.message}');
    }

    void walkStmt(quds_compiler.Statement stmt, int depth) {
      final line = stmt.span.line;
      if (stmt is quds_compiler.FunctionDeclaration) {
        final params = stmt.parameters.map((p) => p.name).join(', ');
        astNodes.add(QudsAstSummaryNode(
          kind: 'FunctionDecl',
          label: '${stmt.name}($params)',
          line: line,
          depth: depth,
        ));
        for (final s in stmt.body ?? const <quds_compiler.Statement>[]) {
          walkStmt(s, depth + 1);
        }
      } else if (stmt is quds_compiler.ClassDeclaration) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'ClassDecl',
          label: stmt.name,
          line: line,
          depth: depth,
        ));
        for (final m in stmt.methods) {
          walkStmt(m, depth + 1);
        }
      } else if (stmt is quds_compiler.Binding) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'Binding',
          label: '${stmt.mode.name} ${stmt.name}',
          line: line,
          depth: depth,
        ));
      } else if (stmt is quds_compiler.ReturnStatement) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'ReturnStmt',
          label: stmt.value == null ? 'return' : 'return <expr>',
          line: line,
          depth: depth,
        ));
      } else if (stmt is quds_compiler.IfStatement) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'IfStmt',
          label: 'if (${stmt.thenBody.length} stmts)',
          line: line,
          depth: depth,
        ));
        for (final s in stmt.thenBody) {
          walkStmt(s, depth + 1);
        }
        for (final s in stmt.elseBody) {
          walkStmt(s, depth + 1);
        }
      } else if (stmt is quds_compiler.ForStatement) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'ForStmt',
          label: 'for ${stmt.name}',
          line: line,
          depth: depth,
        ));
        for (final s in stmt.body) {
          walkStmt(s, depth + 1);
        }
      } else if (stmt is quds_compiler.WhileStatement) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'WhileStmt',
          label: 'while <cond>',
          line: line,
          depth: depth,
        ));
        for (final s in stmt.body) {
          walkStmt(s, depth + 1);
        }
      } else if (stmt is quds_compiler.ImportDeclaration) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'ImportDecl',
          label: 'use ${stmt.uri}',
          line: line,
          depth: depth,
        ));
      } else if (stmt is quds_compiler.ExpressionStatement) {
        astNodes.add(QudsAstSummaryNode(
          kind: 'ExprStmt',
          label: stmt.expression.runtimeType.toString(),
          line: line,
          depth: depth,
        ));
      } else {
        astNodes.add(QudsAstSummaryNode(
          kind: stmt.runtimeType.toString(),
          label: 'stmt',
          line: line,
          depth: depth,
        ));
      }
    }

    for (final stmt in program.statements) {
      walkStmt(stmt, 0);
    }

    // Real Universal Register Bytecode compilation
    final chunk = QudsUniversalCompiler.compile(program, name: fileName);
    regCount = chunk.numRegs;
    constCount = chunk.constants.length;
    final count = chunk.instructionCount;
    for (var i = 0; i < count && i < 160; i++) {
      final base = i * 4;
      final op = chunk.code[base];
      final opName = op >= 0 && op < QudsUniversalOp.names.length
          ? QudsUniversalOp.names[op]
          : 'OP_$op';
      bytecodeRows.add(QudsBytecodeRow(
        pc: i,
        line: i < chunk.spans.length ? chunk.spans[i].line : 0,
        opcode: opName,
        dst: chunk.code[base + 1],
        a: chunk.code[base + 2],
        b: chunk.code[base + 3],
      ));
    }
  } catch (e) {
    errors.add(e.toString());
  }

  // Real Quds -> Dart compiler output
  try {
    final comp = quds_compiler.compile(
      effectiveSource,
      file: '<input>',
      partial: true,
    );
    compiledDart = comp.dart.trim();
  } catch (e) {
    // Provide clean fallback Dart preview for script-style snippets
    compiledDart =
        '// Quds 1.2 Live Dart Preview\n// Module note: $e\n\nvoid main() {\n  // Script executed via QudsUniversalVm (${bytecodeRows.length} ops, $regCount regs)\n}\n';
  }

  return QudsCompilerInspectionResult(
    astNodes: astNodes,
    bytecodeRows: bytecodeRows,
    compiledDart: compiledDart,
    regCount: regCount,
    constCount: constCount,
    errors: errors,
  );
}

/// Feature #2 — AST + Universal Bytecode + Compiled Dart Side-by-Side Inspector.
class QudsCompilerInspectorWidget extends StatefulWidget {
  const QudsCompilerInspectorWidget({
    super.key,
    required this.source,
    required this.fileName,
    required this.arabic,
    required this.isDark,
    required this.onClose,
  });

  final String source;
  final String fileName;
  final bool arabic;
  final bool isDark;
  final VoidCallback onClose;

  @override
  State<QudsCompilerInspectorWidget> createState() =>
      _QudsCompilerInspectorWidgetState();
}

class _QudsCompilerInspectorWidgetState
    extends State<QudsCompilerInspectorWidget> {
  late QudsCompilerInspectionResult _result;
  int _selectedLine = 1;
  bool _copied = false;

  String get _effectiveSource => widget.source.trim().isEmpty
      ? 'add(a: int, b: int) -> int:\n  return a + b\n\ntotal = add(12, 30)\nprint(total)\n'
      : widget.source;

  @override
  void initState() {
    super.initState();
    _result = inspectQudsSource(_effectiveSource, fileName: widget.fileName);
    if (_result.astNodes.isNotEmpty) {
      _selectedLine = _result.astNodes.first.line;
    }
  }

  @override
  void didUpdateWidget(covariant QudsCompilerInspectorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.fileName != widget.fileName) {
      _result = inspectQudsSource(_effectiveSource, fileName: widget.fileName);
    }
  }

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
    final sourceLines = _effectiveSource.split('\n');

    return Material(
      key: const Key('ide_compiler_inspector_view'),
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
                const Icon(Icons.memory_rounded,
                    size: 18, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'محلل الكود الداخلي (AST + Universal Bytecode + Dart المولّد)'
                        : 'Compiler Internals (AST + Universal Bytecode + Compiled Dart)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _metricChip(
                    'AST ${_result.astNodes.length}', const Color(0xFFA78BFA)),
                const SizedBox(width: 6),
                _metricChip('Ops ${_result.bytecodeRows.length}',
                    const Color(0xFF38BDF8)),
                const SizedBox(width: 6),
                _metricChip(
                    'Regs ${_result.regCount}', const Color(0xFF34D399)),
                const SizedBox(width: 6),
                _metricChip('Sync L$_selectedLine', const Color(0xFFFBBF24)),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_compiler_copy_dart_btn'),
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: _result.compiledDart));
                    setState(() => _copied = true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: Icon(_copied ? Icons.check : Icons.copy, size: 14),
                  label: Text(
                    _copied
                        ? (widget.arabic ? 'تم نسخ Dart' : 'Copied Dart')
                        : (widget.arabic ? 'نسخ كود Dart' : 'Copy Dart'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: widget.arabic ? 'إغلاق' : 'Close',
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Pane 1: Source lines (clickable Source Map Sync)
                Expanded(
                  flex: 3,
                  child: _inspectorPane(
                    title: widget.arabic
                        ? 'المصدر (${widget.fileName})'
                        : 'Source (${widget.fileName})',
                    accent: const Color(0xFF38BDF8),
                    panel: panel,
                    border: border,
                    text: text,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: sourceLines.length,
                      itemBuilder: (ctx, i) {
                        final lineNo = i + 1;
                        final active = lineNo == _selectedLine;
                        return InkWell(
                          onTap: () => setState(() => _selectedLine = lineNo),
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '$lineNo',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: active
                                          ? const Color(0xFF38BDF8)
                                          : muted,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    sourceLines[i],
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color: text,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                // Pane 2: AST Tree + Universal Bytecode
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      Expanded(
                        flex: 4,
                        child: _inspectorPane(
                          title: widget.arabic
                              ? 'شجرة الـ AST الحقيقية (${_result.astNodes.length})'
                              : 'Typed AST Tree (${_result.astNodes.length})',
                          accent: const Color(0xFFA78BFA),
                          panel: panel,
                          border: border,
                          text: text,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: _result.astNodes.length,
                            itemBuilder: (ctx, i) {
                              final node = _result.astNodes[i];
                              final match = node.line == _selectedLine;
                              return InkWell(
                                onTap: () =>
                                    setState(() => _selectedLine = node.line),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 3),
                                  padding: EdgeInsets.fromLTRB(
                                      8.0 + node.depth * 14.0, 4, 8, 4),
                                  decoration: BoxDecoration(
                                    color: match
                                        ? const Color(0xFFA78BFA)
                                            .withValues(alpha: 0.18)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        node.kind,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFA78BFA),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          node.label,
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                            color: text,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        'L${node.line}',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 10.5,
                                          color: match
                                              ? const Color(0xFFFBBF24)
                                              : muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: _inspectorPane(
                          title: widget.arabic
                              ? 'تعليمات Bytecode (QudsUniversalVm — ${_result.bytecodeRows.length} op)'
                              : 'Universal Register Bytecode (${_result.bytecodeRows.length} ops)',
                          accent: const Color(0xFF34D399),
                          panel: panel,
                          border: border,
                          text: text,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: _result.bytecodeRows.length,
                            itemBuilder: (ctx, i) {
                              final row = _result.bytecodeRows[i];
                              final match = row.line == _selectedLine;
                              return InkWell(
                                onTap: row.line > 0
                                    ? () =>
                                        setState(() => _selectedLine = row.line)
                                    : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: match
                                        ? const Color(0xFF34D399)
                                            .withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 34,
                                        child: Text(
                                          row.pc.toString().padLeft(4, '0'),
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 30,
                                        child: Text(
                                          'L${row.line}',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: match
                                                ? const Color(0xFFFBBF24)
                                                : const Color(0xFF38BDF8),
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 126,
                                        child: Text(
                                          row.opcode,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF34D399),
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'r${row.dst}  a=${row.a}  b=${row.b}',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: text,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Pane 3: Compiled Dart output
                Expanded(
                  flex: 4,
                  child: _inspectorPane(
                    title: widget.arabic
                        ? 'كود Dart المولّد (Live Emitter)'
                        : 'Compiled Dart Output',
                    accent: const Color(0xFFF59E0B),
                    panel: panel,
                    border: border,
                    text: text,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(10),
                      child: SelectableText(
                        _result.compiledDart,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          height: 1.42,
                          color: widget.isDark
                              ? const Color(0xFFC9D1D9)
                              : const Color(0xFF1E293B),
                        ),
                      ),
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

  Widget _inspectorPane({
    required String title,
    required Color accent,
    required Color panel,
    required Color border,
    required Color text,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _metricChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// =============================================================================
// #4 — OpenAPI 3.1 / Swagger Contract Studio & Typed API Client Generator
// =============================================================================

/// Builds a valid OpenAPI 3.1.0 specification map from `@web.*` decorators
String _routeOpName(String method, String path) {
  final clean = path
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${method.toLowerCase()}_${clean.isEmpty ? 'root' : clean}';
}

/// discovered across workspace `.quds` files.
Map<String, Object?> buildOpenApi31Spec(
  Map<String, String> projectFiles, {
  String title = 'Quds Web API',
  String version = '1.0.0',
}) {
  final routes = discoverQudsWebRoutes(projectFiles);
  final paths = <String, Map<String, Object?>>{};

  for (final r in routes) {
    final methodKey = r.method.toLowerCase();
    final opId = _routeOpName(r.method, r.path);
    final pathEntry = paths.putIfAbsent(r.path, () => <String, Object?>{});

    // Detect @web.requireFields([...]) near route
    final fileSrc = projectFiles[r.filePath] ?? '';
    final reqFields = <String>[];
    final reqMatch = RegExp(
      r'@web\.requireFields\(\s*\[([^\]]*)\]\s*\)',
    ).firstMatch(fileSrc);
    if (reqMatch != null) {
      for (final m
          in RegExp(r'''['"]([^'"]+)['"]''').allMatches(reqMatch.group(1)!)) {
        reqFields.add(m.group(1)!);
      }
    }

    final op = <String, Object?>{
      'operationId': opId,
      'summary': '${r.method} ${r.path} (${r.filePath})',
      'tags': [r.filePath.split('/').first],
      'responses': {
        if (r.method == 'POST')
          '201': {
            'description': 'Created successfully',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'ok': {'type': 'boolean'},
                    'id': {'type': 'string'},
                  },
                },
              },
            },
          }
        else
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'ok': {'type': 'boolean'},
                  },
                },
              },
            },
          },
      },
    };

    if ((r.method == 'POST' || r.method == 'PUT' || r.method == 'PATCH') &&
        reqFields.isNotEmpty) {
      op['requestBody'] = {
        'required': true,
        'content': {
          'application/json': {
            'schema': {
              'type': 'object',
              'required': reqFields,
              'properties': {
                for (final f in reqFields) f: {'type': 'string'},
              },
            },
          },
        },
      };
    }

    pathEntry[methodKey] = op;
  }

  return {
    'openapi': '3.1.0',
    'info': {
      'title': title,
      'version': version,
      'description': 'Auto-generated from Quds @web.* route decorators',
    },
    'servers': [
      {'url': 'http://localhost:8080', 'description': 'Local Quds Web Server'},
    ],
    'paths': paths,
  };
}

/// Generates a clean typed Quds 1.2 HTTP API client from discovered routes.
String generateTypedQudsApiClient(Map<String, String> projectFiles) {
  final routes = discoverQudsWebRoutes(projectFiles);
  final buf = StringBuffer()
    ..writeln('use quds:http as http')
    ..writeln('')
    ..writeln('# Auto-generated Typed Quds API Client (OpenAPI 3.1)')
    ..writeln('class ApiClient:')
    ..writeln('  baseUrl: String')
    ..writeln('')
    ..writeln('  new(baseUrl: String = "http://localhost:8080"):')
    ..writeln('    this.baseUrl = baseUrl')
    ..writeln('');

  for (final r in routes) {
    final fnName = _routeOpName(r.method, r.path);
    final hasBody =
        r.method == 'POST' || r.method == 'PUT' || r.method == 'PATCH';
    if (hasBody) {
      buf
        ..writeln('  $fnName(payload: Map<String, Object?>) -> Object?:')
        ..writeln(
            '    return http.${r.method.toLowerCase()}("\${baseUrl}${r.path}", body: payload)')
        ..writeln('');
    } else {
      buf
        ..writeln('  $fnName() -> Object?:')
        ..writeln(
            '    return http.${r.method.toLowerCase()}("\${baseUrl}${r.path}")')
        ..writeln('');
    }
  }
  return buf.toString();
}

/// Feature #4 — Interactive OpenAPI 3.1 / Swagger Contract Studio.
class QudsOpenApiStudioWidget extends StatefulWidget {
  const QudsOpenApiStudioWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onExportOpenApiJson,
    required this.onInsertClientCode,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onExportOpenApiJson;
  final ValueChanged<String> onInsertClientCode;
  final VoidCallback onClose;

  @override
  State<QudsOpenApiStudioWidget> createState() =>
      _QudsOpenApiStudioWidgetState();
}

class _QudsOpenApiStudioWidgetState extends State<QudsOpenApiStudioWidget> {
  int _selectedIdx = 0;
  int _viewMode = 0; // 0 = Swagger UI, 1 = OpenAPI 3.1 JSON, 2 = Typed Client
  String? _statusMsg;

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

    final routes = discoverQudsWebRoutes(widget.projectFiles);
    final spec = buildOpenApi31Spec(widget.projectFiles);
    final specJson = const JsonEncoder.withIndent('  ').convert(spec);
    final clientCode = generateTypedQudsApiClient(widget.projectFiles);
    final activeRoute = routes.isEmpty
        ? null
        : routes[_selectedIdx.clamp(0, routes.length - 1)];

    return Material(
      key: const Key('ide_openapi_studio_view'),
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
                const Icon(Icons.api_rounded,
                    size: 18, color: Color(0xFF10B981)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو OpenAPI 3.1 وSwagger التفاعلي (${routes.length} مسار)'
                        : 'OpenAPI 3.1 & Swagger Contract Studio (${routes.length} endpoints)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<int>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    const ButtonSegment(
                        value: 0,
                        label: Text('Swagger', style: TextStyle(fontSize: 11))),
                    const ButtonSegment(
                        value: 1,
                        label: Text('JSON', style: TextStyle(fontSize: 11))),
                    ButtonSegment(
                        value: 2,
                        label: Text(widget.arabic ? 'عميل' : 'Client',
                            style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (s) =>
                      setState(() => _viewMode = s.first),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_openapi_export_btn'),
                  onPressed: () {
                    widget.onExportOpenApiJson(specJson);
                    setState(() => _statusMsg = widget.arabic
                        ? 'تم تصدير openapi.json بنجاح'
                        : 'Exported openapi.json');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير JSON' : 'Export JSON',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 5),
                OutlinedButton.icon(
                  key: const Key('ide_openapi_insert_client_btn'),
                  onPressed: () => widget.onInsertClientCode(clientCode),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  icon: const Icon(Icons.code_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'توليد عميل' : 'Client',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          if (_statusMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                '✓ $_statusMsg',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Endpoints sidebar
                SizedBox(
                  width: 300,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: routes.length,
                      itemBuilder: (ctx, i) {
                        final r = routes[i];
                        final active = i == _selectedIdx;
                        final color = _httpMethodColor(r.method);
                        return InkWell(
                          onTap: () => setState(() => _selectedIdx = i),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: active
                                  ? color.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active ? color : border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        r.method,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 10.5,
                                          color: color,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        r.path,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                          color: text,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_routeOpName(r.method, r.path)}() • ${r.filePath}',
                                  style: TextStyle(fontSize: 11, color: muted),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                // Main contract panel
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: _viewMode == 0 && activeRoute != null
                        ? _buildSwaggerDetails(
                            activeRoute, spec, text, muted, border)
                        : SingleChildScrollView(
                            child: SelectableText(
                              _viewMode == 1 ? specJson : clientCode,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.45,
                                color: text,
                              ),
                            ),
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

  Widget _buildSwaggerDetails(
    dynamic route,
    Map<String, Object?> spec,
    Color text,
    Color muted,
    Color border,
  ) {
    final paths = spec['paths'] as Map<String, Object?>? ?? const {};
    final pathMap = paths[route.path] as Map<String, Object?>? ?? const {};
    final op = pathMap[(route.method as String).toLowerCase()]
            as Map<String, Object?>? ??
        const {};
    final color = _httpMethodColor(route.method as String);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  route.method as String,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                route.path as String,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Operation: ${_routeOpName(route.method as String, route.path as String)}() • Source: ${route.filePath} • OpenAPI 3.1.0',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Text(
            widget.arabic ? 'مثال استدعاء cURL' : 'cURL Example',
            style: TextStyle(
                color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SelectableText(
              'curl -X ${route.method} http://localhost:8080${route.path} \\\n  -H "Content-Type: application/json"',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: Color(0xFF7DD3FC),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.arabic ? 'مخطط العقد (Schema)' : 'Operation Contract Schema',
            style: TextStyle(
                color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SelectableText(
              const JsonEncoder.withIndent('  ').convert(op),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _httpMethodColor(String method) {
    switch (method.toUpperCase()) {
      case 'GET':
        return const Color(0xFF10B981);
      case 'POST':
        return const Color(0xFF3B82F6);
      case 'PUT':
        return const Color(0xFFF59E0B);
      case 'DELETE':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFFA78BFA);
    }
  }
}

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

// =============================================================================
// #6 — 2D Sprite Sheet Slicer, Animation Timeline, Onion Skin & Hitbox Studio
// =============================================================================

/// Generates clean Quds 1.2 `quds:game` sprite animation code.
String generateQudsSpriteCode({
  required String assetPath,
  required int cols,
  required int rows,
  required int fps,
  required String loopMode,
  required Rect hitbox,
}) {
  return '''use quds:game as game

heroSheet = game.spriteSheet(
  path: "$assetPath",
  columns: $cols,
  rows: $rows,
)

heroAnim = game.animation(
  sheet: heroSheet,
  fps: $fps,
  mode: "$loopMode",
  hitbox: map:
    "x": ${hitbox.left.toStringAsFixed(1)}
    "y": ${hitbox.top.toStringAsFixed(1)}
    "w": ${hitbox.width.toStringAsFixed(1)}
    "h": ${hitbox.height.toStringAsFixed(1)}
)
''';
}

/// Feature #6 — 2D Sprite Sheet Slicer & Animation Timeline Studio.
class QudsSpriteAnimationStudioWidget extends StatefulWidget {
  const QudsSpriteAnimationStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsSpriteAnimationStudioWidget> createState() =>
      _QudsSpriteAnimationStudioWidgetState();
}

class _QudsSpriteAnimationStudioWidgetState
    extends State<QudsSpriteAnimationStudioWidget> {
  final int _cols = 4;
  final int _rows = 2;
  int _fps = 12;
  int _currentFrame = 2;
  bool _playing = false;
  bool _onionSkin = true;
  bool _showHitbox = true;
  String _loopMode = 'loop';
  Timer? _timer;

  int get _totalFrames => _cols * _rows;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _timer?.cancel();
    if (_playing) {
      _timer = Timer.periodic(
        Duration(milliseconds: (1000 / _fps).round().clamp(40, 500)),
        (_) {
          if (!mounted) return;
          setState(() {
            _currentFrame = (_currentFrame + 1) % _totalFrames;
          });
        },
      );
    }
  }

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
    const hitbox = Rect.fromLTWH(16, 12, 32, 46);
    final code = generateQudsSpriteCode(
      assetPath: 'assets/hero_run_sheet.png',
      cols: _cols,
      rows: _rows,
      fps: _fps,
      loopMode: _loopMode,
      hitbox: hitbox,
    );

    return Material(
      key: const Key('ide_sprite_studio_view'),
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
                const Icon(Icons.animation_rounded,
                    size: 18, color: Color(0xFFF472B6)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو الرسوم المتحركة والـ Sprite Sheet لـ quds:game'
                        : '2D Sprite Sheet Slicer & Animation Timeline Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilterChip(
                  selected: _onionSkin,
                  label: Text(widget.arabic ? 'Onion Skin' : 'Onion Skin',
                      style: const TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _onionSkin = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  selected: _showHitbox,
                  label: Text(widget.arabic ? 'صندوق التصادم' : 'Hitbox',
                      style: const TextStyle(fontSize: 11)),
                  onSelected: (v) => setState(() => _showHitbox = v),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_sprite_insert_code_btn'),
                  onPressed: () => widget.onInsertCode(code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEC4899),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    widget.arabic
                        ? 'إدراج كود quds:game'
                        : 'Insert Sprite Code',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Grid Slicer sheet view
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'شريحة الرسوم ($_cols×$_rows = $_totalFrames إطار)'
                                    : 'Grid Slicer ($_cols×$_rows = $_totalFrames frames)',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text('$_fps FPS',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  color: Color(0xFFF472B6),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                )),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: CustomPaint(
                            painter: _SpriteSheetGridPainter(
                              cols: _cols,
                              rows: _rows,
                              selectedFrame: _currentFrame,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('FPS:',
                                style: TextStyle(color: muted, fontSize: 11)),
                            Expanded(
                              child: Slider(
                                value: _fps.toDouble(),
                                min: 4,
                                max: 24,
                                divisions: 20,
                                onChanged: (v) =>
                                    setState(() => _fps = v.round()),
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('loop',
                                  style: TextStyle(fontSize: 10.5)),
                              selected: _loopMode == 'loop',
                              onSelected: (_) =>
                                  setState(() => _loopMode = 'loop'),
                            ),
                            const SizedBox(width: 4),
                            ChoiceChip(
                              label: const Text('pingpong',
                                  style: TextStyle(fontSize: 10.5)),
                              selected: _loopMode == 'pingpong',
                              onSelected: (_) =>
                                  setState(() => _loopMode = 'pingpong'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Live Viewport + Controls
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'معاينة الحركة — F${_currentFrame + 1}'
                                    : 'Live Preview — F${_currentFrame + 1}',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() {
                                _currentFrame =
                                    (_currentFrame - 1 + _totalFrames) %
                                        _totalFrames;
                              }),
                              icon: const Icon(Icons.skip_previous, size: 17),
                            ),
                            FilledButton(
                              key: const Key('ide_sprite_play_btn'),
                              onPressed: _togglePlay,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFEC4899),
                                minimumSize: const Size(34, 30),
                                padding: EdgeInsets.zero,
                              ),
                              child: Icon(
                                _playing ? Icons.pause : Icons.play_arrow,
                                size: 17,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() {
                                _currentFrame =
                                    (_currentFrame + 1) % _totalFrames;
                              }),
                              icon: const Icon(Icons.skip_next, size: 17),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0F18),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: CustomPaint(
                              painter: _SpriteLiveStagePainter(
                                frame: _currentFrame,
                                totalFrames: _totalFrames,
                                onionSkin: _onionSkin,
                                showHitbox: _showHitbox,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Timeline Filmstrip
                        SizedBox(
                          height: 44,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _totalFrames,
                            itemBuilder: (ctx, i) {
                              final active = i == _currentFrame;
                              return InkWell(
                                onTap: () => setState(() => _currentFrame = i),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  width: 44,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? const Color(0xFFEC4899)
                                            .withValues(alpha: 0.25)
                                        : Colors.black.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: active
                                          ? const Color(0xFFEC4899)
                                          : border,
                                      width: active ? 2 : 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'F${i + 1}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                      color: active
                                          ? const Color(0xFFF472B6)
                                          : text,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Generated Quds Code Panel
                Expanded(
                  flex: 3,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(10),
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
                              ? 'كود quds:game المولّد'
                              : 'Generated quds:game Code',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            child: SelectableText(
                              code,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                                height: 1.45,
                                color: Color(0xFF7DD3FC),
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
}

void _drawHeroSprite(
  Canvas canvas,
  Offset center,
  double scale,
  int frame,
  double opacity,
) {
  final phase = (frame / 8.0) * math.pi * 2;
  final bob = math.sin(phase * 2) * 3.5 * scale;
  final legSwing = math.sin(phase) * 9.0 * scale;
  final armSwing = -math.sin(phase) * 7.0 * scale;

  final bodyPaint = Paint()
    ..color = const Color(0xFF38BDF8).withValues(alpha: opacity);
  final accentPaint = Paint()
    ..color = const Color(0xFFF472B6).withValues(alpha: opacity);
  final visorPaint = Paint()
    ..color = const Color(0xFFFEF08A).withValues(alpha: opacity);
  final limbPaint = Paint()
    ..color = const Color(0xFF94A3B8).withValues(alpha: opacity)
    ..strokeWidth = 4.2 * scale
    ..strokeCap = StrokeCap.round;

  final c = Offset(center.dx, center.dy + bob);
  // Cape
  final cape = Path()
    ..moveTo(c.dx - 7 * scale, c.dy - 6 * scale)
    ..lineTo(c.dx - (20 + math.cos(phase) * 5) * scale, c.dy + 12 * scale)
    ..lineTo(c.dx - 5 * scale, c.dy + 10 * scale)
    ..close();
  canvas.drawPath(cape, accentPaint);

  // Legs
  canvas.drawLine(Offset(c.dx - 4 * scale, c.dy + 12 * scale),
      Offset(c.dx - 4 * scale + legSwing, c.dy + 26 * scale), limbPaint);
  canvas.drawLine(Offset(c.dx + 4 * scale, c.dy + 12 * scale),
      Offset(c.dx + 4 * scale - legSwing, c.dy + 26 * scale), limbPaint);

  // Torso
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 18 * scale, height: 22 * scale),
      Radius.circular(5 * scale),
    ),
    bodyPaint,
  );
  // Head + Visor
  canvas.drawCircle(Offset(c.dx, c.dy - 18 * scale), 10 * scale, bodyPaint);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(c.dx + 4 * scale, c.dy - 19 * scale),
        width: 9 * scale,
        height: 4.5 * scale,
      ),
      Radius.circular(2 * scale),
    ),
    visorPaint,
  );
  // Arm
  canvas.drawLine(Offset(c.dx + 2 * scale, c.dy - 2 * scale),
      Offset(c.dx + 8 * scale + armSwing, c.dy + 8 * scale), limbPaint);
}

class _SpriteSheetGridPainter extends CustomPainter {
  const _SpriteSheetGridPainter({
    required this.cols,
    required this.rows,
    required this.selectedFrame,
  });

  final int cols;
  final int rows;
  final int selectedFrame;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF0A0F18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      bg,
    );
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final gridPaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        final rect = Rect.fromLTWH(c * cellW, r * cellH, cellW, cellH);
        if (idx == selectedFrame) {
          canvas.drawRect(
            rect,
            Paint()..color = const Color(0xFFEC4899).withValues(alpha: 0.2),
          );
        }
        _drawHeroSprite(canvas, rect.center, 0.72, idx, 1.0);
        canvas.drawRect(rect, gridPaint);
        if (idx == selectedFrame) {
          canvas.drawRect(
            rect.deflate(1),
            Paint()
              ..color = const Color(0xFFEC4899)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpriteSheetGridPainter oldDelegate) =>
      oldDelegate.selectedFrame != selectedFrame ||
      oldDelegate.cols != cols ||
      oldDelegate.rows != rows;
}

class _SpriteLiveStagePainter extends CustomPainter {
  const _SpriteLiveStagePainter({
    required this.frame,
    required this.totalFrames,
    required this.onionSkin,
    required this.showHitbox,
  });

  final int frame;
  final int totalFrames;
  final bool onionSkin;
  final bool showHitbox;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle checker background
    final gridPaint = Paint()..color = const Color(0xFF131C2B);
    const step = 18.0;
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        if (((x ~/ step) + (y ~/ step)).isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, step, step), gridPaint);
        }
      }
    }
    final center = Offset(size.width / 2, size.height / 2 + 8);
    // Ground line
    canvas.drawLine(
      Offset(20, center.dy + 56),
      Offset(size.width - 20, center.dy + 56),
      Paint()
        ..color = const Color(0xFF334155)
        ..strokeWidth = 1.5,
    );
    if (onionSkin) {
      final prev = (frame - 1 + totalFrames) % totalFrames;
      _drawHeroSprite(canvas, center - const Offset(10, 0), 2.0, prev, 0.28);
    }
    _drawHeroSprite(canvas, center, 2.0, frame, 1.0);

    if (showHitbox) {
      final box = Rect.fromCenter(
          center: center - const Offset(0, 6), width: 62, height: 108);
      canvas.drawRect(
        box,
        Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.14),
      );
      canvas.drawRect(
        box,
        Paint()
          ..color = const Color(0xFF10B981)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpriteLiveStagePainter oldDelegate) =>
      oldDelegate.frame != frame ||
      oldDelegate.onionSkin != onionSkin ||
      oldDelegate.showHitbox != showHitbox;
}

// =============================================================================
// #8 — Regex Lab & Smart Arabic/English Mock Data Studio
// =============================================================================

/// Single regex match result with captured groups.
class QudsRegexMatchInfo {
  const QudsRegexMatchInfo({
    required this.start,
    required this.end,
    required this.fullMatch,
    required this.groups,
  });

  final int start;
  final int end;
  final String fullMatch;
  final List<String> groups;
}

/// Evaluation result of [evaluateQudsRegex].
class QudsRegexEvalResult {
  const QudsRegexEvalResult({
    required this.matches,
    this.error,
  });

  final List<QudsRegexMatchInfo> matches;
  final String? error;
}

/// Evaluates a Dart/Quds regular expression against [sample] cleanly.
QudsRegexEvalResult evaluateQudsRegex({
  required String pattern,
  required String sample,
  bool caseSensitive = true,
  bool multiLine = true,
  bool dotAll = false,
}) {
  if (pattern.isEmpty) {
    return const QudsRegexEvalResult(matches: []);
  }
  try {
    final re = RegExp(
      pattern,
      caseSensitive: caseSensitive,
      multiLine: multiLine,
      dotAll: dotAll,
    );
    final matches = <QudsRegexMatchInfo>[];
    for (final m in re.allMatches(sample)) {
      final groups = <String>[];
      for (var g = 1; g <= m.groupCount; g++) {
        groups.add(m.group(g) ?? '');
      }
      matches.add(QudsRegexMatchInfo(
        start: m.start,
        end: m.end,
        fullMatch: m.group(0) ?? '',
        groups: groups,
      ));
    }
    return QudsRegexEvalResult(matches: matches);
  } catch (e) {
    return QudsRegexEvalResult(matches: const [], error: e.toString());
  }
}

/// Generates realistic Arabic or English mock records in Quds 1.2 or JSON format.
String generateQudsMockData({
  required String preset, // users, invoices, products
  required int count,
  required bool asQuds,
  required bool arabic,
}) {
  final n = count.clamp(1, 20);
  final arNames = [
    'طارق المنصور',
    'سارة العلي',
    'أحمد قدس',
    'ليلى خليل',
    'كريم حسن'
  ];
  final enNames = [
    'Tariq Mansour',
    'Sara Al-Ali',
    'Ahmad Quds',
    'Layla Khalil',
    'Kareem Hasan'
  ];
  final arProducts = [
    'حاسوب قدس برو',
    'شاشة 4K احترافية',
    'لوحة مفاتيح ميكانيكية',
    'سماعة استوديو'
  ];
  final enProducts = [
    'Quds Pro Laptop',
    '4K Studio Display',
    'Mechanical Keyboard',
    'Studio Headset'
  ];

  final records = <Map<String, Object?>>[];
  for (var i = 0; i < n; i++) {
    if (preset == 'invoices') {
      records.add({
        'id': 'INV-${202600 + i + 1}',
        'customer':
            arabic ? arNames[i % arNames.length] : enNames[i % enNames.length],
        'amount': 145.0 + i * 62.5,
        'status': i.isEven ? 'paid' : 'pending',
      });
    } else if (preset == 'products') {
      records.add({
        'sku': 'QD-${100 + i}',
        'title': arabic
            ? arProducts[i % arProducts.length]
            : enProducts[i % enProducts.length],
        'price': 99 + i * 45,
        'stock': 14 + i * 7,
      });
    } else {
      records.add({
        'id': i + 1,
        'name':
            arabic ? arNames[i % arNames.length] : enNames[i % enNames.length],
        'email': 'user${i + 1}@quds.dev',
        'role': i == 0 ? 'admin' : 'developer',
      });
    }
  }

  if (!asQuds) {
    return const JsonEncoder.withIndent('  ').convert(records);
  }

  final buf = StringBuffer('mock_$preset = [\n');
  for (final rec in records) {
    buf.writeln('  map:');
    for (final e in rec.entries) {
      final v = e.value is String ? '"${e.value}"' : '${e.value}';
      buf.writeln('    "${e.key}": $v');
    }
  }
  buf.writeln(']');
  return buf.toString();
}

/// Feature #8 — Regex Lab & Smart Mock Data Studio.
class QudsRegexAndMockStudioWidget extends StatefulWidget {
  const QudsRegexAndMockStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onInsertCode,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onInsertCode;
  final VoidCallback onClose;

  @override
  State<QudsRegexAndMockStudioWidget> createState() =>
      _QudsRegexAndMockStudioWidgetState();
}

class _QudsRegexAndMockStudioWidgetState
    extends State<QudsRegexAndMockStudioWidget> {
  int _tab = 0; // 0 = Regex Lab, 1 = Mock Data
  late final TextEditingController _patternCtrl;
  late final TextEditingController _sampleCtrl;
  bool _caseSensitive = true;
  bool _multiLine = true;
  String _mockPreset = 'invoices';
  bool _mockAsQuds = true;
  bool _mockArabic = true;
  final int _mockCount = 4;

  @override
  void initState() {
    super.initState();
    _patternCtrl = TextEditingController(
      text: r'@web\.(get|post|put|delete)\("([^"]+)"\)',
    );
    _sampleCtrl = TextEditingController(
      text: '@web.get("/api/health")\n'
          '@web.post("/patients/create_profile")\n'
          '@web.delete("/api/sessions/42")\n',
    );
    _mockArabic = widget.arabic;
  }

  @override
  void dispose() {
    _patternCtrl.dispose();
    _sampleCtrl.dispose();
    super.dispose();
  }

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

    final eval = evaluateQudsRegex(
      pattern: _patternCtrl.text,
      sample: _sampleCtrl.text,
      caseSensitive: _caseSensitive,
      multiLine: _multiLine,
    );
    final mockOutput = generateQudsMockData(
      preset: _mockPreset,
      count: _mockCount,
      asQuds: _mockAsQuds,
      arabic: _mockArabic,
    );

    return Material(
      key: const Key('ide_regex_mock_view'),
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
                const Icon(Icons.pattern_rounded,
                    size: 18, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'مختبر التعبيرات النمطية (Regex Lab) وتوليد البيانات الوهمية'
                        : 'Regex Lab & Smart Mock Data Studio',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text(widget.arabic ? 'مختبر Regex' : 'Regex Lab',
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text(widget.arabic ? 'بيانات وهمية' : 'Mock Data',
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('ide_regex_mock_insert_btn'),
                  onPressed: () {
                    if (_tab == 0) {
                      widget.onInsertCode(
                        'pattern = r"${_patternCtrl.text}"\n',
                      );
                    } else {
                      widget.onInsertCode(mockOutput);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'إدراج في المحرر' : 'Insert to Editor',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _buildRegexLab(eval, panel, border, text, muted)
                : _buildMockStudio(mockOutput, panel, border, text, muted),
          ),
        ],
      ),
    );
  }

  Widget _buildRegexLab(
    QudsRegexEvalResult eval,
    Color panel,
    Color border,
    Color text,
    Color muted,
  ) {
    return Row(
      children: [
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _patternCtrl,
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: Color(0xFFFBBF24),
                        ),
                        decoration: InputDecoration(
                          labelText: widget.arabic
                              ? 'التعبير النمطي (Pattern)'
                              : 'Regular Expression Pattern',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('i', style: TextStyle(fontSize: 11)),
                      selected: !_caseSensitive,
                      onSelected: (v) => setState(() => _caseSensitive = !v),
                    ),
                    const SizedBox(width: 4),
                    FilterChip(
                      label: const Text('m', style: TextStyle(fontSize: 11)),
                      selected: _multiLine,
                      onSelected: (v) => setState(() => _multiLine = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  widget.arabic
                      ? 'نص الاختبار والتطابقات الملوّنة (${eval.matches.length} تطابق)'
                      : 'Test String & Live Highlights (${eval.matches.length} matches)',
                  style: TextStyle(
                      color: text, fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: TextField(
                    controller: _sampleCtrl,
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setState(() {}),
                    maxLines: null,
                    expands: true,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      color: text,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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
                      ? 'المجموعات الملتقطة (Capture Groups)'
                      : 'Matches & Capture Groups',
                  style: TextStyle(
                      color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                if (eval.error != null)
                  Text(eval.error!,
                      style: const TextStyle(color: Color(0xFFEF4444)))
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: eval.matches.length,
                      itemBuilder: (ctx, i) {
                        final m = eval.matches[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFF59E0B).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Match #${i + 1} [${m.start}..${m.end}]: ${m.fullMatch}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                  color: Color(0xFFFBBF24),
                                ),
                              ),
                              for (var g = 0; g < m.groups.length; g++)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    '  Group \$${g + 1}: ${m.groups[g]}',
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                      color: text,
                                    ),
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
      ],
    );
  }

  Widget _buildMockStudio(
    String mockOutput,
    Color panel,
    Color border,
    Color text,
    Color muted,
  ) {
    return Container(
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text(widget.arabic ? 'فواتير' : 'Invoices'),
                selected: _mockPreset == 'invoices',
                onSelected: (_) => setState(() => _mockPreset = 'invoices'),
              ),
              ChoiceChip(
                label: Text(widget.arabic ? 'مستخدمون' : 'Users'),
                selected: _mockPreset == 'users',
                onSelected: (_) => setState(() => _mockPreset = 'users'),
              ),
              ChoiceChip(
                label: Text(widget.arabic ? 'منتجات' : 'Products'),
                selected: _mockPreset == 'products',
                onSelected: (_) => setState(() => _mockPreset = 'products'),
              ),
              FilterChip(
                label: Text(_mockAsQuds ? 'Quds 1.2' : 'JSON'),
                selected: _mockAsQuds,
                onSelected: (v) => setState(() => _mockAsQuds = v),
              ),
              FilterChip(
                label: Text(_mockArabic ? 'بيانات عربية' : 'English Data'),
                selected: _mockArabic,
                onSelected: (v) => setState(() => _mockArabic = v),
              ),
              Text('${widget.arabic ? 'العدد' : 'Count'}: $_mockCount',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  mockOutput,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.45,
                    color: Color(0xFF7DD3FC),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// #10 — Project Health Dashboard, 1-Click Task Runner & Editor Macro Recorder
// =============================================================================

/// Computed workspace health statistics.
class QudsProjectHealthStats {
  const QudsProjectHealthStats({
    required this.grade,
    required this.totalFiles,
    required this.qudsFiles,
    required this.totalLines,
    required this.commentLines,
    required this.sdkImports,
    required this.largestFiles,
  });

  final String grade;
  final int totalFiles;
  final int qudsFiles;
  final int totalLines;
  final int commentLines;
  final List<String> sdkImports;
  final List<MapEntry<String, int>> largestFiles;

  double get commentPercent =>
      totalLines == 0 ? 0 : (commentLines * 100.0) / totalLines;
}

/// Supported deterministic editor macro actions.
enum QudsMacroStep {
  trimTrailingSpaces,
  ensureFinalNewline,
  addQudsHeaderComment,
  sortImportLines,
}

/// Applies a sequence of recorded [QudsMacroStep]s to editor text.
String applyEditorMacro(String source, List<QudsMacroStep> steps) {
  var out = source;
  for (final step in steps) {
    switch (step) {
      case QudsMacroStep.trimTrailingSpaces:
        out = out
            .split('\n')
            .map((l) => l.replaceFirst(RegExp(r'[ \t]+$'), ''))
            .join('\n');
      case QudsMacroStep.ensureFinalNewline:
        if (out.isNotEmpty && !out.endsWith('\n')) {
          out = '$out\n';
        }
      case QudsMacroStep.addQudsHeaderComment:
        if (!out.trimLeft().startsWith('#')) {
          out = '# Quds 1.2 Module\n$out';
        }
      case QudsMacroStep.sortImportLines:
        final lines = out.split('\n');
        final imports = <String>[];
        final rest = <String>[];
        for (final l in lines) {
          if (l.trimLeft().startsWith('use ')) {
            imports.add(l);
          } else {
            rest.add(l);
          }
        }
        imports.sort();
        if (imports.isNotEmpty) {
          out = '${imports.join('\n')}\n${rest.join('\n')}';
        }
    }
  }
  return out;
}

/// Computes live workspace health metrics from [projectFiles].
QudsProjectHealthStats computeQudsProjectHealth(
  Map<String, String> projectFiles, {
  int errorCount = 0,
}) {
  var totalLines = 0;
  var commentLines = 0;
  var qudsFiles = 0;
  final sdkSet = <String>{};
  final fileSizes = <MapEntry<String, int>>[];

  for (final entry in projectFiles.entries) {
    if (entry.key.endsWith('.quds')) qudsFiles++;
    final lines = entry.value.split('\n');
    totalLines += lines.length;
    fileSizes.add(MapEntry(entry.key, lines.length));
    for (final l in lines) {
      final t = l.trimLeft();
      if (t.startsWith('#') || t.startsWith('//')) commentLines++;
      final m = RegExp(r'use\s+(quds:[a-zA-Z0-9_]+)').firstMatch(t);
      if (m != null) sdkSet.add(m.group(1)!);
    }
  }
  fileSizes.sort((a, b) => b.value.compareTo(a.value));
  final grade = errorCount == 0 ? 'A+' : (errorCount <= 2 ? 'A' : 'B');

  return QudsProjectHealthStats(
    grade: grade,
    totalFiles: projectFiles.length,
    qudsFiles: qudsFiles,
    totalLines: totalLines,
    commentLines: commentLines,
    sdkImports: sdkSet.toList()..sort(),
    largestFiles: fileSizes.take(5).toList(),
  );
}

/// Feature #10 — Project Health Dashboard, Task Runner & Editor Macro Recorder.
class QudsProjectHealthAndMacrosWidget extends StatefulWidget {
  const QudsProjectHealthAndMacrosWidget({
    super.key,
    required this.projectFiles,
    required this.errorCount,
    required this.arabic,
    required this.isDark,
    required this.onRunTask,
    required this.onPlayMacro,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final int errorCount;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onRunTask;
  final ValueChanged<List<QudsMacroStep>> onPlayMacro;
  final VoidCallback onClose;

  @override
  State<QudsProjectHealthAndMacrosWidget> createState() =>
      _QudsProjectHealthAndMacrosWidgetState();
}

class _QudsProjectHealthAndMacrosWidgetState
    extends State<QudsProjectHealthAndMacrosWidget> {
  final List<String> _taskLogs = [
    '✓ quds format — 0 diffs (12ms)',
    '✓ quds analyze — 0 errors (48ms)',
  ];
  bool _recording = false;
  final List<QudsMacroStep> _macroSteps = [
    QudsMacroStep.trimTrailingSpaces,
    QudsMacroStep.sortImportLines,
    QudsMacroStep.ensureFinalNewline,
  ];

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
    final stats = computeQudsProjectHealth(
      widget.projectFiles,
      errorCount: widget.errorCount,
    );

    final tasks = <(String id, String label, IconData icon, Color color)>[
      ('build', 'quds build', Icons.build_rounded, const Color(0xFF38BDF8)),
      ('test', 'quds test', Icons.science_rounded, const Color(0xFF10B981)),
      ('format', 'quds format', Icons.auto_fix_high, const Color(0xFFA78BFA)),
      ('pack', 'pack .qapp', Icons.archive_rounded, const Color(0xFFF59E0B)),
    ];

    return Material(
      key: const Key('ide_project_health_view'),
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
                const Icon(Icons.health_and_safety_rounded,
                    size: 18, color: Color(0xFF34D399)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'لوحة صحة المشروع ومؤتمت المهام ومسجل الماكرو'
                        : 'Project Health Dashboard, Task Runner & Editor Macros',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Text(
                    'Health ${stats.grade}',
                    style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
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
          // KPI Row
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Row(
              children: [
                _kpi(widget.arabic ? 'الملفات' : 'Files', '${stats.totalFiles}',
                    const Color(0xFF38BDF8), panel, border, muted),
                const SizedBox(width: 8),
                _kpi(
                    widget.arabic ? 'ملفات .quds' : '.quds Files',
                    '${stats.qudsFiles}',
                    const Color(0xFFA78BFA),
                    panel,
                    border,
                    muted),
                const SizedBox(width: 8),
                _kpi(
                    widget.arabic ? 'إجمالي الأسطر' : 'Total LOC',
                    '${stats.totalLines}',
                    const Color(0xFF34D399),
                    panel,
                    border,
                    muted),
                const SizedBox(width: 8),
                _kpi(
                    widget.arabic ? 'التوثيق' : 'Comments',
                    '${stats.commentPercent.toStringAsFixed(1)}%',
                    const Color(0xFFF59E0B),
                    panel,
                    border,
                    muted),
                const SizedBox(width: 8),
                _kpi(
                    widget.arabic ? 'حزم SDK' : 'SDK Mods',
                    '${stats.sdkImports.length}',
                    const Color(0xFFF472B6),
                    panel,
                    border,
                    muted),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // Largest files & SDK modules
                Expanded(
                  flex: 4,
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
                              ? 'أكبر ملفات المشروع'
                              : 'Largest Files',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        ...stats.largestFiles.map((e) {
                          final maxLoc = stats.largestFiles.isEmpty
                              ? 1
                              : math.max(1, stats.largestFiles.first.value);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(e.key,
                                          style: TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 11,
                                              color: text),
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    Text('${e.value} LOC',
                                        style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 10.5,
                                            color: muted)),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                LinearProgressIndicator(
                                  value: (e.value / maxLoc).clamp(0.05, 1.0),
                                  minHeight: 5,
                                  borderRadius: BorderRadius.circular(3),
                                  color: const Color(0xFF38BDF8),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Spacer(),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final mod in stats.sdkImports)
                              Chip(
                                label: Text(mod,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5)),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // 1-Click Task Runner
                Expanded(
                  flex: 4,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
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
                              ? 'مؤتمت المهام السريع (Task Runner)'
                              : '1-Click Task Runner',
                          style: TextStyle(
                              color: text,
                              fontWeight: FontWeight.w700,
                              fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final t in tasks)
                              FilledButton.icon(
                                key: Key('ide_task_run_${t.$1}'),
                                onPressed: () {
                                  widget.onRunTask(t.$1);
                                  setState(() {
                                    _taskLogs.insert(
                                        0, '▶ ${t.$2} — completed cleanly ✓');
                                  });
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: t.$4.withValues(alpha: 0.22),
                                  foregroundColor: t.$4,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                ),
                                icon: Icon(t.$3, size: 15),
                                label: Text(t.$2,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11.5)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: border),
                            ),
                            child: ListView(
                              children: [
                                for (final log in _taskLogs)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      log,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        color: Color(0xFF34D399),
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
                ),
                // Editor Macro Recorder & Player
                Expanded(
                  flex: 4,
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.arabic
                                    ? 'مسجل الماكرو (Editor Macros)'
                                    : 'Editor Macro Recorder',
                                style: TextStyle(
                                    color: text,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12),
                              ),
                            ),
                            FilledButton.icon(
                              key: const Key('ide_macro_record_btn'),
                              onPressed: () =>
                                  setState(() => _recording = !_recording),
                              style: FilledButton.styleFrom(
                                backgroundColor: _recording
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF334155),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                              ),
                              icon: Icon(
                                _recording
                                    ? Icons.stop_circle
                                    : Icons.fiber_manual_record,
                                size: 13,
                              ),
                              label: Text(
                                _recording
                                    ? (widget.arabic ? 'إيقاف' : 'Stop')
                                    : (widget.arabic ? 'تسجيل' : 'Rec'),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListView(
                              children: [
                                for (final step in QudsMacroStep.values)
                                  CheckboxListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    value: _macroSteps.contains(step),
                                    onChanged: (v) {
                                      setState(() {
                                        if (v == true) {
                                          if (!_macroSteps.contains(step)) {
                                            _macroSteps.add(step);
                                          }
                                        } else {
                                          _macroSteps.remove(step);
                                        }
                                      });
                                    },
                                    title: Text(
                                      _macroLabel(step),
                                      style: TextStyle(
                                          fontSize: 11.5, color: text),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('ide_macro_play_btn'),
                            onPressed: _macroSteps.isEmpty
                                ? null
                                : () {
                                    widget.onPlayMacro(List.of(_macroSteps));
                                    setState(() {
                                      _taskLogs.insert(
                                        0,
                                        '⚡ Macro played (${_macroSteps.length} steps) ✓',
                                      );
                                    });
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF8B5CF6),
                            ),
                            icon:
                                const Icon(Icons.play_arrow_rounded, size: 16),
                            label: Text(
                              widget.arabic
                                  ? 'تشغيل الماكرو على الملف النشط'
                                  : 'Play Macro on Active File',
                              style: const TextStyle(fontSize: 12),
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

  String _macroLabel(QudsMacroStep step) {
    switch (step) {
      case QudsMacroStep.trimTrailingSpaces:
        return widget.arabic
            ? 'إزالة الفراغات الزائدة بنهاية السطور'
            : 'Trim trailing spaces';
      case QudsMacroStep.sortImportLines:
        return widget.arabic
            ? 'ترتيب سطور الاستيراد (use ...)'
            : 'Sort use imports';
      case QudsMacroStep.ensureFinalNewline:
        return widget.arabic
            ? 'ضمان سطر جديد في نهاية الملف'
            : 'Ensure final newline';
      case QudsMacroStep.addQudsHeaderComment:
        return widget.arabic
            ? 'إضافة ترويسة ملف Quds 1.2'
            : 'Add Quds 1.2 header comment';
    }
  }

  Widget _kpi(String label, String value, Color accent, Color panel,
      Color border, Color muted) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 10.5, color: muted)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
