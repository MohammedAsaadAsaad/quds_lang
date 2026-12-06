/// Pure-Dart daily developer intelligence services for [QudsEditorEngine]:
///
/// - Organize Imports (`organizeQudsImports`)
/// - Workspace-wide Problems & Fix-All (`analyzeWorkspaceProblems`, `applyAllSafeQuickFixes`)
/// - Go to Definition, Find All References, Call Hierarchy, Quick Open (`Ctrl+P`), Go to Symbol (`Ctrl+T`)
/// - Inline CodeLens extraction (`extractQudsCodeLenses`)
/// - Context Code Generators (`generateUnitTestForFunction`, `generateClassBoilerplate`)
/// - Sandboxed Live Inline Ghost Values (`evaluateInlineGhostValues`)
///
/// Zero `dart:io` or Flutter dependencies.
library;

import '../ast.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';
import '../interpreter/workspace.dart';
import '../lexer.dart';
import '../parser.dart';
import '../walk.dart';
import 'editor_engine.dart';
import 'models.dart';

/// Location of a symbol definition or reference inside a workspace file.
class QudsSymbolLocation {
  const QudsSymbolLocation({
    required this.file,
    required this.line,
    required this.column,
    required this.name,
    required this.kind,
    this.preview = '',
  });

  final String file;
  final int line;
  final int column;
  final String name;
  final String kind;
  final String preview;
}

/// Call hierarchy report for a function across the workspace.
class QudsCallHierarchy {
  const QudsCallHierarchy({
    required this.symbolName,
    required this.definition,
    required this.incomingCalls,
    required this.outgoingCalls,
  });

  final String symbolName;
  final QudsSymbolLocation? definition;
  final List<QudsCallSite> incomingCalls;
  final List<QudsCallSite> outgoingCalls;
}

/// A single incoming or outgoing call site in [QudsCallHierarchy].
class QudsCallSite {
  const QudsCallSite({
    required this.callerOrCallee,
    required this.file,
    required this.line,
    required this.column,
    required this.preview,
  });

  final String callerOrCallee;
  final String file;
  final int line;
  final int column;
  final String preview;
}

/// Inline CodeLens item rendered above a function, class, or `test` block.
class QudsCodeLens {
  const QudsCodeLens({
    required this.line,
    required this.symbolName,
    required this.kind, // 'function' | 'test' | 'class'
    required this.referenceCount,
    this.canRun = false,
    this.canDebug = false,
    this.testTitle,
  });

  final int line;
  final String symbolName;
  final String kind;
  final int referenceCount;
  final bool canRun;
  final bool canDebug;
  final String? testTitle;
}

/// Live evaluated value displayed as a ghost annotation at the end of a line.
class QudsInlineGhostValue {
  const QudsInlineGhostValue({
    required this.line,
    required this.label,
    required this.formattedValue,
    this.isPrint = false,
  });

  final int line;
  final String label;
  final String formattedValue;
  final bool isPrint;
}

/// Result of [organizeQudsImports].
class QudsOrganizeImportsResult {
  const QudsOrganizeImportsResult({
    required this.source,
    required this.removedCount,
    required this.sortedCount,
    required this.changed,
  });

  final String source;
  final int removedCount;
  final int sortedCount;
  final bool changed;
}

/// Result of [applyAllSafeQuickFixes].
class QudsFixAllResult {
  const QudsFixAllResult({
    required this.source,
    required this.appliedFixes,
  });

  final String source;
  final List<String> appliedFixes;

  bool get changed => appliedFixes.isNotEmpty;
}

/// Per-file diagnostics bucket inside [QudsWorkspaceProblemReport].
class QudsFileProblems {
  const QudsFileProblems({
    required this.file,
    required this.diagnostics,
  });

  final String file;
  final List<QudsEditorDiagnostic> diagnostics;

  int get errorCount => diagnostics
      .where((d) => d.severity == QudsDiagnosticSeverity.error)
      .length;
  int get warningCount => diagnostics
      .where((d) => d.severity == QudsDiagnosticSeverity.warning)
      .length;
}

/// Workspace-wide problems summary across every `.quds` file in a project.
class QudsWorkspaceProblemReport {
  const QudsWorkspaceProblemReport({required this.files});

  final List<QudsFileProblems> files;

  int get totalErrors => files.fold(0, (acc, f) => acc + f.errorCount);
  int get totalWarnings => files.fold(0, (acc, f) => acc + f.warningCount);
  int get totalCount => totalErrors + totalWarnings;
}

/// Sorts, deduplicates, and removes unused `use` imports in [source].
QudsOrganizeImportsResult organizeQudsImports(
  String source, {
  QudsEditorEngine? engine,
  String file = '<editor>',
}) {
  final eng = engine ?? QudsEditorEngine();
  final analysis = eng.analyze(source, file: file, includeWarnings: true);
  final unusedLines = <int>{
    for (final d in analysis.diagnostics)
      if (d.code == 'W002') d.line,
  };

  final rawLines = source.split('\n');
  final importIndices = <int>[];
  final keptImports = <String>[];
  final seen = <String>{};
  var removed = 0;

  for (var i = 0; i < rawLines.length; i++) {
    final trimmed = rawLines[i].trim();
    if (!trimmed.startsWith('use ')) continue;
    // Only reorganize top-level unindented imports.
    if (rawLines[i].startsWith(' ') || rawLines[i].startsWith('\t')) continue;
    importIndices.add(i);
    if (unusedLines.contains(i + 1)) {
      removed++;
      continue;
    }
    if (!seen.add(trimmed)) {
      removed++;
      continue;
    }
    keptImports.add(trimmed);
  }

  if (importIndices.isEmpty) {
    return QudsOrganizeImportsResult(
      source: source,
      removedCount: 0,
      sortedCount: 0,
      changed: false,
    );
  }

  int groupOf(String line) {
    final uri = line.substring(4).trim();
    if (uri.startsWith('quds:')) return 0;
    if (uri.startsWith('dart:')) return 1;
    if (uri.startsWith('package:')) return 2;
    if (uri.startsWith('host:') || uri.startsWith('native:')) return 3;
    return 4;
  }

  keptImports.sort((a, b) {
    final ga = groupOf(a);
    final gb = groupOf(b);
    if (ga != gb) return ga.compareTo(gb);
    return a.compareTo(b);
  });

  final firstIdx = importIndices.first;
  final importSet = importIndices.toSet();
  final outLines = <String>[];
  var inserted = false;
  for (var i = 0; i < rawLines.length; i++) {
    if (i == firstIdx) {
      outLines.addAll(keptImports);
      inserted = true;
      continue;
    }
    if (importSet.contains(i)) continue;
    outLines.add(rawLines[i]);
  }
  if (!inserted && keptImports.isNotEmpty) {
    outLines.insertAll(0, keptImports);
  }
  // Collapse leading blank lines if all imports were removed.
  while (keptImports.isEmpty &&
      outLines.length > 1 &&
      outLines.first.trim().isEmpty) {
    outLines.removeAt(0);
  }
  final updated = outLines.join('\n');
  return QudsOrganizeImportsResult(
    source: updated,
    removedCount: removed,
    sortedCount: keptImports.length,
    changed: updated != source,
  );
}

/// Applies all non-overlapping safe Quick Fixes in [source] (spelling fixes,
/// auto-imports, `var` / immutable fixes, unused import removal, async fixes).
QudsFixAllResult applyAllSafeQuickFixes(
  QudsEditorEngine engine,
  String source, {
  String file = '<editor>',
  bool includeWarnings = true,
}) {
  var current = source;
  final applied = <String>[];
  // Run up to 3 passes so cascading fixes (e.g. auto-import then spelling) settle cleanly.
  for (var pass = 0; pass < 3; pass++) {
    final res = engine.analyze(
      current,
      file: file,
      includeWarnings: includeWarnings,
    );
    final chosen = <(QudsQuickFix fix, QudsTextEdit primary)>[];
    for (final d in res.diagnostics) {
      if (d.quickFixes.isEmpty) continue;
      // Pick the highest-confidence safe fix (avoid destructive stub creation
      // when fixing all automatically unless it's a spelling/import/var/async/W002/W004 fix).
      QudsQuickFix? safeFix;
      for (final f in d.quickFixes) {
        final t = f.title;
        if (t.startsWith('Did you mean') ||
            t.startsWith('Import `') ||
            t.startsWith('Make `') ||
            t.startsWith('Replace with') ||
            t.startsWith('Switch import') ||
            t.startsWith('Remove unused import') ||
            t.startsWith('Prefix with `_`')) {
          safeFix = f;
          break;
        }
      }
      if (safeFix == null || safeFix.edits.isEmpty) continue;
      chosen.add((safeFix, safeFix.edits.first));
    }
    if (chosen.isEmpty) break;

    // Sort descending by offset and drop overlapping edits.
    chosen.sort((a, b) => b.$2.startOffset.compareTo(a.$2.startOffset));
    final editsToApply = <QudsTextEdit>[];
    var lastStart = current.length + 1;
    final seenZeroInserts = <String>{};
    for (final item in chosen) {
      final e = item.$2;
      if (e.startOffset == e.endOffset) {
        if (!seenZeroInserts.add('${e.startOffset}:${e.replacement}')) {
          continue;
        }
      }
      if (e.endOffset > lastStart) continue;
      editsToApply.add(e);
      applied.add(item.$1.title);
      lastStart = e.startOffset;
    }
    if (editsToApply.isEmpty) break;
    final next = engine.applyEdits(current, editsToApply);
    if (next == current) break;
    current = next;
  }
  return QudsFixAllResult(source: current, appliedFixes: applied);
}

/// Analyzes every `.quds` file in [workspace] and returns a sorted problem report.
QudsWorkspaceProblemReport analyzeWorkspaceProblems(
  QudsEditorEngine engine,
  QudsWorkspace workspace, {
  bool includeWarnings = true,
}) {
  final fileReports = <QudsFileProblems>[];
  final paths = workspace.listFiles()..sort();
  for (final path in paths) {
    if (!path.endsWith('.quds') || workspace.isBinaryFile(path)) continue;
    final src = workspace.readFile(path);
    if (src == null) continue;
    final res =
        engine.analyze(src, file: path, includeWarnings: includeWarnings);
    if (res.diagnostics.isNotEmpty) {
      fileReports
          .add(QudsFileProblems(file: path, diagnostics: res.diagnostics));
    }
  }
  fileReports.sort((a, b) {
    final errCmp = b.errorCount.compareTo(a.errorCount);
    if (errCmp != 0) return errCmp;
    return a.file.compareTo(b.file);
  });
  return QudsWorkspaceProblemReport(files: fileReports);
}

/// Resolves the definition location (`F12` / `Ctrl+Click`) for the symbol at
/// 0-based [offset] in [source], searching both the active file and imported
/// workspace `.quds` files.
QudsSymbolLocation? findDefinitionInWorkspace({
  required String file,
  required String source,
  required int offset,
  QudsWorkspace? workspace,
}) {
  final word = _wordAt(source, offset);
  if (word == null || word.$1.isEmpty) return null;
  final name = word.$1;
  final wordStart = word.$2;

  // Check if preceded by `<alias>.` (e.g. `h.greet`)
  String? qualifier;
  if (wordStart >= 2 && source.codeUnitAt(wordStart - 1) == 46) {
    final q = _wordAt(source, wordStart - 2);
    if (q != null && q.$1.isNotEmpty) qualifier = q.$1;
  }

  final activeProgram = _tryParse(source, file);
  if (activeProgram != null) {
    // 1. If qualified (`alias.member`), jump directly to the imported workspace file!
    if (qualifier != null && workspace != null) {
      for (final stmt in activeProgram.statements) {
        if (stmt is ImportDeclaration && stmt.prefix == qualifier) {
          final targetPath =
              workspace.resolveImportPath(stmt.uri, fromFile: file);
          if (targetPath != null) {
            final targetSrc = workspace.readFile(targetPath);
            if (targetSrc != null) {
              final hit = _findTopLevelDefInFile(targetPath, targetSrc, name);
              if (hit != null) return hit;
            }
          }
        }
      }
    }

    // 2. Search current file declarations (functions, classes, fields, methods, bindings, params)
    final localHit = _findDefInFile(file, source, activeProgram, name);
    if (localHit != null) return localHit;

    // 3. Search unprefixed imported workspace `.quds` files
    if (workspace != null) {
      for (final stmt in activeProgram.statements) {
        if (stmt is ImportDeclaration && !stmt.export && stmt.prefix == null) {
          final targetPath =
              workspace.resolveImportPath(stmt.uri, fromFile: file);
          if (targetPath != null) {
            final targetSrc = workspace.readFile(targetPath);
            if (targetSrc != null) {
              final hit = _findTopLevelDefInFile(targetPath, targetSrc, name);
              if (hit != null) return hit;
            }
          }
        }
      }
    }
  }

  // 4. Fallback: search every `.quds` file in the workspace
  if (workspace != null) {
    for (final path in workspace.listFiles()) {
      if (path == file ||
          !path.endsWith('.quds') ||
          workspace.isBinaryFile(path)) {
        continue;
      }
      final src = workspace.readFile(path);
      if (src == null) continue;
      final hit = _findTopLevelDefInFile(path, src, name);
      if (hit != null) return hit;
    }
  }
  return null;
}

/// Finds all lexical identifier references to [symbolName] across the active
/// file and every `.quds` file in [workspace].
List<QudsSymbolLocation> findReferencesInWorkspace({
  required String activeFile,
  required String activeSource,
  required String symbolName,
  QudsWorkspace? workspace,
}) {
  if (symbolName.isEmpty) return const [];
  final files = <String, String>{activeFile: activeSource};
  if (workspace != null) {
    for (final path in workspace.listFiles()) {
      if (!path.endsWith('.quds') || workspace.isBinaryFile(path)) continue;
      if (files.containsKey(path)) continue;
      final src = workspace.readFile(path);
      if (src != null) files[path] = src;
    }
  }

  final out = <QudsSymbolLocation>[];
  final sortedPaths = files.keys.toList()..sort();
  for (final path in sortedPaths) {
    final src = files[path]!;
    final lines = src.split('\n');
    try {
      final tokens = const Lexer().tokenize(src, file: path);
      for (final tok in tokens) {
        if (tok.kind == TokenKind.identifier && tok.lexeme == symbolName) {
          final lineIdx = (tok.span.line - 1).clamp(0, lines.length - 1);
          out.add(QudsSymbolLocation(
            file: path,
            line: tok.span.line,
            column: tok.span.column,
            name: symbolName,
            kind: 'reference',
            preview: lines[lineIdx].trim(),
          ));
        }
      }
    } catch (_) {
      // Fallback word match when a sibling file has a lexer error
      final rx = RegExp('\\b${RegExp.escape(symbolName)}\\b');
      for (var i = 0; i < lines.length; i++) {
        for (final m in rx.allMatches(lines[i])) {
          out.add(QudsSymbolLocation(
            file: path,
            line: i + 1,
            column: m.start + 1,
            name: symbolName,
            kind: 'reference',
            preview: lines[i].trim(),
          ));
        }
      }
    }
  }
  return out;
}

/// Computes incoming callers and outgoing callees for [functionName] across the workspace.
QudsCallHierarchy buildCallHierarchyInWorkspace({
  required String activeFile,
  required String activeSource,
  required String functionName,
  QudsWorkspace? workspace,
}) {
  final files = <String, String>{activeFile: activeSource};
  if (workspace != null) {
    for (final path in workspace.listFiles()) {
      if (!path.endsWith('.quds') || workspace.isBinaryFile(path)) continue;
      files.putIfAbsent(path, () => workspace.readFile(path) ?? '');
    }
  }

  QudsSymbolLocation? definition;
  final incoming = <QudsCallSite>[];
  final outgoing = <QudsCallSite>[];

  for (final entry in files.entries) {
    final path = entry.key;
    final src = entry.value;
    final lines = src.split('\n');
    final program = _tryParse(src, path);
    if (program == null) continue;

    String previewOf(int line) =>
        lines[(line - 1).clamp(0, lines.length - 1)].trim();

    void inspectCallsInBody(
      List<Node> roots,
      String callerName, {
      required bool collectOutgoing,
    }) {
      for (final root in roots) {
        walkAst(root, (node) {
          if (node is CallExpression) {
            String? calleeName;
            if (node.callee is Identifier) {
              calleeName = (node.callee as Identifier).name;
            } else if (node.callee is MemberAccess) {
              calleeName = (node.callee as MemberAccess).name;
            }
            if (calleeName == null) return;
            if (calleeName == functionName && callerName != functionName) {
              incoming.add(QudsCallSite(
                callerOrCallee: callerName,
                file: path,
                line: node.span.line,
                column: node.span.column,
                preview: previewOf(node.span.line),
              ));
            }
            if (collectOutgoing) {
              outgoing.add(QudsCallSite(
                callerOrCallee: calleeName,
                file: path,
                line: node.span.line,
                column: node.span.column,
                preview: previewOf(node.span.line),
              ));
            }
          }
        });
      }
    }

    for (final stmt in program.statements) {
      if (stmt is FunctionDeclaration) {
        final isTarget = stmt.name == functionName;
        if (isTarget && definition == null) {
          definition = QudsSymbolLocation(
            file: path,
            line: stmt.span.line,
            column: stmt.span.column,
            name: stmt.name,
            kind: 'function',
            preview: previewOf(stmt.span.line),
          );
        }
        final roots = <Node>[
          if (stmt.expressionBody != null) stmt.expressionBody!,
          if (stmt.body != null) ...stmt.body!,
        ];
        inspectCallsInBody(roots, stmt.name, collectOutgoing: isTarget);
      } else if (stmt is ClassDeclaration) {
        for (final m in stmt.methods) {
          final fullName = '${stmt.name}.${m.name}';
          final isTarget = m.name == functionName || fullName == functionName;
          if (isTarget && definition == null) {
            definition = QudsSymbolLocation(
              file: path,
              line: m.span.line,
              column: m.span.column,
              name: fullName,
              kind: 'method',
              preview: previewOf(m.span.line),
            );
          }
          final roots = <Node>[
            if (m.expressionBody != null) m.expressionBody!,
            if (m.body != null) ...m.body!,
          ];
          inspectCallsInBody(roots, fullName, collectOutgoing: isTarget);
        }
      } else {
        inspectCallsInBody([stmt], '<top-level>', collectOutgoing: false);
      }
    }
  }

  return QudsCallHierarchy(
    symbolName: functionName,
    definition: definition,
    incomingCalls: incoming,
    outgoingCalls: outgoing,
  );
}

/// Fuzzy-searches all files in [workspace] (`Ctrl+P` Quick Open).
List<String> quickOpenWorkspaceFiles(QudsWorkspace workspace, String query) {
  final q = query.trim().toLowerCase();
  final all = workspace.listFiles()..sort();
  if (q.isEmpty) return all;
  final scored = <(int score, String path)>[];
  for (final path in all) {
    final lower = path.toLowerCase();
    final base = lower.split('/').last;
    if (base.startsWith(q)) {
      scored.add((0, path));
    } else if (base.contains(q)) {
      scored.add((1, path));
    } else if (lower.contains(q)) {
      scored.add((2, path));
    } else if (_isSubsequence(q, lower)) {
      scored.add((3, path));
    }
  }
  scored.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    return c != 0 ? c : a.$2.compareTo(b.$2);
  });
  return [for (final s in scored) s.$2];
}

/// Fuzzy-searches top-level functions, classes, methods, and bindings across
/// every `.quds` file in [workspace] (`Ctrl+T` Go to Symbol).
List<QudsSymbolLocation> searchWorkspaceSymbols(
  QudsWorkspace workspace,
  String query,
) {
  final q = query.trim().toLowerCase();
  final results = <QudsSymbolLocation>[];
  for (final path in workspace.listFiles()..sort()) {
    if (!path.endsWith('.quds') || workspace.isBinaryFile(path)) continue;
    final src = workspace.readFile(path);
    if (src == null) continue;
    final lines = src.split('\n');
    final prog = _tryParse(src, path);
    if (prog == null) continue;
    String lineText(int line) =>
        lines[(line - 1).clamp(0, lines.length - 1)].trim();

    void maybeAdd(String name, String kind, SourceSpan span) {
      final lower = name.toLowerCase();
      if (q.isNotEmpty && !lower.contains(q) && !_isSubsequence(q, lower)) {
        return;
      }
      results.add(QudsSymbolLocation(
        file: path,
        line: span.line,
        column: span.column,
        name: name,
        kind: kind,
        preview: lineText(span.line),
      ));
    }

    for (final stmt in prog.statements) {
      if (stmt is FunctionDeclaration) {
        maybeAdd(stmt.name, 'function', stmt.span);
      } else if (stmt is ClassDeclaration) {
        maybeAdd(stmt.name, stmt.kind, stmt.span);
        for (final m in stmt.methods) {
          maybeAdd('${stmt.name}.${m.name}', 'method', m.span);
        }
      } else if (stmt is Binding && stmt.operator == '=') {
        maybeAdd(stmt.name, 'variable', stmt.span);
      } else if (stmt is TestDeclaration) {
        maybeAdd(stmt.title, 'test', stmt.span);
      }
    }
  }
  return results;
}

/// Extracts inline CodeLens entries (`▶ Run | 🐞 Debug | N references`) for
/// every top-level function, class, and `test` declaration in [source].
List<QudsCodeLens> extractQudsCodeLenses(
  String source, {
  QudsWorkspace? workspace,
  String file = '<editor>',
}) {
  final prog = _tryParse(source, file);
  if (prog == null) return const [];
  final lenses = <QudsCodeLens>[];
  for (final stmt in prog.statements) {
    if (stmt is FunctionDeclaration) {
      final refs = findReferencesInWorkspace(
        activeFile: file,
        activeSource: source,
        symbolName: stmt.name,
        workspace: workspace,
      );
      // Exclude the declaration occurrence itself.
      final useCount = (refs.length - 1).clamp(0, 999999);
      lenses.add(QudsCodeLens(
        line: stmt.span.line,
        symbolName: stmt.name,
        kind: 'function',
        referenceCount: useCount,
        canRun: stmt.name == 'main' || stmt.parameters.isEmpty,
        canDebug: stmt.name == 'main',
      ));
    } else if (stmt is ClassDeclaration) {
      final refs = findReferencesInWorkspace(
        activeFile: file,
        activeSource: source,
        symbolName: stmt.name,
        workspace: workspace,
      );
      final useCount = (refs.length - 1).clamp(0, 999999);
      lenses.add(QudsCodeLens(
        line: stmt.span.line,
        symbolName: stmt.name,
        kind: 'class',
        referenceCount: useCount,
      ));
    } else if (stmt is TestDeclaration) {
      lenses.add(QudsCodeLens(
        line: stmt.span.line,
        symbolName: stmt.title,
        kind: 'test',
        referenceCount: 0,
        canRun: true,
        canDebug: true,
        testTitle: stmt.title,
      ));
    }
  }
  return lenses;
}

/// Generates a ready-to-run Quds unit test block for [functionName] parsed from [source].
String? generateUnitTestForFunction(String source, String functionName) {
  final prog = _tryParse(source, '<gen>');
  if (prog == null) return null;
  FunctionDeclaration? target;
  for (final stmt in prog.statements) {
    if (stmt is FunctionDeclaration && stmt.name == functionName) {
      target = stmt;
      break;
    }
  }
  if (target == null) return null;

  String sampleForType(String type, String name) {
    final base = type.endsWith('?') ? type.substring(0, type.length - 1) : type;
    return switch (base) {
      'int' => '1',
      'double' || 'num' => '1.0',
      'String' => '"$name"',
      'bool' => 'true',
      _ when base.startsWith('List') => '[]',
      _ when base.startsWith('Map') => 'map:',
      _ when base.startsWith('Set') => 'set:',
      _ => '1',
    };
  }

  final args = [
    for (final p in target.parameters)
      if (p.defaultValue == null) sampleForType(p.type, p.name),
  ].join(', ');
  final awaitPrefix = target.isAsync ? 'await ' : '';
  final asyncKeyword = target.isAsync ? ' async' : '';
  return '''
test "$functionName returns expected result"$asyncKeyword:
  actual = $awaitPrefix$functionName($args)
  expect(actual, isNotNull)
''';
}

/// Generates idiomatic Quds class boilerplate (`toString`, `copyWith`, or `json`)
/// from the real AST fields of [className] in [source].
String? generateClassBoilerplate(
  String source,
  String className, {
  required String kind, // 'toString' | 'copyWith' | 'json'
}) {
  final prog = _tryParse(source, '<gen>');
  if (prog == null) return null;
  ClassDeclaration? cls;
  for (final stmt in prog.statements) {
    if (stmt is ClassDeclaration && stmt.name == className) {
      cls = stmt;
      break;
    }
  }
  if (cls == null) return null;
  final fields = cls.fields.where((f) => !f.isStatic).toList();
  if (kind == 'toString') {
    final parts = fields.map((f) => '${f.name}={${f.name}}').join(', ');
    return '  toString() -> String = "$className($parts)"\n';
  }
  if (kind == 'copyWith') {
    final params = fields.map((f) {
      final t = f.type.isEmpty || f.type == '<infer>'
          ? 'Object?'
          : (f.type.endsWith('?') ? f.type : '${f.type}?');
      return '${f.name}: $t = null';
    }).join(', ');
    final args =
        fields.map((f) => '${f.name}: ${f.name} ?? this.${f.name}').join(', ');
    return '  copyWith($params) -> $className:\n    return $className($args)\n';
  }
  if (kind == 'json') {
    final mapEntries =
        fields.map((f) => '      "${f.name}": ${f.name}').join('\n');
    final fromArgs =
        fields.map((f) => '${f.name}: data["${f.name}"]').join(', ');
    return '''  toJson() -> Map<String, Object?>:
    return map:
$mapEntries

  static fromJson(data: Map<String, Object?>) -> $className:
    return $className($fromArgs)
''';
  }
  return null;
}

/// Safely evaluates [source] in an isolated sandboxed [QudsSession] and returns
/// per-line ghost value annotations (`⇒ 42`, `⇒ [1, 4, 9]`) for top-level
/// bindings and `print` statements.
Future<List<QudsInlineGhostValue>> evaluateInlineGhostValues(
  String source, {
  QudsWorkspace? workspace,
  String file = '<ghost>',
  Duration timeout = const Duration(milliseconds: 500),
}) async {
  final prog = _tryParse(source, file);
  if (prog == null || prog.statements.isEmpty) return const [];

  final bindingLines = <String, int>{};
  final printCallLines = <int>[];
  for (final stmt in prog.statements) {
    if (stmt is Binding) {
      bindingLines[stmt.name] = stmt.span.line;
    } else if (stmt is ExpressionStatement &&
        stmt.expression is CallExpression &&
        (stmt.expression as CallExpression).callee is Identifier &&
        ((stmt.expression as CallExpression).callee as Identifier).name ==
            'print') {
      printCallLines.add(stmt.span.line);
    }
  }

  final session = QudsSession(
    policy: QudsExecutionPolicy.standard(
      maxSteps: 60000,
      timeout: timeout,
    ),
    projectWorkspace: workspace,
  );
  final capturedPrints = <QudsPrintEvent>[];
  final sub = session.events.listen((ev) {
    if (ev is QudsPrintEvent) capturedPrints.add(ev);
  });
  try {
    final result = await session.run(source, file: file);
    await Future<void>.microtask(() {});
    final out = <QudsInlineGhostValue>[];
    final seenLines = <int>{};

    // 1. Live printed outputs mapped directly to their source lines
    for (final ev in capturedPrints) {
      if (ev.span != null) {
        final ln = ev.span!.line;
        if (seenLines.add(ln)) {
          out.add(QudsInlineGhostValue(
            line: ln,
            label: 'print',
            formattedValue: _truncateGhost(ev.text),
            isPrint: true,
          ));
        }
      }
    }
    if (result.printedLines.isNotEmpty && printCallLines.isNotEmpty) {
      for (var i = 0;
          i < result.printedLines.length && i < printCallLines.length;
          i++) {
        final ln = printCallLines[i];
        if (seenLines.add(ln)) {
          out.add(QudsInlineGhostValue(
            line: ln,
            label: 'print',
            formattedValue: _truncateGhost(result.printedLines[i]),
            isPrint: true,
          ));
        }
      }
    }

    // 2. Final runtime values of top-level bindings
    for (final entry in bindingLines.entries) {
      final ln = entry.value;
      if (!seenLines.add(ln)) continue;
      final wsVar = session.workspace[entry.key];
      if (wsVar == null) continue;
      final raw = qudsFormatValue(wsVar.value);
      out.add(QudsInlineGhostValue(
        line: ln,
        label: entry.key,
        formattedValue: _truncateGhost(raw),
      ));
    }

    out.sort((a, b) => a.line.compareTo(b.line));
    return out;
  } catch (_) {
    return const [];
  } finally {
    await sub.cancel();
    await session.dispose();
  }
}

String _truncateGhost(String raw) {
  final single = raw.replaceAll('\n', ' ⏎ ').trim();
  return single.length <= 56 ? single : '${single.substring(0, 53)}...';
}

Program? _tryParse(String source, String file) {
  try {
    final tokens = const Lexer().tokenize(source, file: file);
    return Parser(tokens).parse(partial: true);
  } catch (_) {
    return null;
  }
}

(String, int)? _wordAt(String source, int offset) {
  if (source.isEmpty) return null;
  bool isWord(int c) =>
      (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c >= 0x80;
  var idx = offset.clamp(0, source.length);
  if (idx == source.length || !isWord(source.codeUnitAt(idx))) {
    if (idx > 0 && isWord(source.codeUnitAt(idx - 1))) {
      idx--;
    } else {
      return null;
    }
  }
  var start = idx;
  while (start > 0 && isWord(source.codeUnitAt(start - 1))) {
    start--;
  }
  var end = idx + 1;
  while (end < source.length && isWord(source.codeUnitAt(end))) {
    end++;
  }
  return (source.substring(start, end), start);
}

QudsSymbolLocation? _findTopLevelDefInFile(
  String file,
  String source,
  String name,
) {
  final prog = _tryParse(source, file);
  if (prog == null) return null;
  return _findDefInFile(file, source, prog, name);
}

QudsSymbolLocation? _findDefInFile(
  String file,
  String source,
  Program program,
  String name,
) {
  final lines = source.split('\n');
  String linePreview(int line) =>
      lines[(line - 1).clamp(0, lines.length - 1)].trim();

  for (final stmt in program.statements) {
    if (stmt is FunctionDeclaration && stmt.name == name) {
      return QudsSymbolLocation(
        file: file,
        line: stmt.span.line,
        column: stmt.span.column,
        name: name,
        kind: 'function',
        preview: linePreview(stmt.span.line),
      );
    }
    if (stmt is ClassDeclaration) {
      if (stmt.name == name) {
        return QudsSymbolLocation(
          file: file,
          line: stmt.span.line,
          column: stmt.span.column,
          name: name,
          kind: stmt.kind,
          preview: linePreview(stmt.span.line),
        );
      }
      for (final f in stmt.fields) {
        if (f.name == name) {
          return QudsSymbolLocation(
            file: file,
            line: f.span.line,
            column: f.span.column,
            name: '${stmt.name}.${f.name}',
            kind: 'field',
            preview: linePreview(f.span.line),
          );
        }
      }
      for (final m in stmt.methods) {
        if (m.name == name) {
          return QudsSymbolLocation(
            file: file,
            line: m.span.line,
            column: m.span.column,
            name: '${stmt.name}.${m.name}',
            kind: 'method',
            preview: linePreview(m.span.line),
          );
        }
      }
    }
    if (stmt is Binding && stmt.name == name && stmt.operator == '=') {
      return QudsSymbolLocation(
        file: file,
        line: stmt.span.line,
        column: stmt.span.column,
        name: name,
        kind: 'variable',
        preview: linePreview(stmt.span.line),
      );
    }
    if (stmt is AliasDeclaration && stmt.name == name) {
      return QudsSymbolLocation(
        file: file,
        line: stmt.span.line,
        column: stmt.span.column,
        name: name,
        kind: 'alias',
        preview: linePreview(stmt.span.line),
      );
    }
  }
  return null;
}

bool _isSubsequence(String needle, String haystack) {
  var ni = 0;
  for (var hi = 0; hi < haystack.length && ni < needle.length; hi++) {
    if (haystack.codeUnitAt(hi) == needle.codeUnitAt(ni)) ni++;
  }
  return ni == needle.length;
}
