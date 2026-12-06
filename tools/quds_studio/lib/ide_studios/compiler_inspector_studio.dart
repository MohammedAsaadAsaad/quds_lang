/// AST, Universal Register Bytecode, and compiled Dart inspector studio.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart' as quds_compiler;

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
