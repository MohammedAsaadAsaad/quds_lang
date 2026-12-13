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
import '../interpreter/exceptions.dart';
import '../interpreter/policy.dart';
import '../interpreter/profiler.dart';
import '../interpreter/session.dart';
import '../interpreter/values.dart';
import '../interpreter/workspace.dart';
import '../lexer.dart';
import '../walk.dart';
import 'editor_engine.dart';
import 'editor_source_utils.dart';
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

final Expando<Map<String, (String src, bool warn, QudsEditorAnalysis res)>>
    _wsAnalysisCache = Expando('quds_ws_analysis_cache');

/// Analyzes every `.quds` file in [workspace] and returns a sorted problem report.
QudsWorkspaceProblemReport analyzeWorkspaceProblems(
  QudsEditorEngine engine,
  QudsWorkspace workspace, {
  bool includeWarnings = true,
  Map<String, QudsEditorAnalysis>? precomputed,
}) {
  final cache = _wsAnalysisCache[engine] ??=
      <String, (String src, bool warn, QudsEditorAnalysis res)>{};
  final paths = workspace.listFiles()..sort();
  final qudsFiles = <(String path, String src)>[];
  var changedCount = 0;
  String? singleChangedPath;

  for (final path in paths) {
    if (!path.endsWith('.quds') || workspace.isBinaryFile(path)) continue;
    if (isExternalPackageWorkspacePath(path) &&
        !(precomputed?.containsKey(path) ?? false)) {
      continue;
    }
    final src = workspace.readFile(path);
    if (src == null) continue;
    qudsFiles.add((path, src));
    final prev = cache[path];
    if (prev == null || prev.$1 != src || prev.$2 != includeWarnings) {
      changedCount++;
      singleChangedPath = path;
    }
  }

  // Prune deleted files from cache so stale entries never leak.
  if (cache.length > qudsFiles.length) {
    final live = {for (final f in qudsFiles) f.$1};
    cache.removeWhere((k, _) => !live.contains(k));
  }

  final fileReports = <QudsFileProblems>[];
  for (final (path, src) in qudsFiles) {
    final pre = precomputed?[path];
    final prev = cache[path];
    // Re-use cached analysis when this file's source & warning flag are unchanged
    // AND either no other file changed or this file does not import other workspace files.
    final canReuse = pre == null &&
        prev != null &&
        prev.$1 == src &&
        prev.$2 == includeWarnings &&
        (changedCount == 0 ||
            (changedCount == 1 &&
                singleChangedPath != path &&
                !src.contains('use "') &&
                !src.contains("use '")));
    final res = pre ??
        (canReuse
            ? prev.$3
            : engine.analyze(src,
                file: path, includeWarnings: includeWarnings));
    if (!canReuse) {
      if (cache.length >= 128) {
        cache.remove(cache.keys.first);
      }
      cache[path] = (src, includeWarnings, res);
    }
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
      if (files.containsKey(path) || isExternalPackageWorkspacePath(path)) {
        continue;
      }
      final src = workspace.readFile(path);
      if (src != null) files[path] = src;
    }
  }

  final out = <QudsSymbolLocation>[];
  final sortedPaths = files.keys.toList()..sort();
  for (final path in sortedPaths) {
    final src = files[path]!;
    if (!src.contains(symbolName)) continue;
    final lines = src.split('\n');
    try {
      final tokens = tryTokenizeQudsSource(src, path);
      if (tokens == null) continue;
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

Program? _tryParse(String source, String file) =>
    tryParseQudsSource(source, file, partial: true);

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

bool _qudsValuesEqual(Object? a, Object? b) {
  if (a == b) return true;
  if (a is num && b is num) return (a - b).abs() < 1e-9;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_qudsValuesEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_qudsValuesEqual(a[k], b[k])) return false;
    }
    return true;
  }
  return false;
}

// =============================================================================
// FEATURE #5: In-Editor Gutter Test Status, Inline Failures & Live Coverage
// =============================================================================

/// Result of executing a single `test "..."` block in a Quds file.
class QudsTestBlockRunResult {
  const QudsTestBlockRunResult({
    required this.title,
    required this.line,
    required this.passed,
    required this.durationMs,
    this.failureLine,
    this.failureMessage,
  });

  final String title;
  final int line;
  final bool passed;
  final int durationMs;
  final int? failureLine;
  final String? failureMessage;
}

/// Live test execution & per-line coverage report for a Quds file.
class QudsLineCoverageReport {
  const QudsLineCoverageReport({
    required this.file,
    required this.coveredLines,
    required this.uncoveredLines,
    required this.testResults,
    required this.coveragePercent,
  });

  final String file;
  final Set<int> coveredLines;
  final Set<int> uncoveredLines;
  final List<QudsTestBlockRunResult> testResults;
  final double coveragePercent;

  int get passedCount => testResults.where((r) => r.passed).length;
  int get failedCount => testResults.where((r) => !r.passed).length;
}

/// Runs `test "..."` blocks in [source] individually (preserving exact 1-to-1
/// line numbers) while recording executed lines via [QudsProfiler] to produce
/// gutter test statuses, inline `expect(...)` failure locations, and live line
/// code coverage.
Future<QudsLineCoverageReport> runQudsTestsWithCoverage(
  String source, {
  QudsWorkspace? workspace,
  String file = 'main.quds',
  int? onlyTestLine,
}) async {
  final prog = _tryParse(source, file);
  if (prog == null) {
    return QudsLineCoverageReport(
      file: file,
      coveredLines: const {},
      uncoveredLines: const {},
      testResults: const [],
      coveragePercent: 0.0,
    );
  }

  final lines = source.split('\n');
  final tests = <TestDeclaration>[];
  final executableLines = <int>{};

  void collectExecutable(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ImportDeclaration ||
          s is TestDeclaration ||
          s is AliasDeclaration) {
        continue;
      }
      if (s is FunctionDeclaration) {
        if (s.expressionBody != null) {
          executableLines.add(s.span.line);
        } else if (s.body != null) {
          collectExecutable(s.body!);
        }
        continue;
      }
      if (s is ClassDeclaration) {
        for (final m in s.methods) {
          if (m.expressionBody != null) {
            executableLines.add(m.span.line);
          } else if (m.body != null) {
            collectExecutable(m.body!);
          }
        }
        continue;
      }
      executableLines.add(s.span.line);
      if (s is IfStatement) {
        collectExecutable(s.thenBody);
        collectExecutable(s.elseBody);
      } else if (s is WhileStatement) {
        collectExecutable(s.body);
      } else if (s is ForStatement) {
        collectExecutable(s.body);
      } else if (s is TryStatement) {
        collectExecutable(s.body);
        for (final c in s.catches) {
          collectExecutable(c.body);
        }
        collectExecutable(s.finallyBody);
      }
    }
  }

  for (final stmt in prog.statements) {
    if (stmt is TestDeclaration) {
      tests.add(stmt);
    }
  }
  collectExecutable(prog.statements);

  // Compute exact inclusive [startLine, endLine] (1-based) for each test block
  // so we can mask out sibling tests with blank lines without shifting line numbers!
  int blockEndLine(TestDeclaration t) {
    var end = t.span.line;
    for (final s in t.body) {
      if (s.span.line > end) end = s.span.line;
    }
    while (end < lines.length) {
      final next = lines[end];
      if (next.trim().isEmpty) {
        var peek = end + 1;
        while (peek < lines.length && lines[peek].trim().isEmpty) {
          peek++;
        }
        if (peek < lines.length &&
            (lines[peek].startsWith('  ') || lines[peek].startsWith('\t'))) {
          end = peek;
          continue;
        }
        break;
      }
      if (next.startsWith('  ') || next.startsWith('\t')) {
        end++;
        continue;
      }
      break;
    }
    return end;
  }

  final testRanges = <(TestDeclaration, int, int)>[
    for (final t in tests) (t, t.span.line, blockEndLine(t)),
  ];

  final covered = <int>{};
  final results = <QudsTestBlockRunResult>[];

  QudsSession makeSession(QudsProfiler prof) {
    final s = QudsSession(
      projectWorkspace: workspace,
      policy: QudsExecutionPolicy.standard(
        maxSteps: 120000,
        timeout: const Duration(milliseconds: 800),
      ),
      profiler: prof,
    );
    s.registerFunction('expect', (pos, named, ctx) {
      if (pos.length < 2) {
        throw QudsRuntimeException(
          'expect(actual, expected) requires 2 arguments',
          ctx.span,
        );
      }
      final actual = pos[0];
      final expected = pos[1];
      if (!_qudsValuesEqual(actual, expected)) {
        throw QudsRuntimeException(
          'Expected ${qudsFormatValue(expected)}, got ${qudsFormatValue(actual)}',
          ctx.span,
        );
      }
      return null;
    });
    return s;
  }

  if (tests.isEmpty) {
    // No explicit test blocks — run the file once to compute execution coverage.
    final prof = QudsProfiler(enabled: true);
    final session = makeSession(prof);
    try {
      await session.run(source, file: file);
      for (final lp in prof.lineProfiles) {
        if (lp.file == file && lp.hits > 0) covered.add(lp.line);
      }
    } catch (_) {
      // Best-effort coverage
    } finally {
      await session.dispose();
    }
  } else {
    for (final (t, startLn, _) in testRanges) {
      if (onlyTestLine != null && startLn != onlyTestLine) continue;
      // Mask out all OTHER test blocks with empty lines -> 100% identical line numbers.
      final masked = List<String>.from(lines);
      for (final (other, oStart, oEnd) in testRanges) {
        if (identical(other, t)) continue;
        for (var ln = oStart; ln <= oEnd && ln <= masked.length; ln++) {
          masked[ln - 1] = '';
        }
      }
      final testSource = masked.join('\n');
      final prof = QudsProfiler(enabled: true);
      final session = makeSession(prof);
      final sw = Stopwatch()..start();
      try {
        final res = await session.run(testSource, file: file);
        sw.stop();
        for (final lp in prof.lineProfiles) {
          if (lp.file == file && lp.hits > 0) covered.add(lp.line);
        }
        if (res.succeeded) {
          results.add(QudsTestBlockRunResult(
            title: t.title,
            line: t.span.line,
            passed: true,
            durationMs: sw.elapsedMilliseconds,
          ));
        } else {
          final err = res.error;
          final failLine =
              err is QudsRuntimeException ? err.span.line : t.span.line;
          final rawMsg = err is QudsRuntimeException
              ? err.message
              : (err?.toString() ?? 'Test failed');
          results.add(QudsTestBlockRunResult(
            title: t.title,
            line: t.span.line,
            passed: false,
            durationMs: sw.elapsedMilliseconds,
            failureLine: failLine,
            failureMessage: _truncateGhost(rawMsg),
          ));
        }
      } catch (e) {
        sw.stop();
        results.add(QudsTestBlockRunResult(
          title: t.title,
          line: t.span.line,
          passed: false,
          durationMs: sw.elapsedMilliseconds,
          failureLine: t.span.line,
          failureMessage: _truncateGhost('$e'),
        ));
      } finally {
        await session.dispose();
      }
    }
  }

  final coveredExec = covered.intersection(executableLines);
  final uncovered = executableLines.difference(coveredExec);
  final pct = executableLines.isEmpty
      ? 100.0
      : (coveredExec.length * 100.0) / executableLines.length;

  return QudsLineCoverageReport(
    file: file,
    coveredLines: coveredExec,
    uncoveredLines: uncovered,
    testResults: results,
    coveragePercent: pct,
  );
}

// =============================================================================
// FEATURE #6: Clickable Terminal Stack Traces & File:Line Links
// =============================================================================

/// A clickable `file:line[:column]` match extracted from a terminal/output line.
class QudsTerminalLinkMatch {
  const QudsTerminalLinkMatch({
    required this.start,
    required this.end,
    required this.file,
    required this.line,
    required this.column,
    required this.rawText,
  });

  final int start;
  final int end;
  final String file;
  final int line;
  final int column;
  final String rawText;
}

final RegExp _terminalFileLinkRe = RegExp(
  r'([A-Za-z0-9_\-./]+\.(?:quds|qhtml|dart|json|yaml|yml|css|js)):(\d+)(?::(\d+))?',
);

/// Extracts clickable `file:line[:col]` links from a terminal/output line.
List<QudsTerminalLinkMatch> extractTerminalFileLinks(
  String line, {
  Iterable<String> knownFiles = const [],
}) {
  if (line.isEmpty) return const [];
  final known = knownFiles.toSet();
  final out = <QudsTerminalLinkMatch>[];
  for (final m in _terminalFileLinkRe.allMatches(line)) {
    final rawPath = m.group(1)!;
    final ln = int.tryParse(m.group(2) ?? '') ?? 1;
    final col = int.tryParse(m.group(3) ?? '') ?? 1;
    var resolved = rawPath;
    if (known.isNotEmpty && !known.contains(resolved)) {
      for (final kf in known) {
        if (kf == resolved || kf.endsWith('/$resolved')) {
          resolved = kf;
          break;
        }
      }
    }
    out.add(QudsTerminalLinkMatch(
      start: m.start,
      end: m.end,
      file: resolved,
      line: ln < 1 ? 1 : ln,
      column: col < 1 ? 1 : col,
      rawText: m.group(0)!,
    ));
  }
  return out;
}

// =============================================================================
// FEATURE #7: Read vs Write Symbol Occurrence Classification (AST + Lexer)
// =============================================================================

/// One occurrence of the symbol under the cursor, classified as Read or Write.
class QudsSymbolOccurrence {
  const QudsSymbolOccurrence({
    required this.start,
    required this.end,
    required this.line,
    required this.column,
    required this.isWrite,
  });

  final int start;
  final int end;
  final int line;
  final int column;
  final bool isWrite;
}

/// Finds all occurrences of the identifier under [caretOffset] in [source] and
/// accurately classifies each occurrence as a **Write** (assignment target,
/// `var`/`const` declaration, parameter, or `for` loop binding) or **Read**.
List<QudsSymbolOccurrence> computeReadWriteOccurrences(
  String source,
  int caretOffset, {
  String file = 'main.quds',
}) {
  final word = _wordAt(source, caretOffset);
  if (word == null) return const [];
  final target = word.$1;
  if (_qudsReservedWords.contains(target)) return const [];

  // Collect exact (line, column) write positions from AST statements & declarations.
  final writeLineCols = <(int, int)>{};
  final writeLinesOnly = <int>{};
  final prog = _tryParse(source, file);
  if (prog != null) {
    void markWrites(List<Statement> stmts) {
      for (final s in stmts) {
        if (s is Binding && s.name == target) {
          writeLineCols.add((s.span.line, s.span.column));
          writeLinesOnly.add(s.span.line);
        } else if (s is FunctionDeclaration) {
          if (s.name == target) {
            writeLineCols.add((s.span.line, s.span.column));
          }
          for (final p in s.parameters) {
            if (p.name == target) {
              writeLineCols.add((p.span.line, p.span.column));
            }
          }
          if (s.body != null) markWrites(s.body!);
        } else if (s is ClassDeclaration) {
          if (s.name == target) {
            writeLineCols.add((s.span.line, s.span.column));
          }
          for (final f in s.fields) {
            if (f.name == target) {
              writeLineCols.add((f.span.line, f.span.column));
            }
          }
          for (final m in s.methods) {
            for (final p in m.parameters) {
              if (p.name == target) {
                writeLineCols.add((p.span.line, p.span.column));
              }
            }
            if (m.body != null) markWrites(m.body!);
          }
        } else if (s is ForStatement) {
          if (s.name == target || s.index == target) {
            writeLineCols.add((s.span.line, s.span.column));
            writeLinesOnly.add(s.span.line);
          }
          markWrites(s.body);
        } else if (s is IfStatement) {
          markWrites(s.thenBody);
          markWrites(s.elseBody);
        } else if (s is WhileStatement) {
          markWrites(s.body);
        } else if (s is TryStatement) {
          markWrites(s.body);
          for (final c in s.catches) {
            if (c.name == target) {
              writeLinesOnly.add(c.span.line);
            }
            markWrites(c.body);
          }
          markWrites(s.finallyBody);
        } else if (s is TestDeclaration) {
          markWrites(s.body);
        }
      }
    }

    markWrites(prog.statements);
  }

  // Scan lexer tokens so comments and plain strings are excluded accurately,
  // while interpolated `{target}` reads inside strings are still included!
  final out = <QudsSymbolOccurrence>[];
  try {
    final tokens = tryTokenizeQudsSource(source, file);
    if (tokens == null) return const [];
    final seenWriteOnLine = <int>{};
    for (var i = 0; i < tokens.length; i++) {
      final tok = tokens[i];
      if (tok.kind == TokenKind.identifier && tok.lexeme == target) {
        final prev = i > 0 ? tokens[i - 1] : null;
        final isMemberAccess =
            prev?.kind == TokenKind.dot || prev?.kind == TokenKind.questionDot;
        if (isMemberAccess) continue;

        final nextKind = i + 1 < tokens.length ? tokens[i + 1].kind : null;
        final isAssignNext = nextKind == TokenKind.equals ||
            nextKind == TokenKind.plusEquals ||
            nextKind == TokenKind.minusEquals ||
            nextKind == TokenKind.starEquals ||
            nextKind == TokenKind.slashEquals ||
            nextKind == TokenKind.questionQuestionEquals;

        var isWrite = isAssignNext ||
            writeLineCols.contains((tok.span.line, tok.span.column));
        if (!isWrite &&
            writeLinesOnly.contains(tok.span.line) &&
            !seenWriteOnLine.contains(tok.span.line)) {
          final prevLex = prev?.lexeme;
          if (prevLex == 'var' ||
              prevLex == 'const' ||
              prevLex == 'shadow' ||
              prevLex == 'for' ||
              prevLex == 'catch') {
            isWrite = true;
          }
        }
        if (isWrite) seenWriteOnLine.add(tok.span.line);

        out.add(QudsSymbolOccurrence(
          start: tok.span.offset,
          end: tok.span.offset + tok.span.length,
          line: tok.span.line,
          column: tok.span.column,
          isWrite: isWrite,
        ));
      } else if (tok.kind == TokenKind.string &&
          tok.lexeme.contains('{$target}')) {
        final needle = '{$target}';
        var searchFrom = 0;
        while (true) {
          final idx = tok.lexeme.indexOf(needle, searchFrom);
          if (idx < 0) break;
          final absStart = tok.span.offset + idx + 1;
          out.add(QudsSymbolOccurrence(
            start: absStart,
            end: absStart + target.length,
            line: tok.span.line,
            column: tok.span.column + idx + 1,
            isWrite: false,
          ));
          searchFrom = idx + needle.length;
        }
      }
    }
  } catch (_) {
    return const [];
  }
  return out;
}

const Set<String> _qudsReservedWords = {
  'if',
  'else',
  'for',
  'in',
  'while',
  'return',
  'class',
  'var',
  'const',
  'shadow',
  'use',
  'as',
  'show',
  'hide',
  'true',
  'false',
  'null',
  'and',
  'or',
  'not',
  'try',
  'catch',
  'finally',
  'test',
  'async',
  'await',
  'break',
  'continue',
  'is',
  'to',
  'void',
  'int',
  'double',
  'String',
  'bool',
  'List',
  'Map',
  'Object',
};

// =============================================================================
// FEATURE #10: In-Editor Performance Heat Overlay (Real QudsProfiler)
// =============================================================================

/// Per-line runtime timing & hit count entry for the in-editor Heat Overlay.
class QudsLineHeatEntry {
  const QudsLineHeatEntry({
    required this.line,
    required this.hits,
    required this.totalMicros,
    required this.heatLevel,
    required this.formattedLabel,
  });

  final int line;
  final int hits;
  final int totalMicros;

  /// `0` = cool (<15% of max), `1` = warm (15–44%), `2` = hot bottleneck (>=45%).
  final int heatLevel;
  final String formattedLabel;
}

/// Complete performance heat profile for a Quds file.
class QudsFileHeatProfile {
  const QudsFileHeatProfile({
    required this.file,
    required this.totalMicros,
    required this.entries,
  });

  final String file;
  final int totalMicros;
  final List<QudsLineHeatEntry> entries;
}

/// Profiles [source] in a sandboxed [QudsSession] with [QudsProfiler] attached,
/// returning real per-line execution counts and microsecond/millisecond heat
/// badges ready to paint directly inside the editor.
Future<QudsFileHeatProfile> profileQudsFileHotLines(
  String source, {
  QudsWorkspace? workspace,
  String file = 'main.quds',
}) async {
  final prog = _tryParse(source, file);
  final prof = QudsProfiler(enabled: true);
  final session = QudsSession(
    projectWorkspace: workspace,
    policy: QudsExecutionPolicy.standard(
      maxSteps: 180000,
      timeout: const Duration(milliseconds: 900),
    ),
    profiler: prof,
  );

  try {
    final originalLineCount = '\n'.allMatches(source).length + 1;
    final hasMain = prog != null &&
        prog.statements.any(
          (s) =>
              s is FunctionDeclaration &&
              s.name == 'main' &&
              s.parameters.isEmpty,
        );
    final hasTopLevelMainCall = prog != null &&
        prog.statements.any(
          (s) =>
              s is ExpressionStatement &&
              s.expression is CallExpression &&
              (s.expression as CallExpression).callee is Identifier &&
              ((s.expression as CallExpression).callee as Identifier).name ==
                  'main',
        );
    final runnableSource =
        (hasMain && !hasTopLevelMainCall) ? '$source\nmain()\n' : source;

    final sw = Stopwatch()..start();
    await session.run(runnableSource, file: file);
    sw.stop();

    final fileLines = [
      for (final lp in prof.lineProfiles)
        if (lp.file == file && lp.hits > 0 && lp.line <= originalLineCount) lp,
    ];
    if (fileLines.isEmpty) {
      return QudsFileHeatProfile(
        file: file,
        totalMicros: sw.elapsedMicroseconds,
        entries: const [],
      );
    }

    var maxScore = 1;
    var totalUs = 0;
    for (final lp in fileLines) {
      totalUs += lp.totalMicros;
      final score = lp.totalMicros + lp.hits * 8;
      if (score > maxScore) maxScore = score;
    }

    final entries = <QudsLineHeatEntry>[];
    for (final lp in fileLines) {
      final score = lp.totalMicros + lp.hits * 8;
      final ratio = score / maxScore;
      final level = ratio >= 0.45 ? 2 : (ratio >= 0.15 ? 1 : 0);
      final timeTxt = lp.totalMicros >= 1000
          ? '${(lp.totalMicros / 1000.0).toStringAsFixed(1)}ms'
          : '${lp.totalMicros}µs';
      final hitsTxt = lp.hits > 1 ? ' · ${lp.hits}x' : '';
      entries.add(QudsLineHeatEntry(
        line: lp.line,
        hits: lp.hits,
        totalMicros: lp.totalMicros,
        heatLevel: level,
        formattedLabel: '$timeTxt$hitsTxt',
      ));
    }
    entries.sort((a, b) => a.line.compareTo(b.line));
    return QudsFileHeatProfile(
      file: file,
      totalMicros: totalUs > 0 ? totalUs : sw.elapsedMicroseconds,
      entries: entries,
    );
  } catch (_) {
    return QudsFileHeatProfile(
      file: file,
      totalMicros: 0,
      entries: const [],
    );
  } finally {
    await session.dispose();
  }
}
