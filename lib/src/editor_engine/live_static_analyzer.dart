/// Pure-Dart live static semantic analyzer for [QudsEditorEngine].
///
/// Detects in real time as the user types:
/// - `E200`: Undefined variables/functions (including inside string
///   interpolations and compound-assignment targets), with 1-click Levenshtein
///   spelling fixes, Auto-Import (`+ Import quds:*` / workspace `.quds`), and
///   Create Missing Function / Variable Quick Fixes.
/// - `E212`: Local function argument count & unknown named-parameter errors.
/// - `E213`: Undefined fields/methods on inferred local class instances with
///   1-click spelling Quick Fixes.
/// - `E300`: Clear static type mismatches (argument types, return types,
///   `await` outside `async` with 1-click Quick Fix).
/// - Optional quality warnings (`includeWarnings: true`):
///   - `W001`: Unused local variable inside a function/block.
///   - `W002`: Unused `use` import (with 1-click Remove Import Quick Fix).
///   - `W003`: Unreachable code after `return`/`throw`/`break`/`continue`.
///   - `W004`: `var` binding never reassigned (with 1-click Remove `var` fix).
///
/// Zero `dart:io` or Flutter dependencies.
library;

import '../ast.dart';
import '../radix_literals.dart';
import '../source.dart';
import 'models.dart';

/// Core runtime builtins, typed buffers, core types, and special identifiers
/// always in scope inside Quds programs.
const Set<String> qudsCoreBuiltinIdentifiers = {
  // Quds runtime core builtins (from QudsSession._installCoreBuiltins)
  'print',
  'range',
  'min',
  'max',
  'Ok',
  'Error',
  'present',
  'missing',
  'ConversionError',
  'identical',
  'Exception',
  'ArgumentError',
  'StateError',
  'RangeError',
  'FormatException',
  'UnimplementedError',
  'UnsupportedError',
  'StringBuffer',
  'RegExp',
  'Future',
  'TimeoutException',
  'Duration',
  'DateTime',
  'BigInt',
  'MapEntry',
  // Built-in typed buffers & dart:typed_data views
  'Float32Array',
  'Float64Array',
  'Int32Array',
  'Uint8Array',
  'Float32List',
  'Float64List',
  'Int8List',
  'Uint8List',
  'Uint8ClampedList',
  'Int16List',
  'Uint16List',
  'Int32List',
  'Uint32List',
  'Int64List',
  'Uint64List',
  'ByteData',
  'ByteBuffer',
  'Endian',
  'TypedData',
  // Core types & namespaces
  'int',
  'double',
  'num',
  'bool',
  'String',
  'List',
  'Map',
  'Set',
  'Object',
  'dynamic',
  'void',
  'Never',
  'Null',
  'Symbol',
  'Type',
  'Function',
  'Iterable',
  'Iterator',
  'Stream',
  'Uri',
  'Pattern',
  'Match',
  'StackTrace',
  'Comparable',
  'Stopwatch',
  'Expando',
  'Runes',
  'Record',
  'Enum',
  'Optional',
  'Result',
  'Range',
  'Completer',
  'TypeError',
  'AssertionError',
  'NoSuchMethodError',
  'IndexError',
  // Special language identifiers & annotations
  'true',
  'false',
  'null',
  'this',
  'super',
  '_',
  '\$',
  'it',
  'field',
  'log',
  'override',
  'deprecated',
  'Deprecated',
  'pragma',
};

const Set<String> _testBuiltinIdentifiers = {
  'expect',
  'equals',
  'isTrue',
  'isFalse',
  'isNull',
  'isNotNull',
  'isA',
  'throwsA',
  'throwsException',
  'throwsArgumentError',
  'throwsStateError',
  'throwsRangeError',
  'contains',
  'closeTo',
  'greaterThan',
  'lessThan',
  'greaterThanOrEqualTo',
  'lessThanOrEqualTo',
  'hasLength',
  'isEmpty',
  'isNotEmpty',
  'returnsNormally',
  'same',
  'isNot',
  'anyOf',
  'allOf',
  'startsWith',
  'endsWith',
  'matches',
  'predicate',
  'fail',
  'setUp',
  'tearDown',
  'setUpAll',
  'tearDownAll',
  'group',
  'test',
};

/// Describes an auto-import candidate discovered in `quds:*` SDKs or sibling
/// workspace `.quds` files for an undefined identifier (`E200`).
class QudsAutoImportCandidate {
  const QudsAutoImportCandidate({
    required this.uri,
    required this.importStatement,
    required this.label,
  });

  final String uri;
  final String importStatement;
  final String label;
}

class _TrackedBinding {
  _TrackedBinding({
    required this.name,
    required this.span,
    required this.isMutable,
    required this.isLocal,
    required this.isParameter,
  });

  final String name;
  final SourceSpan span;
  final bool isMutable;
  final bool isLocal;
  final bool isParameter;
  bool read = false;
  bool mutated = false;
}

class _TrackedImport {
  _TrackedImport({
    required this.decl,
    required this.providedNames,
  });

  final ImportDeclaration decl;
  final Set<String> providedNames;
  bool used = false;
}

class _LexicalScope {
  _LexicalScope({
    this.parent,
    Set<String>? names,
    Set<String>? userNames,
    Map<String, List<FunctionDeclaration>>? functions,
    Map<String, bool>? fnShadow,
    Map<String, String?>? types,
    Map<String, _TrackedBinding>? bindings,
    required this.suppressUnknown,
  })  : _names = names,
        _userNames = userNames,
        _functions = functions,
        _fnShadow = fnShadow,
        _types = types,
        _bindings = bindings;

  final _LexicalScope? parent;
  Set<String>? _names;
  Set<String>? _userNames;
  Map<String, List<FunctionDeclaration>>? _functions;
  Map<String, bool>? _fnShadow;
  Map<String, String?>? _types;
  Map<String, _TrackedBinding>? _bindings;
  final bool suppressUnknown;

  _LexicalScope child({
    bool? suppressUnknown,
    Iterable<String> extraNames = const [],
    Iterable<String> extraUserNames = const [],
    bool shadowExtras = false,
  }) {
    Set<String>? nextNames;
    Map<String, bool>? nextShadow;
    for (final n in extraNames) {
      (nextNames ??= <String>{}).add(n);
      if (shadowExtras) {
        (nextShadow ??= <String, bool>{})[n] = true;
      }
    }
    Set<String>? nextUsers;
    for (final n in extraUserNames) {
      (nextUsers ??= <String>{}).add(n);
    }
    return _LexicalScope(
      parent: this,
      names: nextNames,
      userNames: nextUsers,
      fnShadow: nextShadow,
      suppressUnknown: suppressUnknown ?? this.suppressUnknown,
    );
  }

  bool hasName(String name) {
    _LexicalScope? cur = this;
    while (cur != null) {
      final s = cur._names;
      if (s != null && s.contains(name)) return true;
      cur = cur.parent;
    }
    return false;
  }

  Set<String> collectAllNames() {
    final out = <String>{};
    _LexicalScope? cur = this;
    while (cur != null) {
      final s = cur._names;
      if (s != null) out.addAll(s);
      cur = cur.parent;
    }
    return out;
  }

  Set<String> collectAllUserNames() {
    final out = <String>{};
    _LexicalScope? cur = this;
    while (cur != null) {
      final s = cur._userNames;
      if (s != null) out.addAll(s);
      cur = cur.parent;
    }
    return out;
  }

  bool isFunctionShadowed(String name) {
    _LexicalScope? cur = this;
    while (cur != null) {
      final m = cur._fnShadow;
      if (m != null && m.containsKey(name)) return m[name]!;
      cur = cur.parent;
    }
    return false;
  }

  List<FunctionDeclaration>? lookupFunctions(String name) {
    _LexicalScope? cur = this;
    while (cur != null) {
      final m = cur._functions;
      if (m != null) {
        final fns = m[name];
        if (fns != null) return fns;
      }
      cur = cur.parent;
    }
    return null;
  }

  String? lookupType(String name) {
    _LexicalScope? cur = this;
    while (cur != null) {
      final m = cur._types;
      if (m != null && m.containsKey(name)) return m[name];
      cur = cur.parent;
    }
    return null;
  }

  _TrackedBinding? lookupBinding(String name) {
    _LexicalScope? cur = this;
    while (cur != null) {
      final m = cur._bindings;
      if (m != null) {
        final b = m[name];
        if (b != null) return b;
      }
      cur = cur.parent;
    }
    return null;
  }

  void addName(String name, {bool isUser = false}) {
    if (name.isEmpty) return;
    (_names ??= <String>{}).add(name);
    if (isUser) (_userNames ??= <String>{}).add(name);
  }

  void setType(String name, String type) {
    (_types ??= <String, String?>{})[name] = type;
  }

  void addTypes(Map<String, String> entries) {
    if (entries.isEmpty) return;
    (_types ??= <String, String?>{}).addAll(entries);
  }

  void declareLocalFunction(FunctionDeclaration fn) {
    (_names ??= <String>{}).add(fn.name);
    (_userNames ??= <String>{}).add(fn.name);
    final fns = _functions ??= <String, List<FunctionDeclaration>>{};
    final list = fns[fn.name];
    if (list == null) {
      fns[fn.name] = [fn];
    } else {
      list.add(fn);
    }
    (_fnShadow ??= <String, bool>{})[fn.name] = false;
  }

  void bindLocal(
    String name, {
    String? type,
    _TrackedBinding? tracked,
  }) {
    if (name.isEmpty || name == '_') return;
    (_names ??= <String>{}).add(name);
    (_userNames ??= <String>{}).add(name);
    (_fnShadow ??= <String, bool>{})[name] = true;
    (_types ??= <String, String?>{})[name] =
        (type != null && type.isNotEmpty) ? type : null;
    if (tracked != null) {
      (_bindings ??= <String, _TrackedBinding>{})[name] = tracked;
    }
  }
}

/// Runs live undefined-identifier (`E200`), local function arity/named-param
/// (`E212`), local class member (`E213`), static type (`E300`), and optional
/// quality warning (`W001`–`W004`) checks on parsed Quds [statements].
class QudsLiveStaticAnalyzer {
  QudsLiveStaticAnalyzer({
    required this.source,
    required this.lineStarts,
    required this.diagnostics,
    required this.resolveImportExports,
    required this.editDistance,
    this.findAutoImports,
    this.sessionGlobals = const {},
    this.includeWarnings = false,
  });

  final String source;
  final List<int> lineStarts;
  final List<QudsEditorDiagnostic> diagnostics;
  final Set<String>? Function(ImportDeclaration stmt) resolveImportExports;
  final int Function(String a, String b) editDistance;
  final List<QudsAutoImportCandidate> Function(String symbolName)?
      findAutoImports;
  final Iterable<String> sessionGlobals;
  final bool includeWarnings;

  final Set<String> _emittedKeys = {};
  final Map<String, ClassDeclaration> _topLevelClasses = {};
  final Set<String> _topLevelBindings = {};
  final Map<String, String> _topLevelBindingTypes = {};
  final List<_TrackedImport> _trackedImports = [];
  final List<_TrackedBinding> _allTrackedBindings = [];

  int _importInsertOffset = 0;
  FunctionDeclaration? _activeFunction;

  void analyze(List<Statement> statements) {
    if (statements.isEmpty) return;

    final rootNames = Set<String>.from(qudsCoreBuiltinIdentifiers);
    final userNames = <String>{};
    for (final g in sessionGlobals) {
      rootNames.add(g);
      userNames.add(g);
    }

    var hasOpaqueScope = false;
    final topLevelFunctions = <String, List<FunctionDeclaration>>{};
    final rootTypes = <String, String?>{};
    var lastImportLine = 0;

    for (final stmt in statements) {
      if (stmt is PartDirective && stmt.of) {
        hasOpaqueScope = true;
      } else if (stmt is ImportDeclaration && !stmt.export) {
        lastImportLine = stmt.span.line;
        if (stmt.prefix != null) {
          rootNames.add(stmt.prefix!);
          userNames.add(stmt.prefix!);
          if (stmt.condition == null) {
            _trackedImports.add(_TrackedImport(
              decl: stmt,
              providedNames: {stmt.prefix!},
            ));
          }
        } else {
          final exports = resolveImportExports(stmt);
          if (exports != null) {
            rootNames.addAll(exports);
            userNames.addAll(exports);
            if (stmt.condition == null) {
              _trackedImports.add(_TrackedImport(
                decl: stmt,
                providedNames: exports,
              ));
            }
          } else {
            hasOpaqueScope = true;
          }
        }
      } else if (stmt is FunctionDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
        topLevelFunctions.putIfAbsent(stmt.name, () => []).add(stmt);
      } else if (stmt is ClassDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
        if (stmt.kind != 'augment') {
          _topLevelClasses[stmt.name] = stmt;
        }
        if (stmt.kind == 'sealed' || stmt.kind == 'sealedType') {
          for (final c in stmt.cases) {
            rootNames.add(c.name);
            userNames.add(c.name);
          }
        }
      } else if (stmt is AliasDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
      } else if (stmt is AnnotationDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
      } else if (stmt is ConfigDeclaration) {
        final root = stmt.name.split('.').first;
        rootNames.add(root);
        userNames.add(root);
      } else if (stmt is Binding && stmt.operator == '=') {
        _topLevelBindings.add(stmt.name);
        userNames.add(stmt.name);
        if (stmt.type != null && stmt.type!.isNotEmpty) {
          _topLevelBindingTypes[stmt.name] = _normalizeType(stmt.type!);
        }
      }
    }

    if (lastImportLine > 0 && lastImportLine < lineStarts.length) {
      _importInsertOffset = lineStarts[lastImportLine];
    } else if (lastImportLine > 0) {
      _importInsertOffset = source.length;
    } else {
      _importInsertOffset = 0;
    }

    final rootScope = _LexicalScope(
      names: rootNames,
      userNames: userNames,
      functions: topLevelFunctions,
      types: rootTypes,
      suppressUnknown: hasOpaqueScope,
    );
    _walkBlock(statements, rootScope, isTopLevel: true);

    if (includeWarnings) {
      _emitQualityWarnings();
    }
  }

  int _offsetAt(int line, int column) {
    final l = (line - 1).clamp(0, lineStarts.length - 1);
    final c = (column - 1).clamp(0, source.length);
    return (lineStarts[l] + c).clamp(0, source.length);
  }

  int _lineStartOffset(int line) {
    final l = (line - 1).clamp(0, lineStarts.length - 1);
    return lineStarts[l];
  }

  int _lineEndOffsetWithNewline(int line) {
    final nextIdx = line;
    if (nextIdx < lineStarts.length) return lineStarts[nextIdx];
    return source.length;
  }

  void _markNameUsed(String name, _LexicalScope scope) {
    final tb = scope.lookupBinding(name);
    if (tb != null) tb.read = true;
    for (final imp in _trackedImports) {
      if (!imp.used && imp.providedNames.contains(name)) {
        imp.used = true;
      }
    }
  }

  void _markBindingMutated(String name, _LexicalScope scope) {
    final tb = scope.lookupBinding(name);
    if (tb != null) tb.mutated = true;
  }

  String? _findClosest(
    String name,
    Iterable<String> candidates, {
    Set<String>? preferred,
  }) {
    if (name.isEmpty) return null;
    final maxDist = name.length <= 2 ? 1 : 2;
    String? best;
    var bestDist = maxDist + 1;
    var bestPreferred = false;
    for (final c in candidates) {
      if (c.isEmpty || c == '_' || c == '\$' || c == name) continue;
      final d = editDistance(name, c);
      if (d > maxDist) continue;
      final isPref = preferred != null && preferred.contains(c);
      if (d < bestDist || (d == bestDist && isPref && !bestPreferred)) {
        bestDist = d;
        best = c;
        bestPreferred = isPref;
      }
    }
    return best;
  }

  void _reportUndefined(
    String name,
    SourceSpan span,
    _LexicalScope scope, {
    bool isMutationTarget = false,
    bool isDecoratorTarget = false,
    CallExpression? asCall,
  }) {
    if (scope.suppressUnknown || name.isEmpty || name == '_') return;
    final start = _offsetAt(span.line, span.column);
    final end = (start + name.length).clamp(start, source.length);
    if (!_emittedKeys.add('E200:$start:$end:$name')) return;

    final userNames = scope.collectAllUserNames();
    final closest = _findClosest(
      name,
      isDecoratorTarget ? userNames : scope.collectAllNames(),
      preferred: userNames,
    );
    final fixes = <QudsQuickFix>[];
    String? help;

    // 1. Auto-Import Quick Fixes (`+ Import quds:math` / `+ Import helpers.quds`)
    if (!isMutationTarget && findAutoImports != null) {
      final candidates = findAutoImports!(name);
      for (final cand in candidates.take(2)) {
        final insertText = _importInsertOffset == source.length &&
                source.isNotEmpty &&
                !source.endsWith('\n')
            ? '\n${cand.importStatement}\n'
            : '${cand.importStatement}\n';
        fixes.add(QudsQuickFix(
          title: 'Import `${cand.label}` (${cand.importStatement})',
          edits: [
            QudsTextEdit(
              startOffset: _importInsertOffset,
              endOffset: _importInsertOffset,
              replacement: insertText,
            ),
          ],
        ));
        help ??= 'Import `${cand.label}` with `${cand.importStatement}`.';
      }
    }
    final hasAutoImport = fixes.isNotEmpty;

    // 2. Spelling Quick Fix (`Did you mean ...?`)
    if (closest != null) {
      final preferSpellingOverImport = !hasAutoImport ||
          (userNames.contains(closest) && editDistance(name, closest) <= 1);
      if (start < end && source.substring(start, end) == name) {
        final spellFix = QudsQuickFix(
          title: 'Did you mean `$closest`?',
          edits: [
            QudsTextEdit(
              startOffset: start,
              endOffset: end,
              replacement: closest,
            ),
          ],
        );
        if (preferSpellingOverImport) {
          fixes.insert(0, spellFix);
        } else {
          fixes.add(spellFix);
        }
      }
      if (preferSpellingOverImport) {
        help = 'Did you mean `$closest`?';
      }
    }

    // 3. Create Missing Function / Variable Quick Fix
    if (asCall != null) {
      final params = <String>[];
      for (var i = 0; i < asCall.arguments.length; i++) {
        final arg = asCall.arguments[i];
        final pName = arg.name ??
            (arg.value is Identifier
                ? (arg.value as Identifier).name
                : 'arg$i');
        final pType = _inferExprType(arg.value, scope);
        params.add(pType != null ? '$pName: $pType' : pName);
      }
      final stub =
          '\n$name(${params.join(', ')}) -> Object?:\n  # TODO: implement $name\n  return null\n';
      fixes.add(QudsQuickFix(
        title: 'Create function `$name(${params.join(', ')})`',
        edits: [
          QudsTextEdit(
            startOffset: source.length,
            endOffset: source.length,
            replacement: source.endsWith('\n') ? stub : '\n$stub',
          ),
        ],
      ));
    } else if (!isMutationTarget && !isDecoratorTarget && closest == null) {
      final lineStart = _lineStartOffset(span.line);
      final indentLen = _leadingSpacesAt(lineStart);
      final indent = ' ' * indentLen;
      fixes.add(QudsQuickFix(
        title: 'Declare `$name = ...` above',
        edits: [
          QudsTextEdit(
            startOffset: lineStart,
            endOffset: lineStart,
            replacement: '$indent$name = null\n',
          ),
        ],
      ));
    } else if (isMutationTarget && closest == null) {
      final lineStart = _lineStartOffset(span.line);
      final indentLen = _leadingSpacesAt(lineStart);
      final indent = ' ' * indentLen;
      fixes.add(QudsQuickFix(
        title: 'Declare `var $name = 0` above',
        edits: [
          QudsTextEdit(
            startOffset: lineStart,
            endOffset: lineStart,
            replacement: '${indent}var $name = 0\n',
          ),
        ],
      ));
      help ??= 'Declare `var $name = ...` before updating it.';
    }

    help ??= 'Check the spelling or define `$name` before using it.';

    diagnostics.add(QudsEditorDiagnostic(
      code: 'E200',
      message: 'Undefined name `$name`.',
      severity: QudsDiagnosticSeverity.error,
      line: span.line,
      column: span.column,
      startOffset: start,
      endOffset: end,
      help: help,
      quickFixes: fixes,
    ));
  }

  int _leadingSpacesAt(int lineStart) {
    var i = lineStart;
    while (i < source.length && source.codeUnitAt(i) == 32) {
      i++;
    }
    return i - lineStart;
  }

  String _stripTypeArgs(String typeName) {
    final idx = typeName.indexOf('<');
    final base = idx >= 0 ? typeName.substring(0, idx) : typeName;
    return base.endsWith('?') ? base.substring(0, base.length - 1) : base;
  }

  String _normalizeType(String raw) {
    final t = raw.trim();
    if (t.startsWith('readonly ')) {
      return t.substring('readonly '.length).trim();
    }
    return t;
  }

  String? _inferExprType(Expression expr, _LexicalScope scope) {
    switch (expr) {
      case Literal(:final value):
        if (value is int) return 'int';
        if (value is double) return 'double';
        if (value is String) return 'String';
        if (value is bool) return 'bool';
        if (value == null) return 'Null';
        return null;
      case InterpolatedString():
        return 'String';
      case ListExpression():
      case CollectionFor():
        return 'List';
      case MapExpression():
      case MapComprehension():
        return 'Map';
      case SetExpression():
        return 'Set';
      case DurationLiteral():
        return 'Duration';
      case Identifier(:final name):
        return scope.lookupType(name);
      case CallExpression(:final callee):
        if (callee is Identifier) {
          final name = callee.name;
          if (_topLevelClasses.containsKey(name)) return name;
          final fns = scope.lookupFunctions(name);
          if (fns != null && fns.length == 1) {
            final ret = fns.first.returnType;
            if (ret != null && ret.isNotEmpty && ret != '<infer>') {
              return _normalizeType(ret);
            }
          }
        }
        return null;
      case UnaryExpression(:final operator, :final operand):
        if (operator == 'not' || operator == '!') return 'bool';
        if (operator == '-') return _inferExprType(operand, scope);
        return null;
      case BinaryExpression(:final left, :final operator, :final right):
        if (const {'==', '!=', '<', '<=', '>', '>=', 'and', 'or', '&&', '||'}
            .contains(operator)) {
          return 'bool';
        }
        final lt = _inferExprType(left, scope);
        final rt = _inferExprType(right, scope);
        if (operator == '+') {
          if (lt == 'String' || rt == 'String') return 'String';
          if (lt == 'int' && rt == 'int') return 'int';
          if (lt == 'double' || rt == 'double') return 'double';
        }
        if (operator == '/') return 'double';
        if (operator == '~/') return 'int';
        if (const {'-', '*', '%'}.contains(operator)) {
          if (lt == 'int' && rt == 'int') return 'int';
          if (lt == 'double' || rt == 'double') return 'double';
        }
        return null;
      case TypeTestExpression(:final operator, :final type):
        if (operator == 'is' || operator == 'is!') return 'bool';
        if (operator == 'as') return _normalizeType(type);
        return null;
      case ConversionExpression(:final type, :final safe):
        final t = _normalizeType(type);
        return safe && !t.endsWith('?') ? '$t?' : t;
      default:
        return null;
    }
  }

  bool _isTypeAssignable(String actualRaw, String expectedRaw) {
    final actual = _normalizeType(actualRaw);
    final expected = _normalizeType(expectedRaw);
    if (actual.isEmpty || expected.isEmpty || expected == '<infer>') {
      return true;
    }
    if (expected == 'dynamic' ||
        expected == 'Object' ||
        expected == 'Object?') {
      return true;
    }
    if (actual == 'Null') {
      return expected.endsWith('?') ||
          expected == 'Null' ||
          expected.startsWith('Optional');
    }
    final expectedNullable = expected.endsWith('?');
    final expBase = _stripTypeArgs(expected);
    final actBase = _stripTypeArgs(actual);
    if (actBase == expBase) return true;
    if (expBase == 'num' && (actBase == 'int' || actBase == 'double')) {
      return true;
    }
    if (expBase == 'double' && actBase == 'int') {
      // Quds/Dart allows numeric promotion of int literals in many contexts;
      // keep zero false positives for `double` params passed `int`.
      return true;
    }
    if (expBase == 'Iterable' && (actBase == 'List' || actBase == 'Set')) {
      return true;
    }
    if (expBase == 'Optional') return true;
    if (expBase == 'Future' || expBase == 'FutureOr') return true;
    // Generic single-letter type parameter like `T`, `E`, `R`, `K`, `V`
    if (expBase.length == 1 &&
        expBase.codeUnitAt(0) >= 65 &&
        expBase.codeUnitAt(0) <= 90) {
      return true;
    }
    // Check local class inheritance
    if (_topLevelClasses.containsKey(actBase) &&
        _topLevelClasses.containsKey(expBase)) {
      var cur = _topLevelClasses[actBase];
      final seen = <String>{};
      while (cur != null && seen.add(cur.name)) {
        if (cur.name == expBase) return true;
        if (cur.interfaces.any((i) => _stripTypeArgs(i) == expBase)) {
          return true;
        }
        if (cur.mixins.any((m) => _stripTypeArgs(m) == expBase)) return true;
        final sup = cur.superclass;
        if (sup == null) break;
        final supBase = _stripTypeArgs(sup);
        if (supBase == expBase) return true;
        cur = _topLevelClasses[supBase];
      }
    }
    // Only flag when BOTH actual and expected are known concrete scalar/collection/local types
    const knownConcrete = {
      'int',
      'double',
      'num',
      'String',
      'bool',
      'List',
      'Map',
      'Set'
    };
    final actKnown = knownConcrete.contains(actBase) ||
        _topLevelClasses.containsKey(actBase);
    final expKnown = knownConcrete.contains(expBase) ||
        _topLevelClasses.containsKey(expBase);
    if (!actKnown || !expKnown) return true;
    if (expectedNullable && actual == 'Null') return true;
    return false;
  }

  void _collectClassMembers(
    ClassDeclaration cls,
    Set<String> out, {
    required Set<String> visited,
    required void Function() markExternal,
  }) {
    if (!visited.add(cls.name)) return;
    for (final f in cls.fields) {
      out.add(f.name);
    }
    for (final p in cls.properties) {
      out.add(p.name);
    }
    for (final m in cls.methods) {
      out.add(m.name);
    }
    for (final c in cls.cases) {
      out.add(c.name);
    }
    if (cls.superclass != null && cls.superclass!.isNotEmpty) {
      final superDecl =
          _topLevelClasses[_stripTypeArgs(cls.superclass!.trim())];
      if (superDecl != null) {
        _collectClassMembers(
          superDecl,
          out,
          visited: visited,
          markExternal: markExternal,
        );
      } else {
        markExternal();
      }
    }
    for (final mix in cls.mixins) {
      final mixDecl = _topLevelClasses[_stripTypeArgs(mix.trim())];
      if (mixDecl != null) {
        _collectClassMembers(
          mixDecl,
          out,
          visited: visited,
          markExternal: markExternal,
        );
      } else {
        markExternal();
      }
    }
  }

  static const Set<String> _objectBuiltinMembers = {
    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    'copyWith',
  };

  void _checkLocalClassMemberAccess(MemberAccess node, _LexicalScope scope) {
    final recvType = _inferExprType(node.object, scope);
    if (recvType == null) return;
    final className = _stripTypeArgs(recvType);
    final cls = _topLevelClasses[className];
    if (cls == null) return;

    var hasExternalSuper = cls.kind == 'augment';
    final members = Set<String>.from(_objectBuiltinMembers);
    _collectClassMembers(
      cls,
      members,
      visited: <String>{},
      markExternal: () => hasExternalSuper = true,
    );
    if (hasExternalSuper || members.contains(node.name)) return;

    final accessStart = _offsetAt(node.span.line, node.span.column);
    final dotIdx = source.indexOf('.${node.name}', accessStart);
    final memberStart = dotIdx >= 0 ? dotIdx + 1 : accessStart;
    final memberEnd =
        (memberStart + node.name.length).clamp(memberStart, source.length);
    if (!_emittedKeys.add('E213:$memberStart:$memberEnd:${node.name}')) return;

    final ownMembers = members.difference(_objectBuiltinMembers);
    final closest = _findClosest(node.name, ownMembers);
    final fixes = <QudsQuickFix>[];
    if (closest != null &&
        memberStart < memberEnd &&
        source.substring(memberStart, memberEnd) == node.name) {
      fixes.add(QudsQuickFix(
        title: 'Did you mean `.$closest`?',
        edits: [
          QudsTextEdit(
            startOffset: memberStart,
            endOffset: memberEnd,
            replacement: closest,
          ),
        ],
      ));
    }

    diagnostics.add(QudsEditorDiagnostic(
      code: 'E213',
      message: 'Class `$className` has no member `${node.name}`.',
      severity: QudsDiagnosticSeverity.error,
      line: node.span.line,
      column: node.span.column,
      startOffset: memberStart,
      endOffset: memberEnd,
      help: closest != null
          ? 'Did you mean `.$closest`?'
          : 'Available members: ${ownMembers.take(8).join(', ')}',
      quickFixes: fixes,
    ));
  }

  void _walkPattern(
    Pattern pat,
    _LexicalScope exprScope,
    _LexicalScope bindScope,
  ) {
    switch (pat) {
      case WildcardPattern():
        return;
      case BindingPattern(:final name):
        bindScope.bindLocal(name);
      case TypedPattern(:final type, :final name):
        if (name != null) bindScope.bindLocal(name, type: _normalizeType(type));
      case RestPattern(:final name):
        if (name != null) bindScope.bindLocal(name);
      case LiteralPattern(:final literal):
        _walkExpr(literal, exprScope);
      case RelationalPattern(:final value):
        _walkExpr(value, exprScope);
      case ConstructorPattern(:final fields):
        for (final f in fields) {
          _walkPattern(f, exprScope, bindScope);
        }
      case ListPattern(:final elements):
        for (final e in elements) {
          _walkPattern(e, exprScope, bindScope);
        }
      case MapPattern(:final keys, :final values):
        for (final k in keys) {
          _walkExpr(k, exprScope);
        }
        for (final v in values) {
          _walkPattern(v, exprScope, bindScope);
        }
      case OrPattern(:final left, :final right):
      case AndPattern(:final left, :final right):
        _walkPattern(left, exprScope, bindScope);
        _walkPattern(right, exprScope, bindScope);
      case CastPattern(:final inner):
      case NullCheckPattern(:final inner):
      case NullAssertPattern(:final inner):
        _walkPattern(inner, exprScope, bindScope);
    }
  }

  void _checkCallArityAndTypes(CallExpression call, _LexicalScope scope) {
    if (call.callee is! Identifier) return;
    final fnName = (call.callee as Identifier).name;
    if (scope.isFunctionShadowed(fnName)) return;
    final overloads = scope.lookupFunctions(fnName);
    if (overloads == null || overloads.length != 1) return;
    final fn = overloads.first;
    if (fn.parameters.any((p) => p.variadic)) return;
    if (call.arguments.any((a) => a.value is SpreadElement)) return;

    final paramByName = {for (final p in fn.parameters) p.name: p};
    final positionalParams = fn.parameters
        .where((p) => p.kind != ParameterKind.requiredNamed)
        .toList();
    var posCount = 0;
    var namedCount = 0;
    for (final arg in call.arguments) {
      if (arg.name == null) {
        if (posCount < positionalParams.length) {
          final expectedParam = positionalParams[posCount];
          _checkArgType(fnName, expectedParam, arg.value, scope);
        }
        posCount++;
      } else {
        namedCount++;
        final expectedParam = paramByName[arg.name!];
        if (expectedParam == null) {
          final start = _offsetAt(arg.span.line, arg.span.column);
          final end = (start + arg.name!.length).clamp(start, source.length);
          if (_emittedKeys.add('E212:$start:$end:${arg.name}')) {
            final closest = _findClosest(arg.name!, paramByName.keys);
            final fixes = <QudsQuickFix>[];
            if (closest != null &&
                start < end &&
                source.substring(start, end) == arg.name!) {
              fixes.add(QudsQuickFix(
                title: 'Did you mean `$closest`?',
                edits: [
                  QudsTextEdit(
                    startOffset: start,
                    endOffset: end,
                    replacement: closest,
                  ),
                ],
              ));
            }
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E212',
              message:
                  'Function `$fnName` has no parameter named `${arg.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: arg.span.line,
              column: arg.span.column,
              startOffset: start,
              endOffset: end,
              help: closest != null
                  ? 'Did you mean `$closest`?'
                  : 'Available parameters: ${fn.parameters.map((p) => p.name).join(', ')}',
              quickFixes: fixes,
            ));
          }
        } else {
          _checkArgType(fnName, expectedParam, arg.value, scope);
        }
      }
    }

    final minRequired = fn.parameters
        .where((p) =>
            p.defaultValue == null &&
            p.kind != ParameterKind.optionalPositional &&
            p.kind != ParameterKind.optionalNamed &&
            !p.type.startsWith('Optional'))
        .length;
    final maxPositional = positionalParams.length;
    final totalArgs = posCount + namedCount;

    String? arityMsg;
    if (posCount > maxPositional) {
      arityMsg =
          'Too many positional arguments for `$fnName`: expected at most $maxPositional, got $posCount.';
    } else if (totalArgs > fn.parameters.length) {
      arityMsg =
          'Too many arguments for `$fnName`: expected at most ${fn.parameters.length}, got $totalArgs.';
    } else if (totalArgs < minRequired) {
      arityMsg =
          'Too few arguments for `$fnName`: expected at least $minRequired, got $totalArgs.';
    }

    if (arityMsg != null) {
      final start = _offsetAt(call.span.line, call.span.column);
      final end = (start + fnName.length).clamp(start, source.length);
      if (_emittedKeys.add('E212:$start:$end:$arityMsg')) {
        final sig = fn.parameters
            .map((p) => p.type == '<infer>' ? p.name : '${p.name}: ${p.type}')
            .join(', ');
        diagnostics.add(QudsEditorDiagnostic(
          code: 'E212',
          message: arityMsg,
          severity: QudsDiagnosticSeverity.error,
          line: call.span.line,
          column: call.span.column,
          startOffset: start,
          endOffset: end,
          help: 'Signature: `$fnName($sig)`',
        ));
      }
    }
  }

  void _checkArgType(
    String fnName,
    Parameter param,
    Expression argExpr,
    _LexicalScope scope,
  ) {
    if (param.type.isEmpty || param.type == '<infer>') return;
    final actualType = _inferExprType(argExpr, scope);
    if (actualType == null) return;
    if (_isTypeAssignable(actualType, param.type)) return;

    final start = _offsetAt(argExpr.span.line, argExpr.span.column);
    final end = (start + argExpr.span.length).clamp(start, source.length);
    if (!_emittedKeys.add('E300:$start:$end:$actualType:${param.type}')) return;

    diagnostics.add(QudsEditorDiagnostic(
      code: 'E300',
      message:
          'Argument of type `$actualType` cannot be passed to parameter `${param.name}: ${param.type}` of `$fnName`.',
      severity: QudsDiagnosticSeverity.error,
      line: argExpr.span.line,
      column: argExpr.span.column,
      startOffset: start,
      endOffset: end,
      help: 'Expected `${param.type}`, got `$actualType`.',
    ));
  }

  void _walkExpr(Expression expr, _LexicalScope scope) {
    switch (expr) {
      case Identifier(:final name, :final span):
        _markNameUsed(name, scope);
        if (!scope.hasName(name)) {
          _reportUndefined(name, span, scope);
        }
      case AssignExpression(:final name, :final value, :final span):
        _walkExpr(value, scope);
        _markBindingMutated(name, scope);
        if (!scope.hasName(name)) {
          _reportUndefined(name, span, scope, isMutationTarget: true);
        }
      case CallExpression(:final callee, :final arguments):
        if (callee is Identifier) {
          _markNameUsed(callee.name, scope);
          if (!scope.hasName(callee.name)) {
            _reportUndefined(
              callee.name,
              callee.span,
              scope,
              asCall: expr,
            );
          }
        } else {
          _walkExpr(callee, scope);
        }
        for (final a in arguments) {
          _walkExpr(a.value, scope);
        }
        _checkCallArityAndTypes(expr, scope);
      case InterpolatedString(:final parts):
        for (final p in parts) {
          _walkExpr(p, scope);
        }
      case ShownExpression(:final value):
      case FormatSpecExpression(:final value):
        _walkExpr(value, scope);
      case WalrusExpression(:final name, :final value):
        _walkExpr(value, scope);
        if (!scope.hasName(name)) {
          scope.addName(name, isUser: true);
        } else {
          _markBindingMutated(name, scope);
        }
      case GeneratorExpression(:final body):
        _walkExpr(body, scope);
      case AwaitExpression(:final operand, :final span):
        _walkExpr(operand, scope);
        final fn = _activeFunction;
        if (fn != null && !fn.isAsync && fn.generator != 'async') {
          final start = _offsetAt(span.line, span.column);
          final end = (start + 5).clamp(start, source.length);
          if (_emittedKeys.add('E300:await:$start')) {
            final fnStart = _offsetAt(fn.span.line, fn.span.column);
            final fnLineEnd = _lineEndOffsetWithNewline(fn.span.line);
            final fnLine = source.substring(fnStart, fnLineEnd);
            final closeParen = fnLine.indexOf(')');
            final fixes = <QudsQuickFix>[];
            if (closeParen >= 0) {
              final insertPos = fnStart + closeParen + 1;
              fixes.add(QudsQuickFix(
                title: 'Make `${fn.name}` `async`',
                edits: [
                  QudsTextEdit(
                    startOffset: insertPos,
                    endOffset: insertPos,
                    replacement: ' async',
                  ),
                ],
              ));
            }
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E300',
              message: '`await` can only be used inside an `async` function.',
              severity: QudsDiagnosticSeverity.error,
              line: span.line,
              column: span.column,
              startOffset: start,
              endOffset: end,
              help: 'Add `async` to `${fn.name}`.',
              quickFixes: fixes,
            ));
          }
        }
      case UnaryExpression(:final operand):
      case TypeTestExpression(:final operand):
      case ConversionExpression(:final operand):
      case PropagateExpression(:final operand):
      case SpreadElement(:final operand):
        _walkExpr(operand, scope);
      case BinaryExpression(:final left, :final right):
        _walkExpr(left, scope);
        _walkExpr(right, scope);
      case ChainComparison(:final operands):
        for (final op in operands) {
          _walkExpr(op, scope);
        }
      case ListExpression(:final elements):
      case SetExpression(:final elements):
        for (final e in elements) {
          _walkExpr(e, scope);
        }
      case MapExpression(:final keys, :final values):
        for (var i = 0; i < keys.length; i++) {
          _walkExpr(keys[i], scope);
          _walkExpr(values[i], scope);
        }
      case RecordExpression(:final fields):
        for (final f in fields) {
          _walkExpr(f, scope);
        }
      case RangeExpression(:final start, :final end):
        _walkExpr(start, scope);
        _walkExpr(end, scope);
      case MemberAccess(:final object):
        _walkExpr(object, scope);
        _checkLocalClassMemberAccess(expr, scope);
      case IndexExpression(:final object, :final index):
        _walkExpr(object, scope);
        _walkExpr(index, scope);
      case SliceExpression(
          :final object,
          :final start,
          :final end,
          :final step
        ):
        _walkExpr(object, scope);
        if (start != null) _walkExpr(start, scope);
        if (end != null) _walkExpr(end, scope);
        if (step != null) _walkExpr(step, scope);
      case MultiIndexExpression(:final object, :final axes):
        _walkExpr(object, scope);
        for (final axis in axes) {
          if (axis.start != null) _walkExpr(axis.start!, scope);
          if (axis.end != null) _walkExpr(axis.end!, scope);
          if (axis.step != null) _walkExpr(axis.step!, scope);
        }
      case AwaitAllExpression(:final arms):
      case AwaitRaceExpression(:final arms):
      case AwaitSettledExpression(:final arms):
        for (final a in arms) {
          _walkExpr(a, scope);
        }
      case AwaitIsolateExpression(:final call):
        _walkExpr(call, scope);
      case NullAwareElement(:final value):
        _walkExpr(value, scope);
      case TypeApplication(:final callee):
        _walkExpr(callee, scope);
      case WithExpression(:final receiver, :final values):
        _walkExpr(receiver, scope);
        for (final v in values) {
          _walkExpr(v, scope);
        }
      case NullSafePipeExpression(:final left, :final tempName, :final call):
        _walkExpr(left, scope);
        final pipeScope = scope.child(extraNames: [tempName]);
        _walkExpr(call, pipeScope);
      case DotShorthand(:final arguments):
        if (arguments != null) {
          for (final a in arguments) {
            _walkExpr(a.value, scope);
          }
        }
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        _walkExpr(condition, scope);
        _walkExpr(thenValue, scope);
        _walkExpr(elseValue, scope);
      case TryExpression(:final operand, :final fallback):
        _walkExpr(operand, scope);
        _walkExpr(fallback, scope);
      case Lambda(:final parameters, :final expressionBody, :final body):
        final lamScope = scope.child();
        for (final p in parameters) {
          if (p.defaultValue != null) _walkExpr(p.defaultValue!, lamScope);
          lamScope.bindLocal(
            p.name,
            type: p.type == '<infer>' ? null : _normalizeType(p.type),
          );
        }
        final savedFn = _activeFunction;
        _activeFunction = null;
        if (expressionBody != null) _walkExpr(expressionBody, lamScope);
        if (body != null) _walkBlock(body, lamScope, isTopLevel: false);
        _activeFunction = savedFn;
      case CaptureExpression(:final names, :final body, :final span):
        for (final n in names) {
          _markNameUsed(n, scope);
          if (!scope.hasName(n)) _reportUndefined(n, span, scope);
        }
        _walkExpr(body, scope);
      case DoExpression(:final body):
        _walkBlock(body, scope.child(), isTopLevel: false);
      case LoopExpression(:final loop, :final fallback):
        _walkBlock([loop], scope.child(), isTopLevel: false);
        if (fallback != null) _walkExpr(fallback, scope);
      case WhereExpression(:final value, :final bindings):
        final wScope = scope.child();
        _walkBlock(bindings, wScope, isTopLevel: false);
        _walkExpr(value, wScope);
      case MatchExpression(:final value, :final arms):
        _walkExpr(value, scope);
        for (final arm in arms) {
          final armScope = scope.child();
          _walkPattern(arm.pattern, scope, armScope);
          if (arm.guard != null) _walkExpr(arm.guard!, armScope);
          _walkExpr(arm.result, armScope);
        }
      case CollectionIf(
          :final condition,
          :final pattern,
          :final guard,
          :final thenElements,
          :final elseElements,
        ):
        _walkExpr(condition, scope);
        final thenScope = scope.child();
        if (pattern != null) _walkPattern(pattern, scope, thenScope);
        if (guard != null) _walkExpr(guard, thenScope);
        for (final e in thenElements) {
          _walkExpr(e, thenScope);
        }
        for (final e in elseElements) {
          _walkExpr(e, scope);
        }
      case CollectionFor(
          :final name,
          :final index,
          :final iterable,
          :final filter,
          :final body,
        ):
        _walkExpr(iterable, scope);
        final fScope = scope.child();
        fScope.bindLocal(name);
        if (index != null) fScope.bindLocal(index);
        if (filter != null) _walkExpr(filter, fScope);
        for (final e in body) {
          _walkExpr(e, fScope);
        }
      case MapComprehension(
          :final condition,
          :final name,
          :final iterable,
          :final thenMap,
          :final elseMap,
        ):
        if (iterable != null) _walkExpr(iterable, scope);
        final mScope = scope.child();
        if (name != null) mScope.bindLocal(name);
        if (condition != null) _walkExpr(condition, mScope);
        _walkExpr(thenMap, mScope);
        if (elseMap != null) _walkExpr(elseMap, scope);
      case RetryExpression(
          :final attempts,
          :final delay,
          :final backoff,
          :final whenErrorName,
          :final whenCondition,
          :final bodyExpr,
          :final bodyStmts,
        ):
        _walkExpr(attempts, scope);
        if (delay != null) _walkExpr(delay, scope);
        if (backoff != null) _walkExpr(backoff, scope);
        if (whenCondition != null) {
          final wScope = scope.child();
          if (whenErrorName != null) wScope.bindLocal(whenErrorName);
          _walkExpr(whenCondition, wScope);
        }
        if (bodyExpr != null) _walkExpr(bodyExpr, scope);
        if (bodyStmts != null) {
          _walkBlock(bodyStmts, scope.child(), isTopLevel: false);
        }
      case TimeoutExpression(
          :final duration,
          :final bodyExpr,
          :final bodyStmts,
          :final fallbackExpr,
          :final fallbackStmts,
        ):
        _walkExpr(duration, scope);
        if (bodyExpr != null) _walkExpr(bodyExpr, scope);
        if (bodyStmts != null) {
          _walkBlock(bodyStmts, scope.child(), isTopLevel: false);
        }
        if (fallbackExpr != null) _walkExpr(fallbackExpr, scope);
        if (fallbackStmts != null) {
          _walkBlock(fallbackStmts, scope.child(), isTopLevel: false);
        }
      case RadixLiteral(:final raw):
        try {
          parseRadixLiteralText(raw);
        } on FormatException catch (e) {
          final start = _offsetAt(expr.span.line, expr.span.column);
          final end = (start + raw.length).clamp(start, source.length);
          if (_emittedKeys.add('E006:radix:$start')) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E006',
              message: e.message,
              severity: QudsDiagnosticSeverity.error,
              line: expr.span.line,
              column: expr.span.column,
              startOffset: start,
              endOffset: end,
            ));
          }
        }
        return;
      case DecimalLiteral(:final raw):
        try {
          parseDecimalLiteralText(raw);
        } on FormatException catch (e) {
          final start = _offsetAt(expr.span.line, expr.span.column);
          final end = (start + raw.length).clamp(start, source.length);
          if (_emittedKeys.add('E006:dec:$start')) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E006',
              message: e.message,
              severity: QudsDiagnosticSeverity.error,
              line: expr.span.line,
              column: expr.span.column,
              startOffset: start,
              endOffset: end,
            ));
          }
        }
        return;
      case Literal():
      case DurationLiteral():
      case UnitLiteral():
      case RegexLiteral():
      case ThisExpression():
      case NameofExpression():
      case SymbolExpression():
        return;
    }
  }

  void _checkReturnType(ReturnStatement stmt, _LexicalScope scope) {
    final fn = _activeFunction;
    if (fn == null || fn.generator.isNotEmpty) return;
    final ret = fn.returnType;
    if (ret == null || ret.isEmpty || ret == '<infer>') return;
    final normRet = _normalizeType(ret);
    if (normRet == 'void' && stmt.value != null) {
      final start = _offsetAt(stmt.span.line, stmt.span.column);
      final end = (start + 6).clamp(start, source.length);
      if (_emittedKeys.add('E300:voidret:$start')) {
        diagnostics.add(QudsEditorDiagnostic(
          code: 'E300',
          message:
              'Function `${fn.name}` has return type `void` and cannot return a value.',
          severity: QudsDiagnosticSeverity.error,
          line: stmt.span.line,
          column: stmt.span.column,
          startOffset: start,
          endOffset: end,
          help:
              'Remove the return value or change the return type of `${fn.name}`.',
        ));
      }
      return;
    }
    if (stmt.value == null) return;
    final expected =
        fn.isAsync && normRet.startsWith('Future<') && normRet.endsWith('>')
            ? normRet.substring('Future<'.length, normRet.length - 1).trim()
            : normRet;
    if (expected == 'void' || expected == 'Future<void>') return;
    final actual = _inferExprType(stmt.value!, scope);
    if (actual == null || _isTypeAssignable(actual, expected)) return;

    final start = _offsetAt(stmt.value!.span.line, stmt.value!.span.column);
    final end = (start + stmt.value!.span.length).clamp(start, source.length);
    if (_emittedKeys.add('E300:ret:$start:$actual:$expected')) {
      diagnostics.add(QudsEditorDiagnostic(
        code: 'E300',
        message:
            'Return value of type `$actual` does not match declared return type `$expected` of `${fn.name}`.',
        severity: QudsDiagnosticSeverity.error,
        line: stmt.value!.span.line,
        column: stmt.value!.span.column,
        startOffset: start,
        endOffset: end,
        help: 'Return a `$expected` value or update `-> $expected`.',
      ));
    }
  }

  void _walkAnnotations(List<Metadata> annotations, _LexicalScope scope) {
    for (final note in annotations) {
      final segs = note.segments;
      if (segs.isNotEmpty) {
        final root = segs.first;
        _markNameUsed(root, scope);
        if (note.isQualified && !scope.hasName(root)) {
          final rawStart = _offsetAt(note.span.line, note.span.column);
          final hasAt =
              rawStart < source.length && source.codeUnitAt(rawStart) == 64;
          final rootSpan = SourceSpan(
            note.span.line,
            note.span.column + (hasAt ? 1 : 0),
            root.length,
            file: note.span.file,
            offset: rawStart + (hasAt ? 1 : 0),
          );
          _reportUndefined(
            root,
            rootSpan,
            scope,
            isDecoratorTarget: true,
          );
        }
      }
      for (final arg in note.arguments) {
        _walkExpr(arg.value, scope);
      }
    }
  }

  void _checkFunctionBody(
    FunctionDeclaration fn,
    _LexicalScope enclosing, {
    required bool includeTopLevelBindings,
  }) {
    _walkAnnotations(fn.annotations, enclosing);
    final fnScope = enclosing.child(
      extraNames: [
        if (includeTopLevelBindings) ..._topLevelBindings,
        for (final tp in fn.typeParameters) tp.name,
      ],
      extraUserNames: includeTopLevelBindings ? _topLevelBindings : const [],
    );
    if (includeTopLevelBindings) {
      fnScope.addTypes(_topLevelBindingTypes);
    }
    for (final p in fn.parameters) {
      if (p.defaultValue != null) _walkExpr(p.defaultValue!, fnScope);
      fnScope.bindLocal(
        p.name,
        type: p.type == '<infer>' ? null : _normalizeType(p.type),
      );
    }
    final savedFn = _activeFunction;
    _activeFunction = fn;
    if (fn.expressionBody != null) {
      _walkExpr(fn.expressionBody!, fnScope);
      if (fn.returnType != null &&
          fn.returnType!.isNotEmpty &&
          fn.returnType != 'void' &&
          fn.returnType != '<infer>') {
        final expected = fn.isAsync &&
                fn.returnType!.startsWith('Future<') &&
                fn.returnType!.endsWith('>')
            ? fn.returnType!
                .substring('Future<'.length, fn.returnType!.length - 1)
                .trim()
            : _normalizeType(fn.returnType!);
        final actual = _inferExprType(fn.expressionBody!, fnScope);
        if (actual != null && !_isTypeAssignable(actual, expected)) {
          final start = _offsetAt(
            fn.expressionBody!.span.line,
            fn.expressionBody!.span.column,
          );
          final end = (start + fn.expressionBody!.span.length)
              .clamp(start, source.length);
          if (_emittedKeys.add('E300:exprret:$start:$actual:$expected')) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E300',
              message:
                  'Expression body of type `$actual` does not match return type `$expected` of `${fn.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: fn.expressionBody!.span.line,
              column: fn.expressionBody!.span.column,
              startOffset: start,
              endOffset: end,
              help: 'Return a `$expected` value or update `-> $expected`.',
            ));
          }
        }
      }
    }
    if (fn.body != null) _walkBlock(fn.body!, fnScope, isTopLevel: false);
    _activeFunction = savedFn;
  }

  void _walkBlock(
    List<Statement> stmts,
    _LexicalScope outerScope, {
    required bool isTopLevel,
  }) {
    final hasLocalFn =
        !isTopLevel && stmts.any((s) => s is FunctionDeclaration);
    final scope = hasLocalFn ? outerScope.child() : outerScope;

    if (!isTopLevel) {
      for (final s in stmts) {
        if (s is FunctionDeclaration) {
          scope.declareLocalFunction(s);
        } else if (s is ClassDeclaration) {
          scope.addName(s.name, isUser: true);
          if (s.kind == 'sealed' || s.kind == 'sealedType') {
            for (final c in s.cases) {
              scope.addName(c.name, isUser: true);
            }
          }
        } else if (s is AliasDeclaration) {
          scope.addName(s.name, isUser: true);
        }
      }
    }

    var terminated = false;
    for (final stmt in stmts) {
      if (terminated && includeWarnings) {
        final start = _offsetAt(stmt.span.line, stmt.span.column);
        final end = _lineEndOffsetWithNewline(stmt.span.line);
        if (_emittedKeys.add('W003:$start')) {
          diagnostics.add(QudsEditorDiagnostic(
            code: 'W003',
            message: 'Unreachable code — this statement will never execute.',
            severity: QudsDiagnosticSeverity.warning,
            line: stmt.span.line,
            column: stmt.span.column,
            startOffset: start,
            endOffset: end.clamp(start, source.length),
            help:
                'Remove unreachable statements after `return`, `throw`, `break`, or `continue`.',
            quickFixes: [
              QudsQuickFix(
                title: 'Remove unreachable statement',
                edits: [
                  QudsTextEdit(
                    startOffset: _lineStartOffset(stmt.span.line),
                    endOffset: end.clamp(
                        _lineStartOffset(stmt.span.line), source.length),
                    replacement: '',
                  ),
                ],
              ),
            ],
          ));
        }
      }

      switch (stmt) {
        case Binding(
            :final name,
            :final mode,
            :final type,
            :final operator,
            :final value,
            :final span,
          ):
          if (operator == '=' && value is Lambda) {
            final recScope = scope.child(
              extraNames: [name],
              extraUserNames: [name],
              shadowExtras: true,
            );
            _walkExpr(value, recScope);
          } else {
            _walkExpr(value, scope);
          }
          if (operator != '=') {
            _markBindingMutated(name, scope);
            if (!scope.hasName(name)) {
              _reportUndefined(name, span, scope, isMutationTarget: true);
            }
          } else {
            final wantsMut = mode == BindingMode.mutable ||
                mode == BindingMode.shadowMutable ||
                mode == BindingMode.lateMutable;
            final isShadow =
                mode == BindingMode.shadow || mode == BindingMode.shadowMutable;
            final existing = scope.lookupBinding(name);
            final inferredType = (type != null && type.isNotEmpty)
                ? _normalizeType(type)
                : _inferExprType(value, scope);
            if (existing != null && !wantsMut && !isShadow) {
              // Reassigning an existing mutable binding
              existing.mutated = true;
              if (inferredType != null) scope.setType(name, inferredType);
            } else {
              final tracked = _TrackedBinding(
                name: name,
                span: span,
                isMutable: wantsMut,
                isLocal: !isTopLevel,
                isParameter: false,
              );
              _allTrackedBindings.add(tracked);
              scope.bindLocal(name, type: inferredType, tracked: tracked);
              if (isTopLevel && inferredType != null) {
                _topLevelBindingTypes[name] = inferredType;
              }
            }
          }
        case ParallelAssignment(:final targets, :final values):
          for (final v in values) {
            _walkExpr(v, scope);
          }
          for (final t in targets) {
            _walkPattern(t, scope, scope);
          }
        case DestructureStatement(
            :final pattern,
            :final value,
            :final elseBody
          ):
          _walkExpr(value, scope);
          if (elseBody != null) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
          _walkPattern(pattern, scope, scope);
        case ExpressionStatement(:final expression):
          _walkExpr(expression, scope);
        case ReturnStatement(:final value):
          if (value != null) _walkExpr(value, scope);
          _checkReturnType(stmt, scope);
          terminated = true;
        case ResultStatement(:final value):
        case YieldStatement(:final value):
          _walkExpr(value, scope);
        case ThrowStatement(:final value):
          _walkExpr(value, scope);
          terminated = true;
        case DeferStatement(:final expression):
          _walkExpr(expression, scope);
        case RequireStatement(:final condition, :final message):
          _walkExpr(condition, scope);
          if (message != null) _walkExpr(message, scope);
        case RaiseStatement(:final name, :final arguments, :final span):
          _markNameUsed(name, scope);
          if (!scope.hasName(name)) {
            _reportUndefined(name, span, scope);
          }
          for (final a in arguments) {
            _walkExpr(a.value, scope);
          }
        case IndexAssignment(:final target, :final value):
          _walkExpr(target, scope);
          _walkExpr(value, scope);
        case MemberAssignment(:final object, :final value):
          _walkExpr(object, scope);
          _walkExpr(value, scope);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          _walkExpr(condition, scope);
          _walkBlock(thenBody, scope.child(), isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case IfLetStatement(
            :final name,
            :final value,
            :final thenBody,
            :final elseBody,
          ):
          _walkExpr(value, scope);
          final thenScope = scope.child()..bindLocal(name);
          _walkBlock(thenBody, thenScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case IfCaseStatement(
            :final scrutinee,
            :final pattern,
            :final guard,
            :final body,
            :final elseBody,
          ):
          _walkExpr(scrutinee, scope);
          final caseScope = scope.child();
          _walkPattern(pattern, scope, caseScope);
          if (guard != null) _walkExpr(guard, caseScope);
          _walkBlock(body, caseScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case GuardStatement(:final condition, :final elseBody):
          _walkExpr(condition, scope);
          _walkBlock(elseBody, scope.child(), isTopLevel: false);
        case GuardedStatement(
            :final statement,
            :final condition,
            :final letName,
            :final pattern,
            :final alternate,
          ):
          _walkExpr(condition, scope);
          final gScope = scope.child();
          if (letName != null) gScope.bindLocal(letName);
          if (pattern != null) _walkPattern(pattern, scope, gScope);
          _walkBlock([statement], gScope, isTopLevel: false);
          if (alternate != null) _walkExpr(alternate, scope);
        case WhenStatement(:final condition, :final body):
          _walkExpr(condition, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case ForStatement(
            :final name,
            :final index,
            :final iterable,
            :final step,
            :final body,
            :final elseBody,
          ):
          _walkExpr(iterable, scope);
          if (step != null) _walkExpr(step, scope);
          final loopScope = scope.child(extraNames: const ['\$'])
            ..bindLocal(name);
          if (index != null) loopScope.bindLocal(index);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case CForStatement(
            :final init,
            :final condition,
            :final step,
            :final body,
            :final elseBody,
          ):
          final loopScope = scope.child(extraNames: const ['\$']);
          _walkBlock([init], loopScope, isTopLevel: false);
          _walkExpr(condition, loopScope);
          if (step != null) _walkExpr(step, loopScope);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case WhileStatement(
            :final condition,
            :final letName,
            :final pattern,
            :final body,
            :final elseBody,
          ):
          _walkExpr(condition, scope);
          final loopScope = scope.child(extraNames: const ['\$']);
          if (letName != null) loopScope.bindLocal(letName);
          if (pattern != null) _walkPattern(pattern, scope, loopScope);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case RepeatStatement(
            :final count,
            :final body,
            :final condition,
            :final elseBody,
          ):
          if (count != null) _walkExpr(count, scope);
          final loopScope = scope.child(extraNames: const ['\$']);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (condition != null) _walkExpr(condition, loopScope);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case UsingStatement(
            :final name,
            :final value,
            :final body,
            :final scoped
          ):
          _walkExpr(value, scope);
          if (scoped) scope.bindLocal(name);
          if (body.isNotEmpty) {
            final uScope = scope.child()..bindLocal(name);
            _walkBlock(body, uScope, isTopLevel: false);
          }
        case LockStatement(:final mutex, :final body):
          _walkExpr(mutex, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case WatchStatement(:final value, :final body):
          _walkExpr(value, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case BatchStatement(:final body):
        case OnceStatement(:final body):
          _walkBlock(body, scope.child(), isTopLevel: false);
        case LabelStatement(:final statement):
          _walkBlock([statement], scope, isTopLevel: false);
        case TryStatement(
            :final body,
            :final catches,
            :final elseBody,
            :final finallyBody,
          ):
          _walkBlock(body, scope.child(), isTopLevel: false);
          for (final c in catches) {
            final cScope = scope.child();
            if (c.name.isNotEmpty) cScope.bindLocal(c.name);
            if (c.trace != null && c.trace!.isNotEmpty) {
              cScope.bindLocal(c.trace!);
            }
            _walkBlock(c.body, cScope, isTopLevel: false);
          }
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
          if (finallyBody.isNotEmpty) {
            _walkBlock(finallyBody, scope.child(), isTopLevel: false);
          }
        case MatchStatement(:final value, :final arms):
          _walkExpr(value, scope);
          for (final arm in arms) {
            final armScope = scope.child();
            _walkPattern(arm.pattern, scope, armScope);
            if (arm.guard != null) _walkExpr(arm.guard!, armScope);
            _walkBlock(arm.body, armScope, isTopLevel: false);
          }
        case FunctionDeclaration():
          _checkFunctionBody(stmt, scope, includeTopLevelBindings: isTopLevel);
        case ClassDeclaration():
          _walkAnnotations(stmt.annotations, scope);
          var hasExternalSuper = stmt.kind == 'augment';
          final members = <String>{};
          _collectClassMembers(
            stmt,
            members,
            visited: <String>{},
            markExternal: () => hasExternalSuper = true,
          );
          final clsScope = scope.child(
            suppressUnknown: scope.suppressUnknown || hasExternalSuper,
            extraNames: [
              ..._topLevelBindings,
              ...members,
              for (final tp in stmt.typeParameters) tp.name,
            ],
            extraUserNames: [..._topLevelBindings, ...members],
            shadowExtras: true,
          );
          clsScope.setType('this', stmt.name);
          for (final f in stmt.fields) {
            if (f.type.isNotEmpty && f.type != '<infer>') {
              clsScope.setType(f.name, _normalizeType(f.type));
            }
          }
          for (final f in stmt.fields) {
            _walkAnnotations(f.annotations, clsScope);
            if (f.initializer != null) _walkExpr(f.initializer!, clsScope);
            if (f.lazyBody != null) {
              _walkBlock(f.lazyBody!, clsScope.child(), isTopLevel: false);
            }
          }
          for (final req in stmt.requirements) {
            _walkExpr(req, clsScope);
          }
          for (final c in stmt.cases) {
            for (final a in c.arguments) {
              _walkExpr(a.value, clsScope);
            }
          }
          for (final ctor in stmt.constructors) {
            final ctorScope = clsScope.child();
            for (final p in ctor.parameters) {
              if (p.defaultValue != null) {
                _walkExpr(p.defaultValue!, ctorScope);
              }
              ctorScope.bindLocal(
                p.name,
                type: p.type == '<infer>' ? null : _normalizeType(p.type),
              );
            }
            if (ctor.superCall != null) {
              for (final a in ctor.superCall!.arguments) {
                _walkExpr(a.value, ctorScope);
              }
            }
            if (ctor.expressionBody != null) {
              _walkExpr(ctor.expressionBody!, ctorScope);
            }
            if (ctor.body != null) {
              _walkBlock(ctor.body!, ctorScope, isTopLevel: false);
            }
          }
          for (final prop in stmt.properties) {
            _walkAnnotations(prop.annotations, clsScope);
            if (prop.getter != null) _walkExpr(prop.getter!, clsScope);
            if (prop.getterBody != null) {
              _walkBlock(prop.getterBody!, clsScope.child(), isTopLevel: false);
            }
            if (prop.setterBody != null) {
              final setScope = clsScope.child();
              if (prop.setter != null && prop.setter!.isNotEmpty) {
                setScope.bindLocal(prop.setter!);
              }
              _walkBlock(prop.setterBody!, setScope, isTopLevel: false);
            }
          }
          for (final m in stmt.methods) {
            _checkFunctionBody(m, clsScope, includeTopLevelBindings: false);
          }
        case ExtensionDeclaration(:final methods, :final properties):
          final extScope = scope.child(
            suppressUnknown: true,
            extraNames: _topLevelBindings,
            extraUserNames: _topLevelBindings,
          );
          for (final prop in properties) {
            _walkAnnotations(prop.annotations, extScope);
            if (prop.getter != null) _walkExpr(prop.getter!, extScope);
            if (prop.getterBody != null) {
              _walkBlock(prop.getterBody!, extScope.child(), isTopLevel: false);
            }
            if (prop.setterBody != null) {
              _walkBlock(prop.setterBody!, extScope.child(), isTopLevel: false);
            }
          }
          for (final m in methods) {
            _checkFunctionBody(m, extScope, includeTopLevelBindings: false);
          }
        case TestDeclaration(:final body):
          final testScope = scope.child(extraNames: _testBuiltinIdentifiers);
          _walkBlock(body, testScope, isTopLevel: false);
        case TaskGroupStatement(:final children):
          for (final child in children) {
            if (child is Statement) {
              _walkBlock([child], scope, isTopLevel: false);
            } else if (child is Expression) {
              _walkExpr(child, scope);
            }
          }
        case ConfigDeclaration(:final name, :final value):
          if (value != null) _walkExpr(value, scope);
          final root = name.split('.').first;
          scope.addName(root, isUser: true);
        case BreakStatement(:final value):
          if (value != null) _walkExpr(value, scope);
          terminated = true;
        case ContinueStatement():
        case RethrowStatement():
          terminated = true;
        case ImportDeclaration(:final condition):
          if (condition != null) _walkExpr(condition, scope);
        case PartDirective():
        case SectionDeclaration():
        case AliasDeclaration():
        case UnitDeclaration():
        case BijectionDeclaration():
        case FlagsDeclaration():
        case LiteralUnionDeclaration():
        case AnnotationDeclaration():
          break;
      }
    }
  }

  void _emitQualityWarnings() {
    // W002: Unused imports
    for (final imp in _trackedImports) {
      if (imp.used) continue;
      final line = imp.decl.span.line;
      final start = _lineStartOffset(line);
      final end = _lineEndOffsetWithNewline(line);
      if (!_emittedKeys.add('W002:$start')) continue;
      diagnostics.add(QudsEditorDiagnostic(
        code: 'W002',
        message: 'Unused import `${imp.decl.uri}`.',
        severity: QudsDiagnosticSeverity.warning,
        line: line,
        column: imp.decl.span.column,
        startOffset: _offsetAt(line, imp.decl.span.column),
        endOffset:
            (end - (end > start && source.codeUnitAt(end - 1) == 10 ? 1 : 0))
                .clamp(start, source.length),
        help: 'Remove unused import `${imp.decl.uri}`.',
        quickFixes: [
          QudsQuickFix(
            title: 'Remove unused import `${imp.decl.uri}`',
            edits: [
              QudsTextEdit(
                startOffset: start,
                endOffset: end.clamp(start, source.length),
                replacement: '',
              ),
            ],
          ),
        ],
      ));
    }

    // W001 (unused local variable) & W004 (var never reassigned)
    for (final tb in _allTrackedBindings) {
      if (tb.name.startsWith('_')) continue;
      final lineStart = _lineStartOffset(tb.span.line);
      final start = _offsetAt(tb.span.line, tb.span.column);
      final lineEnd = _lineEndOffsetWithNewline(tb.span.line);
      final lineText = source.substring(lineStart, lineEnd);

      if (tb.isLocal && !tb.read && !tb.mutated) {
        final nameIdx = lineText.indexOf(tb.name);
        final nameStart = nameIdx >= 0 ? lineStart + nameIdx : start;
        final nameEnd =
            (nameStart + tb.name.length).clamp(nameStart, source.length);
        if (_emittedKeys.add('W001:$nameStart:${tb.name}')) {
          diagnostics.add(QudsEditorDiagnostic(
            code: 'W001',
            message: 'Unused local variable `${tb.name}`.',
            severity: QudsDiagnosticSeverity.warning,
            line: tb.span.line,
            column: tb.span.column,
            startOffset: nameStart,
            endOffset: nameEnd,
            help: 'Remove `${tb.name}` or prefix it with `_` (`_${tb.name}`).',
            quickFixes: [
              QudsQuickFix(
                title: 'Prefix with `_` (`_${tb.name}`)',
                edits: [
                  QudsTextEdit(
                    startOffset: nameStart,
                    endOffset: nameStart,
                    replacement: '_',
                  ),
                ],
              ),
              QudsQuickFix(
                title: 'Remove unused variable `${tb.name}`',
                edits: [
                  QudsTextEdit(
                    startOffset: lineStart,
                    endOffset: lineEnd.clamp(lineStart, source.length),
                    replacement: '',
                  ),
                ],
              ),
            ],
          ));
        }
      } else if (tb.isMutable && !tb.mutated) {
        final varIdx = lineText.indexOf('var ${tb.name}');
        if (varIdx >= 0) {
          final varStart = lineStart + varIdx;
          final varEnd = (varStart + 4).clamp(varStart, source.length);
          if (_emittedKeys.add('W004:$varStart:${tb.name}')) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'W004',
              message:
                  'Mutable binding `var ${tb.name}` is never reassigned — prefer immutable `${tb.name}`.',
              severity: QudsDiagnosticSeverity.warning,
              line: tb.span.line,
              column: tb.span.column,
              startOffset: varStart,
              endOffset: (varStart + 4 + tb.name.length)
                  .clamp(varStart, source.length),
              help: 'Remove `var` to make `${tb.name}` immutable.',
              quickFixes: [
                QudsQuickFix(
                  title: 'Make `${tb.name}` immutable (remove `var`)',
                  edits: [
                    QudsTextEdit(
                      startOffset: varStart,
                      endOffset: varEnd,
                      replacement: '',
                    ),
                  ],
                ),
              ],
            ));
          }
        }
      }
    }
  }
}
