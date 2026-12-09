import 'dart:io';

import 'ast.dart';
import 'augment.dart';
import 'dart_api.dart';
import 'emitter.dart';
import 'lexer.dart';
import 'libraries.dart';
import 'macros.dart';
import 'parser.dart';
import 'sdk.dart';
import 'readonly_runtime_source.dart';
import 'semantics.dart';
import 'sourcemap.dart';
import 'walk.dart';

/// One `.quds` file emitted by `@GenerateModel`.
class GeneratedModel {
  const GeneratedModel(this.fileName, this.source, this.sourceMap);
  final String fileName;
  final String source;
  final String sourceMap;
}

/// Generated Dart for one `quds:` library, written beside the caller's output.
class SdkBundle {
  const SdkBundle(this.fileName, this.source);
  final String fileName;
  final String source;
}

class Compilation {
  const Compilation(this.program, this.semantics, this.dart,
      {this.sourceMap,
      this.dependencies = const [],
      this.models = const [],
      this.bundles = const []});
  final Program program;
  final SemanticModel semantics;
  final String dart;
  final String? sourceMap;

  /// Absolute paths of this source and the `.quds` files it loaded.
  final List<String> dependencies;

  /// Deterministic Quds sources derived from `@GenerateModel` classes.
  final List<GeneratedModel> models;

  /// SDK libraries this program imports, as sibling Dart files.
  final List<SdkBundle> bundles;
}

/// Relocate the shared runtime when emitting a dependency graph into several
/// directories. All modules must resolve to the same runtime library URI.
Compilation relocateReadonlyRuntime(Compilation result, String relativeUri) {
  if (relativeUri == 'quds_readonly.dart') return result;
  final uri = Uri.parse(relativeUri);
  if (uri.hasScheme ||
      relativeUri.contains("'") ||
      relativeUri.contains(r'$') ||
      relativeUri.contains('\n')) {
    throw ArgumentError.value(
        relativeUri, 'relativeUri', 'Expected a relative generated-file URI');
  }
  String relocate(String source) => source
      .replaceAll("import 'quds_readonly.dart'", "import '$relativeUri'")
      .replaceAll("export 'quds_readonly.dart'", "export '$relativeUri'");
  return Compilation(result.program, result.semantics, relocate(result.dart),
      sourceMap: result.sourceMap,
      dependencies: result.dependencies,
      models: result.models,
      bundles: [
        for (final bundle in result.bundles)
          SdkBundle(
              bundle.fileName == 'quds_readonly.dart'
                  ? uri.toFilePath()
                  : bundle.fileName,
              relocate(bundle.source))
      ]);
}

/// Route generated SDK libraries to one directory for the entire output graph.
/// All SDK bundles remain siblings there, preserving Dart type/error identity.
Compilation relocateGeneratedLibraries(Compilation result, String directory) {
  if (directory.isEmpty) return result;
  final uri = Uri.parse(directory);
  if (uri.hasScheme ||
      uri.hasAuthority ||
      !directory.endsWith('/') ||
      directory.contains("'") ||
      directory.contains(r'$') ||
      directory.contains('\n')) {
    throw ArgumentError.value(
        directory, 'directory', 'Expected a relative directory URI');
  }
  final names = {
    'quds_readonly.dart',
    ...sdkLibraryNames().map(sdkDartFileName)
  };
  String relocate(String source) => source.split('\n').map((line) {
        for (final name in names) {
          for (final kind in ['import', 'export']) {
            final prefix = "$kind '$name'";
            if (line.startsWith(prefix)) {
              return "$kind '$directory$name'${line.substring(prefix.length)}";
            }
          }
        }
        return line;
      }).join('\n');
  return Compilation(result.program, result.semantics, relocate(result.dart),
      sourceMap: result.sourceMap,
      dependencies: result.dependencies,
      models: result.models,
      bundles: [
        for (final bundle in result.bundles)
          SdkBundle('$directory${bundle.fileName}', bundle.source)
      ]);
}

/// Writes [result]'s SDK libraries into [directory].
void writeSdkBundles(String directory, Compilation result) {
  for (final bundle in result.bundles) {
    final file = File('$directory${Platform.pathSeparator}${bundle.fileName}');
    if (file.existsSync() && file.readAsStringSync() == bundle.source) continue;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(bundle.source);
  }
}

Compilation compile(String source,
    {String file = '<input>',
    bool partial = false,
    bool emitDart = true,
    String? targetPlatform,
    bool? flutter,
    String? packageConfigFrom,
    bool testing = false}) {
  final parser = Parser(Lexer().tokenize(source, file: file));
  final parsed = parser.parse(partial: partial);
  if (partial && parser.errors.isNotEmpty && parsed.statements.isEmpty) {
    throw parser.errors.first;
  }
  var program = expandMacros(parsed);
  final sourcePath = file == '<input>' ? file : File(file).absolute.path;
  final configOrigin =
      packageConfigFrom ?? (sourcePath == '<input>' ? null : sourcePath);
  if (sourcePath != '<input>') _checkLanguage(sourcePath);
  final framework =
      flutter ?? (sourcePath != '<input>' && packageUsesFlutter(sourcePath));
  final target = targetPlatform ?? (framework ? 'flutter' : 'vm');
  if (!{'vm', 'web', 'flutter'}.contains(target)) {
    throw ArgumentError.value(target, 'targetPlatform');
  }
  final selector = Analyzer(
      file: sourcePath,
      targetPlatform: target,
      flutter: framework,
      packageConfigFrom: configOrigin,
      testing: testing);
  final libraries = <String, Program>{};
  var library = sourcePath;
  _loadSdkImports(program, libraries, selector);
  if (sourcePath != '<input>') {
    libraries[sourcePath] = program;
    _loadLibraries(program, sourcePath, libraries, selector,
        configOrigin: configOrigin);
    final parts = program.statements.whereType<PartDirective>().toList();
    final ofs = parts.where((item) => item.of).toList();
    final owned = parts.where((item) => !item.of).toList();
    if (ofs.length == 1 && owned.isEmpty) {
      library = Uri.file(sourcePath).resolve(ofs.single.uri).toFilePath();
    }
  }
  final normalized = normalizeConversions(
      normalizeAugments({...libraries, sourcePath: program}));
  libraries
    ..clear()
    ..addAll(normalized);
  program = normalized[sourcePath]!;
  if (sourcePath == '<input>') libraries.remove(sourcePath);
  final semantics = Analyzer(
          library: library,
          file: sourcePath,
          targetPlatform: target,
          flutter: framework,
          packageConfigFrom: configOrigin,
          testing: testing)
      .analyze(program, libraries: libraries);
  semantics.protectWithMeta =
      sourcePath != '<input>' && packageDependsOnMeta(sourcePath);
  final emitter = DartEmitter(semantics);
  final dart = emitter.emit(program);
  final dependencies = _collectDependencies(
    libraries,
    semantics,
    sourcePath,
    configOrigin,
  );
  if (!emitDart) {
    return Compilation(program, semantics, '', dependencies: dependencies);
  }
  final generated = file.endsWith('.quds')
      ? '${file.substring(0, file.length - 5)}.dart'
      : 'out.dart';
  return Compilation(program, semantics, dart,
      sourceMap: sourceMapFor(emitter, generated, file,
          program: program, source: source),
      dependencies: dependencies,
      models: _generatedModels(program, file),
      bundles: _compilationBundles(semantics, dart));
}

List<String> _collectDependencies(
  Map<String, Program> libraries,
  SemanticModel semantics,
  String sourcePath,
  String? configOrigin,
) {
  final deps = <String>{
    for (final key in libraries.keys)
      if (!key.startsWith('quds:')) key,
  };
  final sdkRoot = dartSdkRoot();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  bool isImmutableSdkPath(String p) {
    if (sdkRoot != null && p.startsWith(sdkRoot)) return true;
    if (flutterRoot != null &&
        flutterRoot.isNotEmpty &&
        p.startsWith(flutterRoot)) {
      return true;
    }
    if (p.contains('/.pub-cache/') || p.contains(r'\.pub-cache\')) return true;
    return false;
  }

  for (final imp in semantics.imports) {
    if (!imp.uri.startsWith('package:') || !imp.uri.endsWith('.dart')) continue;
    final from = imp.span.file == '<input>' ? sourcePath : imp.span.file;
    if (from == '<input>') continue;
    final dartFile = packageDartFile(
      from,
      imp.uri,
      packageConfigFrom: configOrigin,
    );
    if (dartFile == null) continue;
    final abs = dartFile.absolute.path;
    if (!isImmutableSdkPath(abs)) {
      deps.add(abs);
      for (final f in dartApiTransitiveFiles(dartFile, from: from)) {
        if (!isImmutableSdkPath(f)) deps.add(f);
      }
    }
  }
  return deps.toList()..sort();
}

List<SdkBundle> _compilationBundles(SemanticModel semantics, String dart) {
  final result = _sdkBundles(semantics);
  if (dart.contains("import 'quds_readonly.dart'") ||
      result.any((b) => b.source.contains("import 'quds_readonly.dart'"))) {
    result.add(SdkBundle('quds_readonly.dart', readonlyRuntimeSource));
  }
  return result;
}

final _sdkDartCache = <String, String>{};
var _compilingSdk = false;

String? _sdkDart(String name,
    {String targetPlatform = 'vm', bool flutter = false}) {
  if (name == 'ffi') {
    return _qudsFfiRuntimeDart(web: targetPlatform == 'web');
  }
  final source = readSdk(name);
  if (source == null) return null;
  final cacheKey = '$targetPlatform:$flutter:$source';
  final cached = _sdkDartCache[cacheKey];
  if (cached != null) return cached;
  if (_compilingSdk) return null;
  _compilingSdk = true;
  try {
    final path = sdkPath(name);
    final dart = compile(source,
            file: path ?? '<input>',
            targetPlatform: targetPlatform,
            flutter: flutter)
        .dart;
    _sdkDartCache[cacheKey] = dart;
    return dart;
  } finally {
    _compilingSdk = false;
  }
}

String _qudsFfiRuntimeDart({required bool web}) {
  if (web) {
    return '''
// Generated by Quds compiler (`quds:ffi` web stub). Do not edit.
// ignore_for_file: type=lint

bool isSupported() => false;

int open(String path) =>
    throw UnsupportedError('Native FFI (`quds:ffi`) is not available on web.');

double callDouble1(int handle, String symbol, double x) =>
    throw UnsupportedError('Native FFI (`quds:ffi`) is not available on web.');

double callDouble2(int handle, String symbol, double x, double y) =>
    throw UnsupportedError('Native FFI (`quds:ffi`) is not available on web.');

int callInt1(int handle, String symbol, int x) =>
    throw UnsupportedError('Native FFI (`quds:ffi`) is not available on web.');

int callInt2(int handle, String symbol, int x, int y) =>
    throw UnsupportedError('Native FFI (`quds:ffi`) is not available on web.');

void close(int handle) {}
''';
  }
  return '''
// Generated by Quds compiler (`quds:ffi` native dart:ffi runtime). Do not edit.
// ignore_for_file: type=lint

import 'dart:ffi' as \$ffi;

typedef _NativeD1 = \$ffi.Double Function(\$ffi.Double);
typedef _DartD1 = double Function(double);
typedef _NativeD2 = \$ffi.Double Function(\$ffi.Double, \$ffi.Double);
typedef _DartD2 = double Function(double, double);
typedef _NativeI1 = \$ffi.Int32 Function(\$ffi.Int32);
typedef _DartI1 = int Function(int);
typedef _NativeI2 = \$ffi.Int32 Function(\$ffi.Int32, \$ffi.Int32);
typedef _DartI2 = int Function(int, int);

final class _QudsFfiHandle {
  _QudsFfiHandle(this.path, this.library);
  final String path;
  final \$ffi.DynamicLibrary library;
  bool isClosed = false;
  final Map<String, _DartD1> d1 = {};
  final Map<String, _DartD2> d2 = {};
  final Map<String, _DartI1> i1 = {};
  final Map<String, _DartI2> i2 = {};
}

final Map<int, _QudsFfiHandle> _handles = {};
int _nextHandleId = 1;

_QudsFfiHandle _resolve(int handle) {
  final entry = _handles[handle];
  if (entry == null || entry.isClosed) {
    throw StateError('Invalid or closed FFI library handle `\$handle`.');
  }
  return entry;
}

bool isSupported() => true;

int open(String path) {
  final lib = path == 'process'
      ? \$ffi.DynamicLibrary.process()
      : \$ffi.DynamicLibrary.open(path);
  final id = _nextHandleId++;
  _handles[id] = _QudsFfiHandle(path, lib);
  return id;
}

double callDouble1(int handle, String symbol, double x) {
  final h = _resolve(handle);
  final fn = h.d1.putIfAbsent(
    symbol,
    () => h.library.lookupFunction<_NativeD1, _DartD1>(symbol),
  );
  return fn(x);
}

double callDouble2(int handle, String symbol, double x, double y) {
  final h = _resolve(handle);
  final fn = h.d2.putIfAbsent(
    symbol,
    () => h.library.lookupFunction<_NativeD2, _DartD2>(symbol),
  );
  return fn(x, y);
}

int callInt1(int handle, String symbol, int x) {
  final h = _resolve(handle);
  final fn = h.i1.putIfAbsent(
    symbol,
    () => h.library.lookupFunction<_NativeI1, _DartI1>(symbol),
  );
  return fn(x);
}

int callInt2(int handle, String symbol, int x, int y) {
  final h = _resolve(handle);
  final fn = h.i2.putIfAbsent(
    symbol,
    () => h.library.lookupFunction<_NativeI2, _DartI2>(symbol),
  );
  return fn(x, y);
}

void close(int handle) {
  final h = _handles.remove(handle);
  if (h != null) {
    h.isClosed = true;
    h.d1.clear();
    h.d2.clear();
    h.i1.clear();
    h.i2.clear();
  }
}
''';
}

List<SdkBundle> _sdkBundles(SemanticModel semantics) {
  final bundles = <SdkBundle>[];
  final seen = <String>{};
  final uris = <String>{
    for (final node in semantics.imports)
      if (emitsSdkImport(node, semantics)) node.uri,
    // A converter or type reached through a local export still needs its SDK
    // artifact even when the caller has no direct `use quds:...` directive.
    ...semantics.usedSdk,
  };
  for (final uri in uris) {
    final name = sdkLibraryName(uri);
    if (name == null || !seen.add(name)) continue;
    final dart = _sdkDart(name,
        targetPlatform: semantics.targetPlatform, flutter: semantics.flutter);
    if (dart == null) continue;
    bundles.add(SdkBundle(sdkDartFileName(name), dart));
  }
  return bundles;
}

Iterable<Statement> _activeStatements(
    List<Statement> statements, Analyzer selector) sync* {
  for (final statement in statements) {
    if (statement is WhenStatement) {
      if (selector.compileTimeCondition(statement.condition) == true) {
        yield* _activeStatements(statement.body, selector);
      }
    } else if (statement is ImportDeclaration &&
        statement.condition != null &&
        selector.compileTimeCondition(statement.condition!) == false) {
      continue;
    } else {
      yield statement;
    }
  }
}

void _loadSdkImports(
    Program program, Map<String, Program> libraries, Analyzer selector) {
  for (final statement in _activeStatements(program.statements, selector)) {
    if (statement is! ImportDeclaration) continue;
    final name = sdkLibraryName(statement.uri);
    if (name == null || libraries.containsKey(statement.uri)) continue;
    // Sections select names from one library; they must share declaration
    // identity with each other and with an import of the whole SDK library.
    final target = libraryTarget(statement.uri);
    final cached = libraries[target];
    if (cached != null) {
      libraries[statement.uri] = cached;
      continue;
    }
    final source = readSdk(name);
    if (source == null) continue;
    final path = sdkPath(name) ?? target;
    final parsed = Parser(Lexer().tokenize(source, file: path)).parse();
    final loaded = expandMacros(parsed);
    libraries[target] = loaded;
    libraries[statement.uri] = loaded;
    _loadSdkImports(loaded, libraries, selector);
  }
  if (_usesExactNumericLiterals(program) &&
      !libraries.containsKey('quds:math::exact::decimal')) {
    const uri = 'quds:math::exact::decimal';
    const target = 'quds:math';
    final cached = libraries[target];
    if (cached != null) {
      libraries[uri] = cached;
    } else {
      final source = readSdk('math');
      if (source != null) {
        final path = sdkPath('math') ?? target;
        final parsed = Parser(Lexer().tokenize(source, file: path)).parse();
        final loaded = expandMacros(parsed);
        libraries[target] = loaded;
        libraries[uri] = loaded;
        _loadSdkImports(loaded, libraries, selector);
      }
    }
  }
}

bool _usesExactNumericLiterals(Program program) {
  var found = false;
  walkAst(program, (node) {
    if (node is RadixLiteral || node is DecimalLiteral) {
      found = true;
    }
  });
  return found;
}

/// Parse and analyze [source]. Every recorded parse error is returned. A
/// later failure is that one error. A successful program returns its warnings.
List<CompilerException> diagnose(String source,
    {String file = '<input>',
    bool emitDart = true,
    String? targetPlatform,
    bool flutter = false}) {
  Parser? parser;
  try {
    parser = Parser(Lexer().tokenize(source, file: file));
    parser.parse();
  } on CompilerException catch (error) {
    if (parser != null && parser.errors.isNotEmpty) {
      return List<CompilerException>.of(parser.errors);
    }
    return [error];
  }
  try {
    return List<CompilerException>.of(compile(source,
            file: file,
            emitDart: emitDart,
            targetPlatform: targetPlatform,
            flutter: flutter)
        .semantics
        .warnings);
  } on CompilerException catch (error) {
    return [error];
  }
}

List<GeneratedModel> _generatedModels(Program program, String file) {
  final names = <String>{
    for (final statement in program.statements)
      if (statement is ClassDeclaration) statement.name,
  };
  final files = <String>{};
  final models = <GeneratedModel>[];
  for (final statement in program.statements) {
    if (statement is! ClassDeclaration) continue;
    final notes = statement.annotations
        .where((note) => note.name == 'GenerateModel')
        .toList();
    if (notes.isEmpty) continue;
    if (notes.any((note) => note.arguments.isNotEmpty)) {
      throw CompilerException(
          'E500', 'GenerateModel takes no arguments', notes.first.span);
    }
    final name = '${statement.name}Model';
    final fileName = '${_snake(name)}.quds';
    if (names.contains(name) || !files.add(fileName)) {
      throw CompilerException(
          'E904', 'Generator collision: $name', statement.span);
    }
    names.add(name);
    final fields = statement.fields.where((item) => !item.isStatic).toList();
    final buffer = StringBuffer()
      ..writeln('# Generated from ${statement.name}. Do not edit.')
      ..writeln('value class $name:');
    final mappings = <(int, SourceSpan)>[
      (1, statement.span),
      (2, statement.span),
    ];
    if (fields.isEmpty) {
      buffer.writeln('  marker: int = 1');
      mappings.add((3, statement.span));
    } else {
      for (var i = 0; i < fields.length; i++) {
        buffer.writeln('  ${fields[i].name}: ${fields[i].type}');
        mappings.add((i + 3, fields[i].span));
      }
    }
    models.add(GeneratedModel(fileName, buffer.toString(),
        encodeSourceMap(fileName, file, mappings)));
  }
  return models;
}

String _snake(String name) {
  final buffer = StringBuffer();
  for (var i = 0; i < name.length; i++) {
    final char = name[i];
    final upper = char.toUpperCase() == char && char.toLowerCase() != char;
    if (i > 0 && upper) buffer.write('_');
    buffer.write(char.toLowerCase());
  }
  return buffer.toString();
}

void _loadLibraries(Program program, String from,
    Map<String, Program> libraries, Analyzer selector,
    {String? configOrigin}) {
  for (final statement in _activeStatements(program.statements, selector)) {
    final uri = switch (statement) {
      ImportDeclaration()
          when libraryTarget(statement.uri).endsWith('.quds') ||
              statement.uri.startsWith('package:') ||
              statement.uri.startsWith('generated:') =>
        statement.uri,
      PartDirective() when statement.uri.endsWith('.quds') => statement.uri,
      _ => null,
    };
    if (uri == null) continue;
    final path = resolveLibraryPath(from, uri, packageConfigFrom: configOrigin);
    if (path == null || libraries.containsKey(path)) continue;
    final file = File(path);
    if (!file.existsSync()) continue;
    final parsed =
        Parser(Lexer().tokenize(file.readAsStringSync(), file: path)).parse();
    final loaded = expandMacros(parsed);
    libraries[path] = loaded;
    _loadSdkImports(loaded, libraries, selector);
    _loadLibraries(loaded, path, libraries, selector,
        configOrigin: configOrigin);
  }
}

/// A comment does not select a version. Only `language:` in `quds.yaml`
/// beside the source does, and a value other than 1.2 is E901.
void _checkLanguage(String file) {
  final yaml = File('${File(file).parent.path}/quds.yaml');
  if (!yaml.existsSync()) return;
  final match = RegExp(r'^[ \t]*language:[ \t]*"?([^"\s#]+)"?', multiLine: true)
      .firstMatch(yaml.readAsStringSync());
  if (match == null || match.group(1) == '1.2') return;
  throw CompilerException(
      'E901',
      'The declared language version is not supported',
      SourceSpan(1, 1, 0, file: file));
}
