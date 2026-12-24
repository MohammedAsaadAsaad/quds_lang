part of '../semantics.dart';

mixin _ImportInteropAnalyzer on _AnalyzerBase {
  bool _isLocalDart(ImportDeclaration node) =>
      node.uri.endsWith('.dart') && !Uri.parse(node.uri).hasScheme;

  DartSurface? _localDartSurface(ImportDeclaration node) {
    final source = node.span.file == '<input>' ? _file : node.span.file;
    if (source == '<input>') return null;
    return readDartFile(
        File(File(source).absolute.uri.resolve(node.uri).toFilePath()));
  }

  void _bindDart(ImportDeclaration node) {
    DartSurface? surface;
    try {
      surface = readDartLibrary(node.uri);
    } catch (_) {
      surface = null;
    }
    if (surface == null) return;
    _bindSurface(node, surface);
  }

  DartSurface _nativeSurface(String uri, DartSurface surface) {
    if (!uri.startsWith('dart:')) {
      if (_typedSurface == null) {
        final typed = readDartLibrary('dart:typed_data');
        if (typed != null) _nativeSurface('dart:typed_data', typed);
      }
      final cacheKey =
          '${identityHashCode(surface)}|$uri|${_packageConfigFrom ?? _file}';
      final hit = _nativeSurfaceCache[cacheKey];
      if (hit != null && identical(hit.source, surface)) {
        model.backendTypes.addAll(hit.backendTypes);
        model.backendTypeImports.addAll(hit.backendTypeImports);
        model.internalTypes.addAll(hit.internalTypes);
        model.dartShapes.addAll(hit.dartShapes);
        return hit.mapped;
      }
      final names = <String, String>{};
      final localBackendTypes = <String, String>{};
      final localBackendImports = <String, String>{};
      final localInternalTypes = <String, Symbol>{};
      final localDartShapes = <String, DartShape>{};
      List<(String name, String rawDir, String canonDir)>? resolvedLibs;
      List<(String name, String rawDir, String canonDir)> getResolvedLibs() {
        if (resolvedLibs != null) return resolvedLibs!;
        final seenLibs = <String>{};
        final list = <(String, String, String)>[];
        for (final source in [
          if (_packageConfigFrom != null) _packageConfigFrom,
          _file,
        ]) {
          for (final library in packageLibraries(source)) {
            if (!seenLibs.add('${library.name}:${library.libDirectory}')) {
              continue;
            }
            final dir = Directory(library.libDirectory);
            final rawDir = dir.absolute.uri.normalizePath().toString();
            final canonDir = dir.existsSync()
                ? Directory(dir.resolveSymbolicLinksSync())
                    .absolute
                    .uri
                    .normalizePath()
                    .toString()
                : rawDir;
            list.add((library.name, rawDir, canonDir));
          }
        }
        return resolvedLibs = list;
      }

      final fileIdentityCache =
          <String, (Uri origin, String digest, String prefix)>{};
      final declaredUriCache = <String, String>{};
      for (final name in surface.types.keys) {
        final top = surface.names[name];
        if (top == null || top.file.isEmpty) continue;
        final cachedFile = fileIdentityCache.putIfAbsent(top.file, () {
          final origin = File(top.file).absolute.uri.normalizePath();
          final package = packageRoot(top.file);
          final packageUri = package == null
              ? null
              : Directory(package.directory).absolute.uri;
          final identity = packageUri != null &&
                  origin.toString().startsWith(packageUri.toString())
              ? '${package!.name}:${origin.toString().substring(packageUri.toString().length)}'
              : origin.toString();
          final digest = sha256Hex(utf8.encode(identity)).substring(0, 12);
          return (origin, digest, '_qNative$digest');
        });
        final origin = cachedFile.$1;
        if (_typedTypeNames.containsKey(name) &&
            origin.path.contains('/typed_data/')) {
          names[name] = _typedTypeNames[name]!;
          continue;
        }
        final digest = cachedFile.$2;
        final prefix = cachedFile.$3;
        final key = '@dart.native.$digest.$name';
        names[name] = key;
        localBackendTypes[key] = '$prefix.$name';
        final declaredLibrary =
            surface.declarationLibraries[origin.toFilePath()] ?? top.file;
        final importUri = declaredUriCache.putIfAbsent(declaredLibrary, () {
          final importFile = File(declaredLibrary).absolute.uri.normalizePath();
          final importFileStr = importFile.toString();
          var resolved =
              surface.libraryUris[importFile.toFilePath()] ?? importFileStr;
          if (!resolved.startsWith('dart:') &&
              !resolved.startsWith('package:')) {
            final libs = getResolvedLibs();
            String? canonicalImportUri;
            for (final (libName, rawDir, canonDir) in libs) {
              if (importFileStr.startsWith(rawDir)) {
                resolved =
                    'package:$libName/${importFileStr.substring(rawDir.length)}';
                break;
              }
              canonicalImportUri ??= File(declaredLibrary).existsSync()
                  ? File(File(declaredLibrary).resolveSymbolicLinksSync())
                      .absolute
                      .uri
                      .normalizePath()
                      .toString()
                  : importFileStr;
              if (canonicalImportUri.startsWith(canonDir)) {
                resolved =
                    'package:$libName/${canonicalImportUri.substring(canonDir.length)}';
                break;
              }
            }
            if (!resolved.startsWith('package:')) {
              final owner = packageRoot(declaredLibrary);
              if (owner != null) {
                final libStr = Directory('${owner.directory}/lib')
                    .absolute
                    .uri
                    .normalizePath()
                    .toString();
                if (importFileStr.startsWith(libStr)) {
                  resolved =
                      'package:${owner.name}/${importFileStr.substring(libStr.length)}';
                }
              }
            }
          }
          return resolved;
        });
        localBackendImports[prefix] = importUri;
        localInternalTypes[key] =
            Symbol(key, '$prefix.$name', key, external: true);
      }
      final wordRe = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
      String canonical(String source) => source.replaceAllMapped(
          wordRe, (m) => names[m[0]] ?? _typedTypeNames[m[0]] ?? m[0]!);
      final mapped = mapDartSurfaceTypes(surface, canonical);
      for (final name in names.keys) {
        localDartShapes[names[name]!] = mapped.types[name]!;
      }
      model.backendTypes.addAll(localBackendTypes);
      model.backendTypeImports.addAll(localBackendImports);
      model.internalTypes.addAll(localInternalTypes);
      model.dartShapes.addAll(localDartShapes);
      if (_nativeSurfaceCache.length > 64) {
        _nativeSurfaceCache.clear();
      }
      _nativeSurfaceCache[cacheKey] = _NativeSurfaceMemo(
        surface,
        mapped,
        localBackendTypes,
        localBackendImports,
        localInternalTypes,
        localDartShapes,
      );
      return mapped;
    }
    if (uri != 'dart:typed_data') return surface;
    final cached = _typedSurface;
    if (cached != null) return cached;
    const prefix = '_qNativeTyped';
    model.backendTypeImports[prefix] = uri;
    for (final entry in surface.types.entries) {
      final key = '@dart.typed.${entry.key}';
      _typedTypeNames[entry.key] = key;
      model.backendTypes[key] = '$prefix.${entry.key}';
      model.internalTypes[key] =
          Symbol(key, '$prefix.${entry.key}', key, external: true);
    }
    String canonical(String source) {
      var mapped = source;
      for (final entry in _typedTypeNames.entries) {
        mapped = mapped.replaceAll(
            RegExp('(?<![\\w.])${RegExp.escape(entry.key)}\\b'), entry.value);
      }
      return mapped;
    }

    final mapped = mapDartSurfaceTypes(surface, canonical);
    for (final entry in mapped.types.entries) {
      model.dartShapes[_typedTypeNames[entry.key]!] = entry.value;
    }
    _typedSurface = mapped;
    return mapped;
  }

  void _bindNativeAlias(String name, DartTop top, String? prefix) {
    if (!top.isType || !top.type.startsWith('@dart.')) return;
    model.aliases[prefix == null ? name : '$prefix.$name'] = top.type;
  }

  void _bindSurface(ImportDeclaration node, DartSurface surface) {
    surface = _nativeSurface(node.uri, surface);

    model.dartShapes.addAll(surface.types);
    if (node.show.isNotEmpty) {
      for (final name in node.show) {
        if (!surface.names.containsKey(name) &&
            !surface.aliases.containsKey(name)) {
          error('E200', 'Name $name is not defined', node);
        }
      }
    }
    if (node.uri == 'dart:core' &&
        node.prefix == null &&
        node.hide.isNotEmpty) {
      for (final name in node.hide) {
        _core.symbols.remove(name);
      }
    }
    final selected = node.show.isNotEmpty
        ? node.show
        : surface.names.keys.where((name) => !node.hide.contains(name));
    final target =
        node.prefix == null ? _global.symbols : _space(node.prefix!, node);
    for (final name in selected) {
      if (node.prefix == null && target.containsKey(name)) continue;
      final top = surface.names[name];
      if (top == null) continue;
      _bindNativeAlias(name, top, node.prefix);
      target[name] = symbolForDart(top, surface.types[name]);
    }
    final selectedAliases = node.show.isNotEmpty
        ? node.show.where(surface.aliases.containsKey)
        : surface.aliases.keys.where((name) => !node.hide.contains(name));
    for (final name in selectedAliases) {
      final def = surface.aliases[name];
      if (def == null) continue;
      final key = node.prefix == null ? name : '${node.prefix}.$name';
      if (def.$1.isEmpty) {
        model.aliases.putIfAbsent(key, () => def.$2);
      } else {
        model.genericAliases.putIfAbsent(key, () => def);
      }
    }
  }

  Map<String, Symbol> _space(String prefix, Node node) {
    final existing = _global.symbols[prefix];
    if (existing?.namespace != null) return existing!.namespace!;
    if (existing != null) fail('Duplicate name: $prefix', node);
    final space = <String, Symbol>{};
    _global.symbols[prefix] =
        Symbol(prefix, prefix, 'prefix', namespace: space);
    return space;
  }

  void _checkInternalLibraryAccess(
      String from, String targetPath, ImportDeclaration node) {
    final owner = externalInternalPackageOwner(from, targetPath);
    if (owner == null) return;
    final verb = node.export ? 'export' : 'import';
    error(
      'E208',
      'Cannot $verb internal library ${node.uri} from outside package $owner',
      node,
    );
  }

  void _bindPackage(ImportDeclaration node) {
    if (_file == '<input>') {
      if (node.uri.startsWith('generated:')) {
        fail('Unknown import: ${node.uri}', node);
      }
      return;
    }
    final path = resolveLibraryPath(_file, node.uri,
        packageConfigFrom: _packageConfigFrom);
    if (path == null) {
      if (node.uri.startsWith('package:') && packageRoot(_file) == null) return;
      fail('Unknown import: ${node.uri}', node);
    }
    final imported = _libraries[path];
    final dartUri = dartLibraryUri(_file, node.uri);
    if (imported == null) {
      if (node.uri.startsWith('package:') &&
          librarySection(node.uri) == null &&
          dartUri != null) {
        final dartFile = packageDartFile(_file, dartUri,
            packageConfigFrom: _packageConfigFrom);
        if (dartFile != null) {
          model.resolvedImports[node] = dartUri;
          _bindExternalDartPackage(node, dartUri);
          return;
        }
      }
      fail('Unknown import: ${node.uri}', node);
    }
    _checkInternalLibraryAccess(_file, path, node);
    model.importSynthetics[node] = _librarySynthetics(path);
    if (dartUri != null) model.resolvedImports[node] = dartUri;
    if (path == _file) return;
    final filtered = _filteredImport(node, imported, path);
    if (filtered.empty) return;
    if (node.export) {
      _importLibrary(imported, path,
          filter: filtered.filter ?? node, bind: false);
      return;
    }
    _importLibrary(imported, path,
        filter: filtered.filter, qualify: node.prefix);
  }

  Set<String> _librarySynthetics(String path, [Set<String>? visiting]) {
    final seen = visiting ?? <String>{};
    if (!seen.add(path)) return const {};
    final program = _libraries[path];
    if (program == null) return const {};
    final out = <String>{};
    void checkType(String? type) {
      if (type == null || type.isEmpty) return;
      if (type.contains('Optional')) {
        out.add('Optional');
        out.add('missing');
      }
      if (type.contains('readonly ')) {
        out.add(r'$qudsKnownGuards');
      }
    }

    void inspect(Node node) {
      switch (node) {
        case ClassDeclaration():
          if (node.kind != 'enum' && node.kind != 'extensionType') {
            out.add(r'$qudsKnownGuards');
          }
          if (node.kind == 'value' || node.kind == 'sealedType') {
            out.add('Optional');
            out.add('missing');
          }
          if (node.modifiers.contains('readonly')) {
            out.add(r'$qudsKnownGuards');
          }
          for (final field in node.fields) {
            checkType(field.type);
            if (!field.isStatic &&
                field.initializer != null &&
                field.initializer is! Literal) {
              out.add('Optional');
              out.add('missing');
            }
          }
          for (final prop in node.properties) {
            checkType(prop.type);
          }
          for (final ctor in node.constructors) {
            for (final p in ctor.parameters) {
              checkType(p.type);
              if (p.defaultValue != null && p.defaultValue is! Literal) {
                out.add('Optional');
                out.add('missing');
              }
            }
          }
          for (final method in node.methods) {
            if (method.readonlyMethod) out.add(r'$qudsKnownGuards');
            checkType(method.returnType);
            for (final p in method.parameters) {
              checkType(p.type);
              if (p.defaultValue != null && p.defaultValue is! Literal) {
                out.add('Optional');
                out.add('missing');
              }
            }
          }
        case FunctionDeclaration():
          if (node.readonlyMethod) out.add(r'$qudsKnownGuards');
          checkType(node.returnType);
          for (final p in node.parameters) {
            checkType(p.type);
            if (p.defaultValue != null && p.defaultValue is! Literal) {
              out.add('Optional');
              out.add('missing');
            }
          }
        case Binding():
          checkType(node.type);
        case AliasDeclaration():
          checkType(node.target);
        case Identifier():
          if (node.name == 'missing' || node.name == 'Optional') {
            out.add('Optional');
            out.add('missing');
          }
        case ImportDeclaration():
          if (node.export && !node.uri.startsWith('dart:')) {
            final target = _resolveLibrary(path, node.uri);
            out.addAll(_librarySynthetics(target, seen));
          }
        case PartDirective():
          if (!node.of) {
            final target = _resolveLibrary(path, node.uri);
            out.addAll(_librarySynthetics(target, seen));
          }
        default:
          break;
      }
    }

    for (final stmt in program.statements) {
      walkAst(stmt, inspect);
    }
    return out;
  }

  String _resolveLibrary(String from, String uri) {
    if (uri.startsWith('quds:') || uri.startsWith('dart:')) return uri;
    final resolved =
        resolveLibraryPath(from, uri, packageConfigFrom: _packageConfigFrom);
    if (resolved != null) return resolved;
    if (from.startsWith('quds:') || from == '<input>') return uri;
    final target = Uri.file(from).resolve(uri);
    if (target.scheme != 'file' && target.scheme.isNotEmpty) return uri;
    return target.toFilePath();
  }

  /// A section import keeps that section and every section under it.
  ///
  /// [home] is the library key stored on the imported symbols.
  _FilteredImport _filteredImport(
      ImportDeclaration node, Program imported, String home) {
    final section = librarySection(node.uri);
    if (section == null) {
      return _FilteredImport(
          node.show.isEmpty && node.hide.isEmpty ? null : node, false);
    }
    if (!librarySectionPattern.hasMatch(section)) {
      fail('Unknown import: ${node.uri}', node);
    }
    final selected = _namesInSection(imported, section);
    if (selected == null) fail('Unknown import: ${node.uri}', node);
    final visible = <String>[
      ...selected.$1,
      for (final name in selected.$2)
        if (!selected.$1.contains(name)) name,
    ];
    for (final name in node.show) {
      if (!visible.contains(name)) {
        error('E200', 'Name $name is not defined', node);
      }
    }
    final shown = node.show.isNotEmpty
        ? [
            for (final name in node.show)
              if (visible.contains(name)) name,
          ]
        : [
            for (final name in visible)
              if (!node.hide.contains(name)) name,
          ];
    model.sectionImports[node] = shown;
    model.importHomes[node] = home;
    if (shown.isEmpty) return const _FilteredImport(null, true);
    return _FilteredImport(
        ImportDeclaration(node.uri, node.prefix, node.span,
            export: node.export, show: shown),
        false);
  }

  bool _keeps(String name, ImportDeclaration? filter) {
    if (filter == null) return true;
    if (filter.show.isNotEmpty && !filter.show.contains(name)) return false;
    return !filter.hide.contains(name);
  }

  bool _importable(String name, String home) =>
      name == 'main' ? false : !name.startsWith('_') || home == library;

  ImportDeclaration _restrict(
      ImportDeclaration? outer, ImportDeclaration export) {
    if (outer == null || (outer.show.isEmpty && outer.hide.isEmpty)) {
      return export;
    }
    if (outer.show.isNotEmpty) {
      final names = [
        for (final name in outer.show)
          if ((export.show.isEmpty || export.show.contains(name)) &&
              !export.hide.contains(name))
            name,
      ];
      return ImportDeclaration(export.uri, export.prefix, export.span,
          export: true, show: names);
    }
    if (export.show.isNotEmpty) {
      final names = [
        for (final name in export.show)
          if (!outer.hide.contains(name) && !export.hide.contains(name)) name,
      ];
      return ImportDeclaration(export.uri, export.prefix, export.span,
          export: true, show: names);
    }
    return ImportDeclaration(export.uri, export.prefix, export.span,
        export: true, hide: [...outer.hide, ...export.hide]);
  }

  Set<String> _publicNames(Program program, String path, Set<String> seen) {
    if (!seen.add(path)) return {};
    final names = <String>{};
    for (final statement in program.statements) {
      switch (statement) {
        case ClassDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case FunctionDeclaration()
            when statement.name != 'main' && !statement.name.startsWith('_'):
          names.add(statement.name);
        case AliasDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case UnitDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case BijectionDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case FlagsDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case LiteralUnionDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case ExtensionDeclaration()
            when statement.name != null && !statement.name!.startsWith('_'):
          names.add(statement.name!);
        case ImportDeclaration() when statement.export:
          final dartNames = _exportedDartNames(statement);
          if (statement.uri.startsWith('dart:')) {
            names.addAll(dartNames);
            break;
          }
          final exportedPath = _resolveLibrary(path, statement.uri);
          final exported = _libraries[exportedPath];
          if (exported == null) {
            fail('Unknown import: ${statement.uri}', statement);
          }
          names.addAll(_publicNames(exported, exportedPath, seen)
              .where((name) => _keeps(name, statement)));
        case PartDirective() when !statement.of:
          final partPath = _resolveLibrary(path, statement.uri);
          final part = _libraries[partPath];
          if (part != null) names.addAll(_publicNames(part, partPath, seen));
        default:
          break;
      }
    }
    return names;
  }

  Set<String> _internalNames(Program program, String path, Set<String> seen) {
    if (!seen.add(path)) return {};
    final names = <String>{};
    for (final statement in program.statements) {
      switch (statement) {
        case ClassDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case FunctionDeclaration()
            when statement.visibility == 'internal' &&
                statement.name != 'main' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case AliasDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case UnitDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case BijectionDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case FlagsDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case LiteralUnionDeclaration()
            when statement.visibility == 'internal' &&
                !statement.name.startsWith('_'):
          names.add(statement.name);
        case ExtensionDeclaration()
            when statement.visibility == 'internal' &&
                statement.name != null &&
                !statement.name!.startsWith('_'):
          names.add(statement.name!);
        case ImportDeclaration()
            when statement.export && !statement.uri.startsWith('dart:'):
          final exportedPath = _resolveLibrary(path, statement.uri);
          final exported = _libraries[exportedPath];
          if (exported != null) {
            names.addAll(_internalNames(exported, exportedPath, seen)
                .where((name) => _keeps(name, statement)));
          }
        case PartDirective() when !statement.of:
          final partPath = _resolveLibrary(path, statement.uri);
          final part = _libraries[partPath];
          if (part != null) names.addAll(_internalNames(part, partPath, seen));
        default:
          break;
      }
    }
    return names;
  }

  void _recordBlockedInternal(String name, String? qualify) {
    if (qualify == null) {
      _blockedInternalNames.add(name);
    } else {
      _blockedInternalByPrefix.putIfAbsent(qualify, () => <String>{}).add(name);
    }
  }

  void _importLibrary(Program imported, String path,
      {Set<String>? seen,
      ImportDeclaration? filter,
      String? qualify,
      String? privacy,
      bool bind = true,
      bool check = true}) {
    final visited = seen ?? <String>{};
    if (!visited.add(path)) return;
    final home = privacy ?? path;
    final inSamePackage = samePackage(_file, home);
    if (check && filter != null && filter.show.isNotEmpty) {
      final available = _publicNames(imported, path, {});
      final internals =
          inSamePackage ? const <String>{} : _internalNames(imported, path, {});
      for (final name in filter.show) {
        if (internals.contains(name)) {
          error(
            'E209',
            'An internal name $name is used outside its package',
            filter,
          );
        }
        if (!available.contains(name)) {
          error('E200', 'Name $name is not defined', filter);
        }
      }
    }
    if (!bind) return;
    for (final statement in imported.statements) {
      switch (statement) {
        case ClassDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          _importClass(statement, home: home, qualify: qualify);
        case FunctionDeclaration() when statement.conversionKind.isNotEmpty:
          if (statement.visibility == 'internal' && !inSamePackage) break;
          if (_keeps(statement.conversionOwner.split('<').first, filter)) {
            _conversionDefinitions[statement] = home;
            _importFunction(statement, library: home);
          }
        case FunctionDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          _importFunction(statement, qualify: qualify, library: home);
        case AliasDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          _importAlias(statement, home: home, qualify: qualify);
        case UnitDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          if (!model.units.containsKey(statement.name)) {
            registerUnit(statement);
          }
          _specialTypeLibrary[statement.name] = home;
        case BijectionDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          if (!model.bijections.containsKey(statement.name)) {
            registerBijection(statement);
          }
          _specialTypeLibrary[statement.name] = home;
        case FlagsDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          if (!model.flags.containsKey(statement.name)) {
            registerFlags(statement);
          }
          _specialTypeLibrary[statement.name] = home;
        case LiteralUnionDeclaration()
            when _importable(statement.name, home) &&
                _keeps(statement.name, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name, qualify);
            break;
          }
          if (!model.literalUnions.containsKey(statement.name)) {
            registerLiteralUnion(statement);
          }
          _specialTypeLibrary[statement.name] = home;
        case ExtensionDeclaration()
            when statement.name != null &&
                _importable(statement.name!, home) &&
                _keeps(statement.name!, filter):
          if (statement.visibility == 'internal' && !inSamePackage) {
            _recordBlockedInternal(statement.name!, qualify);
            break;
          }
          _importExtension(statement, home: home, qualify: qualify);
        case ImportDeclaration() when statement.export:
          if (statement.uri.startsWith('dart:')) {
            _importDartExport(statement,
                home: home, filter: filter, qualify: qualify);
            break;
          }
          final exportedPath = _resolveLibrary(path, statement.uri);
          final exported = _libraries[exportedPath];
          if (exported == null) {
            fail('Unknown import: ${statement.uri}', statement);
          }
          _checkInternalLibraryAccess(path, exportedPath, statement);
          final restricted = _restrict(filter, statement);
          if (((filter?.show.isNotEmpty ?? false) ||
                  statement.show.isNotEmpty) &&
              restricted.show.isEmpty) {
            break;
          }
          _importLibrary(exported, exportedPath,
              seen: visited,
              filter: restricted,
              qualify: qualify,
              check: false);
        case PartDirective() when !statement.of:
          final partPath = _resolveLibrary(path, statement.uri);
          if (partPath == _file) break;
          final part = _libraries[partPath];
          if (part == null) break;
          _importLibrary(part, partPath,
              seen: visited,
              filter: filter,
              qualify: qualify,
              privacy: home,
              check: false);
        default:
          break;
      }
    }
  }

  void _importClass(ClassDeclaration statement,
      {required String home, String? qualify}) {
    final key = qualify == null ? statement.name : '$qualify.${statement.name}';
    final existing = qualify == null
        ? _global.symbols[statement.name]
        : _space(qualify, statement)[statement.name];
    if (existing?.classDeclaration == statement) {
      model.libraryOf[statement] = home;
      return;
    }
    if (existing != null) {
      error('E204', 'Two imports define ${statement.name}', statement);
    }
    // Validate the imported class's fields and methods in its own library,
    // where sibling types remain visible even if a section/show hides them.
    final saved = _scope;
    final savedAliasShadows = {...model.activeAliasShadows};
    _scope = _libraryScope(home);
    model.activeAliasShadows.addAll(_scope.symbols.keys);
    try {
      registerClass(statement, library: home, scopeName: key);
    } finally {
      _scope = saved;
      model.activeAliasShadows
        ..clear()
        ..addAll(savedAliasShadows);
    }
    if (qualify != null) {
      _space(qualify, statement)[statement.name] = _global.symbols[key]!;
    }
  }

  void _importAlias(AliasDeclaration statement,
      {required String home, String? qualify}) {
    final key = qualify == null ? statement.name : '$qualify.${statement.name}';
    if (model.sdkAliases[key] == home) return;
    if (model.aliases.containsKey(key) ||
        (qualify == null && _global.symbols.containsKey(statement.name))) {
      error('E204', 'Two imports define ${statement.name}', statement);
    }
    _libraryScope(home);
    model.aliases[key] = _libraryType(statement.target, home);
    model.sdkAliases[key] = home;
  }

  void _importExtension(ExtensionDeclaration statement,
      {required String home, String? qualify}) {
    if (model.extensions.contains(statement)) return;
    if (qualify != null &&
        !(statement.name?.startsWith(r'$QudsAugment') ?? false)) {
      return;
    }
    final saved = _scope;
    final savedAliasShadows = {...model.activeAliasShadows};
    _scope = _libraryScope(home);
    model.activeAliasShadows.addAll(_scope.symbols.keys);
    try {
      registerExtension(statement, library: home);
    } finally {
      _scope = saved;
      model.activeAliasShadows
        ..clear()
        ..addAll(savedAliasShadows);
    }
  }

  void _importFunction(FunctionDeclaration statement,
      {String? qualify, String library = '', Map<String, Symbol>? target}) {
    final existing = target != null
        ? target[statement.name]
        : qualify == null
            ? _global.symbols[statement.name]
            : _space(qualify, statement)[statement.name];
    if (existing?.function == statement) return;
    final type = statement.returnType ??
        (statement.expressionBody != null
            ? '<infer>'
            : statement.isAsync
                ? 'Future<void>'
                : 'void');
    final effective = statement.generator == 'sync'
        ? (statement.returnType == null
            ? '<infer>'
            : 'Iterable<${statement.returnType}>')
        : statement.generator == 'async'
            ? (statement.returnType == null
                ? '<infer>'
                : 'Stream<${statement.returnType}>')
            : statement.isAsync &&
                    statement.returnType != null &&
                    !stripReadonlyType(statement.returnType!)
                        .startsWith('Future<')
                ? 'Future<${statement.returnType}>'
                : type;
    if (existing != null &&
        existing.classDeclaration == null &&
        existing.overloads.isNotEmpty &&
        existing.overloads.every((other) => !sameSignature(other, statement))) {
      if (existing.overloads.length == 1) {
        final first = existing.overloads.single;
        final previous = model.declarations[first]!;
        model.declarations[first] = Symbol(
                first.name, _importedOverloadName(first.name, 1), previous.type,
                function: first,
                library: previous.library,
                documentation: previous.documentation)
            .withFunction(first);
      }
      final symbol = Symbol(
              statement.name,
              _importedOverloadName(
                  statement.name, existing.overloads.length + 1),
              effective,
              function: statement,
              library: library,
              documentation: statement.documentation)
          .withFunction(statement);
      model.declarations[statement] = symbol;
      existing.overloads.add(statement);
      for (final parameter in statement.parameters) {
        model.declarations[parameter] = Symbol(
            parameter.name, parameter.name, parameter.type,
            mutable: parameter.mutable);
      }
      return;
    }
    if (existing != null) {
      error('E204', 'Two imports define ${statement.name}', statement);
    }
    final symbol = Symbol(statement.name, statement.name, effective,
            function: statement,
            library: library,
            documentation: statement.documentation)
        .withFunction(statement);
    model.declarations[statement] = symbol;
    for (final parameter in statement.parameters) {
      model.declarations[parameter] = Symbol(
          parameter.name, parameter.name, parameter.type,
          mutable: parameter.mutable);
    }
    if (qualify == null) {
      (target ?? _global.symbols)[statement.name] = symbol;
      return;
    }
    _space(qualify, statement)[statement.name] = symbol;
  }

  /// Stable public name of an imported overload, in source order.
  String _importedOverloadName(String name, int index) => '$name\$$index';

  bool _deferredPrefix(String name) => model.imports
      .any((directive) => directive.deferred && directive.prefix == name);

  void _checkDeferredTypeUsage(Program program) {
    final deferredPrefixes = {
      for (final d in model.imports)
        if (d.deferred && d.prefix != null) d.prefix!,
    };
    if (deferredPrefixes.isEmpty) return;
    final pattern = RegExp(
        '\\b(${deferredPrefixes.map(RegExp.escape).join('|')})\\.[A-Za-z_]\\w*');
    void checkTypeText(String? type, Node node) {
      if (type == null || type.isEmpty) return;
      final match = pattern.firstMatch(type);
      if (match != null) {
        error(
            'E300',
            'Deferred library type ${match.group(0)} cannot be used in a type annotation or type check',
            node);
      }
    }

    walkAst(program, (node) {
      switch (node) {
        case Binding():
          checkTypeText(node.type, node);
        case Parameter():
          checkTypeText(node.type, node);
        case FunctionDeclaration():
          checkTypeText(node.returnType, node);
          for (final tp in node.typeParameters) {
            checkTypeText(tp.bound, tp);
          }
        case FieldDeclaration():
          checkTypeText(node.type, node);
        case PropertyDeclaration():
          checkTypeText(node.type, node);
        case AliasDeclaration():
          checkTypeText(node.target, node);
        case ClassDeclaration():
          checkTypeText(node.superclass, node);
          checkTypeText(node.onType, node);
          for (final m in node.mixins) {
            checkTypeText(m, node);
          }
          for (final i in node.interfaces) {
            checkTypeText(i, node);
          }
          for (final tp in node.typeParameters) {
            checkTypeText(tp.bound, tp);
          }
        case TypeTestExpression():
          checkTypeText(node.type, node);
        case TypeApplication():
          for (final arg in node.arguments) {
            checkTypeText(arg, node);
          }
        default:
          break;
      }
    });
  }

  void _bindParts(Program program) {
    if (_file == '<input>') return;
    final directives = program.statements.whereType<PartDirective>().toList();
    final parts = directives.where((item) => !item.of).toList();
    final ofs = directives.where((item) => item.of).toList();
    if (parts.isNotEmpty && ofs.isNotEmpty) return;
    if (ofs.length > 1) {
      error('E903', 'part of does not match the library', ofs[1]);
    }
    if (ofs.length == 1) _bindPartOf(ofs.single);
    for (final part in parts) {
      _bindPart(part);
    }
  }

  void _bindPart(PartDirective node) {
    final path = _resolveLibrary(_file, node.uri);
    final program = _libraries[path];
    if (program == null) fail('Unknown import: ${node.uri}', node);
    final ofs = program.statements
        .whereType<PartDirective>()
        .where((item) => item.of)
        .toList();
    final nested =
        program.statements.whereType<PartDirective>().where((item) => !item.of);
    if (nested.isNotEmpty || ofs.length != 1) {
      error('E903', 'part of does not match the library', node);
    }
    final declared = _resolveLibrary(path, ofs.single.uri);
    final currentFile = _file == '<input>' ||
            _file.startsWith('quds:') ||
            _file.startsWith('dart:')
        ? _file
        : Uri.file(_file).toFilePath();
    if (declared != currentFile) {
      error('E903', 'part of does not match the library', node);
    }
    _importLibrary(program, path, privacy: library, check: false);
  }

  void _bindPartOf(PartDirective node) {
    final parent = _resolveLibrary(_file, node.uri);
    final program = _libraries[parent];
    if (program == null) {
      error('E903', 'part of does not match the library', node);
    }
    final currentFile = _file == '<input>' ||
            _file.startsWith('quds:') ||
            _file.startsWith('dart:')
        ? _file
        : Uri.file(_file).toFilePath();
    final listed = program.statements
        .whereType<PartDirective>()
        .where((item) => !item.of)
        .any((item) => _resolveLibrary(parent, item.uri) == currentFile);
    if (!listed) {
      error('E903', 'part of does not match the library', node);
    }
    _importLibrary(program, parent, privacy: library, check: false);
    for (final sibling in program.statements
        .whereType<PartDirective>()
        .where((item) => !item.of)) {
      final path = _resolveLibrary(parent, sibling.uri);
      if (path == _file) continue;
      final part = _libraries[path];
      if (part == null) continue;
      _importLibrary(part, path, privacy: library, check: false);
    }
  }

  void _checkMember(ClassDeclaration type, String name, Node node) {
    final owner = _declarer(type, name);
    if (owner == null) return;
    final visibility = _visibility(owner, name);
    if (visibility.isEmpty) return;
    final home =
        model.libraryOf[owner] ?? _global.symbols[owner.name]?.library ?? '';
    if (home.isEmpty || home == _activeLibrary) return;
    if (visibility == 'private') {
      error('E206', 'A private name is used outside its library', node);
    }
    if (visibility == 'protected' && !_insideSubtype(owner)) {
      error('E207', 'A protected name is used outside a subtype or its library',
          node);
    }
    if (visibility == 'internal' && !samePackage(_file, home)) {
      error(
          'E209', 'An internal member $name is used outside its package', node);
    }
  }

  ClassDeclaration? _declarer(ClassDeclaration type, String name) {
    if (type.fields.any((field) => field.name == name) ||
        type.properties.any((property) => property.name == name) ||
        type.methods.any((method) => method.name == name)) {
      return type;
    }
    final parent = type.superclass == null
        ? null
        : _typeSymbol(_genericHead(_classMemberType(type.superclass!, type)))
            ?.classDeclaration;
    if (parent == null) return null;
    return _declarer(parent, name);
  }

  String _visibility(ClassDeclaration type, String name) {
    if (name.startsWith('_')) return 'private';
    for (final field in type.fields) {
      if (field.name == name) return field.visibility;
    }
    for (final property in type.properties) {
      if (property.name == name) return property.visibility;
    }
    for (final method in type.methods) {
      if (method.name == name) return method.visibility;
    }
    return '';
  }

  bool _insideSubtype(ClassDeclaration type) {
    var name = _thisType;
    while (name != null) {
      final declaration = _typeSymbol(_genericHead(name))?.classDeclaration;
      if (declaration == type || _genericHead(name) == type.name) return true;
      final parent = declaration?.superclass;
      if (parent == null || parent == name) return false;
      name = parent;
    }
    return false;
  }

  void _touch(Symbol symbol) {
    if (_suppressSdkUse) return;
    if (symbol.library.isEmpty) return;
    if (symbol.library.startsWith('quds:')) model.usedSdk.add(symbol.library);
    // A prefixed class symbol is keyed as prefix.Type, but import `show`
    // combinators name the declaration in the library, without that prefix.
    final name = symbol.classDeclaration != null && symbol.classCase == null
        ? symbol.classDeclaration!.name
        : symbol.name;
    (model.usedSdkNames[symbol.library] ??= <String>{}).add(name);
  }

  void validateType(String type, Node node, {bool allowVoid = true}) {
    if (_importedTypes.containsKey(type)) return;
    final resolved = _resolveType(type);
    if (resolved != type) {
      validateType(resolved, node, allowVoid: allowVoid);
      return;
    }
    if (type.startsWith('readonly ')) {
      validateType(type.substring(9), node, allowVoid: false);
      return;
    }
    final bareSpecial = nonNullableType(type);
    if (model.units.containsKey(bareSpecial) ||
        model.flags.containsKey(bareSpecial) ||
        model.literalUnions.containsKey(bareSpecial)) {
      final home = _specialTypeLibrary[bareSpecial];
      if (home != null && home.startsWith('quds:') && !_suppressSdkUse) {
        model.usedSdk.add(home);
        (model.usedSdkNames[home] ??= <String>{}).add(bareSpecial);
      }
      return;
    }
    if (_typeNames.contains(type) ||
        type == 'dynamic' ||
        type == 'Never' ||
        type == 'Invocation') {
      return;
    }
    if (type.contains(' & ') &&
        functionTypeParts(type) == null &&
        genericFunctionTypeParts(type) == null) {
      final parts = splitTopLevelTypeOp(type, ' & ');
      if (parts.length > 1) {
        _checkIntersection(parts, node);
        for (final part in parts) {
          validateType(part, node, allowVoid: false);
        }
        return;
      }
    }
    if (type.contains(' | ') &&
        functionTypeParts(type) == null &&
        genericFunctionTypeParts(type) == null) {
      final parts = splitTopLevelTypeOp(type, ' | ');
      if (parts.length > 1) {
        for (final part in parts) {
          validateType(part, node, allowVoid: false);
        }
        return;
      }
    }
    if (type.startsWith('(') && isNullableType(type)) {
      validateType(nonNullableType(type), node, allowVoid: false);
      return;
    }
    if (genericFunctionTypeParts(type) case final gen?) {
      final (tps, parameters, returns) = gen;
      final savedNames = Set<String>.from(_typeNames);
      for (final tp in tps) {
        _typeNames.add(tp.$1);
      }
      try {
        for (final tp in tps) {
          if (tp.$2 != null) validateType(tp.$2!, node, allowVoid: false);
        }
        validateType('($parameters) -> $returns', node, allowVoid: false);
      } finally {
        _typeNames
          ..clear()
          ..addAll(savedNames);
      }
      return;
    }
    if (functionTypeParts(type) != null) {
      final (parameters, returns) = _functionParts(type);
      if (parameters.trim().isNotEmpty) {
        final names = <String>{};
        var optionalPosition = false, namedPosition = false;
        final shapes = functionParameters(parameters);
        for (var i = 0; i < shapes.length; i++) {
          final part = shapes[i];
          if (part.name != null && !names.add(part.name!)) {
            error('E503', 'Duplicate function-type parameter: ${part.name}',
                node);
          }
          if (part.variadic) {
            validateType(part.type, node, allowVoid: false);
            continue;
          }
          if (part.named) {
            namedPosition = true;
          } else {
            if (namedPosition || optionalPosition && !part.optional) {
              error(
                  'E503',
                  'Required positional parameters must precede optional/named parameters',
                  node);
            }
            optionalPosition |= part.optional;
          }
          validateType(part.type, node, allowVoid: false);
        }
      }
      validateType(returns, node, allowVoid: true);
      return;
    }
    if ({
      'int',
      'double',
      'num',
      'bool',
      'String',
      'Null',
      'Object',
      'StackTrace',
      'ConversionError'
    }.contains(type)) {
      return;
    }
    if (allowVoid && type == 'void') return;
    if (_ffi) {
      final dot = type.indexOf('.');
      final unqualified =
          dot > 0 && _global.symbols[type.substring(0, dot)]?.type == 'prefix'
              ? type.substring(dot + 1)
              : type;
      if (_ffiNative.contains(unqualified)) return;
      if (unqualified.startsWith('Pointer<') && unqualified.endsWith('>')) {
        validateType(unqualified.substring(8, unqualified.length - 1), node,
            allowVoid: false);
        return;
      }
    }
    if (_jsInterop) {
      final dot = type.indexOf('.');
      final unqualified =
          dot > 0 && _global.symbols[type.substring(0, dot)]?.type == 'prefix'
              ? type.substring(dot + 1)
              : type;
      final head = _genericHead(unqualified);
      if (_jsInteropTypes.contains(head)) {
        if (unqualified.contains('<') && unqualified.endsWith('>')) {
          for (final arg in _splitTypes(
              unqualified.substring(head.length + 1, unqualified.length - 1))) {
            validateType(arg, node, allowVoid: false);
          }
        }
        return;
      }
    }
    if (isNullableType(type)) {
      validateType(type.substring(0, type.length - 1), node, allowVoid: false);
      return;
    }
    if (type.startsWith('Event<') && type.endsWith('>')) {
      validateType(type.substring(6, type.length - 1), node, allowVoid: true);
      return;
    }
    if (type.startsWith('List<') && type.endsWith('>')) {
      validateType(type.substring(5, type.length - 1), node, allowVoid: false);
      return;
    }
    if (type.startsWith('Set<') && type.endsWith('>')) {
      validateType(type.substring(4, type.length - 1), node, allowVoid: false);
      return;
    }
    if (type.startsWith('Map<') && type.endsWith('>')) {
      final parts = _splitTypes(type.substring(4, type.length - 1));
      if (parts.length != 2) fail('Unsupported type: $type', node);
      validateType(parts[0], node, allowVoid: false);
      validateType(parts[1], node, allowVoid: false);
      return;
    }
    if (type.startsWith('Optional<') && type.endsWith('>')) {
      if (model.hiddenTypes.contains('Optional')) {
        fail('Name Optional is not defined', node);
      }
      validateType(type.substring(9, type.length - 1), node, allowVoid: false);
      return;
    }
    if (type.startsWith('Result<') && type.endsWith('>')) {
      if (model.hiddenTypes.contains('Result')) {
        fail('Name Result is not defined', node);
      }
      final parts = _splitTypes(type.substring(7, type.length - 1));
      if (parts.length != 2) fail('Unsupported type: $type', node);
      validateType(parts[0], node, allowVoid: false);
      validateType(parts[1], node, allowVoid: false);
      return;
    }
    if (type.startsWith('Future<') && type.endsWith('>')) {
      validateType(type.substring(7, type.length - 1), node, allowVoid: true);
      return;
    }
    if (type.startsWith('Range<') && type.endsWith('>')) {
      validateType(type.substring(6, type.length - 1), node, allowVoid: false);
      return;
    }
    if (type.startsWith('QudsRegex<') && type.endsWith('>')) {
      validateType(type.substring(10, type.length - 1), node, allowVoid: false);
      return;
    }
    if ((type.startsWith('Iterable<') || type.startsWith('Stream<')) &&
        type.endsWith('>')) {
      validateType(type.substring(type.indexOf('<') + 1, type.length - 1), node,
          allowVoid: false);
      return;
    }
    if (type.startsWith('(') && type.endsWith(')')) {
      final inner = type.substring(1, type.length - 1);
      if (inner.isEmpty) return;
      for (final raw in _splitTypes(inner)) {
        final part = raw.trim();
        if (part.startsWith('{') && part.endsWith('}')) {
          final namedInner = part.substring(1, part.length - 1);
          for (final entry in _splitTypes(namedInner)) {
            final t = entry.trim();
            if (t.isEmpty) continue;
            final colon = t.indexOf(':');
            if (colon > 0) {
              validateType(t.substring(colon + 1).trim(), node,
                  allowVoid: false);
            } else {
              final space = t.lastIndexOf(' ');
              if (space > 0) {
                validateType(t.substring(0, space).trim(), node,
                    allowVoid: false);
              } else {
                validateType(t, node, allowVoid: false);
              }
            }
          }
        } else {
          validateType(part, node, allowVoid: false);
        }
      }
      return;
    }
    final named = _typeSymbol(type);
    if (named?.classDeclaration != null ||
        named?.classCase != null ||
        _pendingClasses.contains(type)) {
      if (named != null) _touch(named);
      return;
    }
    // A class brought in from dart:math or another re-exported Dart library.
    // Its symbol is external, so it has no Quds class declaration.
    if (named != null &&
        (named.nativeTop?.isType == true ||
            model.dartShapes.containsKey(type) ||
            model.dartShapes.containsKey(named.type))) {
      _touch(named);
      return;
    }
    final open = type.indexOf('<');
    if (open > 0 && type.endsWith('>')) {
      final head = type.substring(0, open);
      final symbol = _typeSymbol(head);
      final declaration = symbol?.classDeclaration;
      final native = _nativeShape(head);
      if (native != null) {
        final args = _splitTypes(type.substring(open + 1, type.length - 1));
        _checkTypeArguments(
            head,
            [
              for (final p in native.typeParameters.entries)
                TypeParameter(p.key, node.span, bound: p.value)
            ],
            args,
            node);
        if (symbol != null) _touch(symbol);
        return;
      }
      if (declaration != null) {
        _touch(symbol!);
        final args = _splitTypes(type.substring(open + 1, type.length - 1));
        _checkTypeArguments(head, declaration.typeParameters, args, node);
        return;
      }
    }
    if (_externalDart) {
      final openExternal = type.indexOf('<');
      if (openExternal > 0 && type.endsWith('>')) {
        final inner = type.substring(openExternal + 1, type.length - 1);
        if (inner.trim().isNotEmpty) {
          for (final part in _splitTypes(inner)) {
            validateType(part, node, allowVoid: false);
          }
        }
      }
      return;
    }
    fail('Unsupported type: $type', node);
  }

  bool _declaredAtTopLevel(FunctionDeclaration function) {
    bool owns(Symbol? symbol) =>
        symbol != null && symbol.overloads.contains(function);
    if (owns(_global.symbols[function.name])) return true;
    for (final symbol in _global.symbols.values) {
      final space = symbol.namespace;
      if (space != null && owns(space[function.name])) return true;
    }
    return false;
  }

  /// Scope for [home], parented at the importer's globals.
  ///
  /// Public names are already in the global scope. Private functions stay in
  /// this scope only. A `use dart:x as prefix` inside the library is bound
  /// here so bodies can write `math.log` without leaking the prefix.
  _Scope _libraryScope(String home) {
    final cached = _libraryScopes[home];
    if (cached != null) return cached;
    final scope = _Scope(_global);
    _libraryScopes[home] = scope;
    final program = _libraries[home];
    if (program == null) return scope;
    final names = <String, String>{};
    _libraryTypes[home] = names;
    final prefix = '_qImportedType${_libraryTypes.length - 1}';
    final sdk = sdkLibraryName(home);
    model.backendTypeImports[prefix] =
        sdk == null ? qudsBackendLibraryUri(_file, home) : sdkDartFileName(sdk);
    for (final declaration
        in program.statements.whereType<ClassDeclaration>()) {
      scope.symbols[declaration.name] = Symbol(
          declaration.name, declaration.name, declaration.name,
          classDeclaration: declaration, library: home);
      // Private metadata also needs a library-specific key: registering it
      // under its bare name would collide with the caller's private classes.
      final key = '@${_libraryTypes.length - 1}.${declaration.name}';
      names[declaration.name] = key;
      model.backendTypes[key] = '$prefix.${declaration.name}';
    }
    for (final alias in program.statements.whereType<AliasDeclaration>()) {
      names[alias.name] = '@${_libraryTypes.length - 1}.${alias.name}';
    }
    // Signatures and function bodies in this library keep their lexical
    // imported identities, even when the caller imports different libraries.
    for (final directive in program.statements.whereType<ImportDeclaration>()) {
      if (directive.uri.startsWith('dart:') ||
          (directive.uri.startsWith('package:') &&
              directive.uri.endsWith('.dart')) ||
          _isLocalDart(directive)) {
        continue;
      }
      final target = _resolveLibrary(home, directive.uri);
      if (!_libraries.containsKey(target) || target == home) continue;
      final targetScope = _libraryScope(target);
      for (final entry
          in (_libraryTypes[target] ?? <String, String>{}).entries.toList()) {
        if (entry.key.contains('.') ||
            entry.key.startsWith('_') ||
            !_keeps(entry.key, directive)) {
          continue;
        }
        final local = directive.prefix == null
            ? entry.key
            : '${directive.prefix}.${entry.key}';
        names.putIfAbsent(local, () => entry.value);
      }
      if (directive.prefix == null) {
        for (final entry in targetScope.symbols.entries) {
          if (entry.key.startsWith('_') || !_keeps(entry.key, directive)) {
            continue;
          }
          scope.symbols.putIfAbsent(entry.key, () => entry.value);
        }
      } else {
        final members = <String, Symbol>{};
        for (final entry in targetScope.symbols.entries) {
          if (entry.key.startsWith('_') || !_keeps(entry.key, directive)) {
            continue;
          }
          members[entry.key] = entry.value;
        }
        scope.symbols.putIfAbsent(
            directive.prefix!,
            () => Symbol(directive.prefix!, directive.prefix!, 'prefix',
                namespace: members, library: target));
      }
    }
    final saved = _scope;
    final savedAliasShadows = {...model.activeAliasShadows};
    final savedPendingClasses = {..._pendingClasses};
    model.activeAliasShadows.addAll(scope.symbols.keys);
    for (final declaration
        in program.statements.whereType<ClassDeclaration>()) {
      final key = names[declaration.name];
      if (key != null) _pendingClasses.add(key);
    }
    _scope = scope;
    try {
      for (final directive
          in program.statements.whereType<ImportDeclaration>()) {
        if (!directive.export &&
            (directive.uri.startsWith('dart:') ||
                directive.uri.startsWith('package:') &&
                    directive.uri.endsWith('.dart') ||
                _isLocalDart(directive))) {
          _bindDartScope(scope, directive, home: home);
        }
      }
      scope.typeBindings.addAll(names);
      for (final alias in program.statements.whereType<AliasDeclaration>()) {
        model.aliases[names[alias.name]!] = _libraryType(alias.target, home);
      }
      for (final statement in program.statements) {
        switch (statement) {
          case FunctionDeclaration():
            final known = model.declarations[statement];
            if (known != null) {
              scope.symbols[statement.name] = known;
              continue;
            }
            _importFunction(statement, library: home, target: scope.symbols);
          case ClassDeclaration():
            if (model.declarations[statement] == null) {
              final key = names[statement.name];
              registerClass(statement, library: home, scopeName: key);
              if (key != null) {
                model.internalTypes[key] = _global.symbols.remove(key)!;
              }
            }
            final key = names[statement.name];
            if (key != null && !model.internalTypes.containsKey(key)) {
              model.internalTypes[key] = Symbol(key, key, key,
                  classDeclaration: statement, library: home);
              model.classes[key] = statement;
            }
          default:
            break;
        }
      }
    } finally {
      _scope = saved;
      _pendingClasses
        ..clear()
        ..addAll(savedPendingClasses);
      model.activeAliasShadows
        ..clear()
        ..addAll(savedAliasShadows);
    }
    return scope;
  }

  Symbol? _typeSymbol(String name) {
    final scoped = _scope.lookup(name);
    if (scoped?.classDeclaration != null) return scoped;
    final direct = _global.symbols[name] ?? scoped ?? model.internalTypes[name];
    if (direct != null) return direct;
    final dot = name.indexOf('.');
    if (dot > 0) {
      final prefix = _global.symbols[name.substring(0, dot)] ??
          _scope.lookup(name.substring(0, dot));
      final member = prefix?.namespace?[name.substring(dot + 1)];
      if (member != null) return member;
    }
    return null;
  }

  String _libraryType(String type, String home,
      {Set<String> shadows = const {}}) {
    final names = _libraryTypes[home];
    if (names == null) return type;
    return substituteBridgeType(type, {
      for (final entry in names.entries)
        if (!shadows.contains(entry.key)) entry.key: entry.value
    });
  }

  String _selfType(String type, ClassDeclaration? owner, String receiver) {
    if (owner == null) return type;
    return type.replaceAll(RegExp('(?<![\\w.])${RegExp.escape(owner.name)}\\b'),
        _genericHead(receiver));
  }

  String get _activeLibrary {
    final home =
        _function == null ? null : model.declarations[_function]?.library;
    return home == null || home.isEmpty ? (_methodLibrary ?? library) : home;
  }

  List<Parameter> _callParameters(
      List<Parameter> parameters, FunctionDeclaration? function) {
    final home =
        function == null ? null : model.declarations[function]?.library;
    if (home == null || home.isEmpty || home == _activeLibrary) {
      return parameters;
    }
    _libraryScope(home);
    return [
      for (final parameter in parameters)
        Parameter(parameter.name, _libraryType(parameter.type, home),
            parameter.mutable, parameter.span,
            kind: parameter.kind,
            defaultValue: parameter.defaultValue,
            variadic: parameter.variadic,
            initializing: parameter.initializing)
    ];
  }

  String _callResult(String type, FunctionDeclaration? function) {
    final home =
        function == null ? null : model.declarations[function]?.library;
    if (home == null || home.isEmpty || home == _activeLibrary) return type;
    return _libraryType(type, home);
  }

  void _bindDartScope(_Scope scope, ImportDeclaration node, {String? home}) {
    final prefix = node.prefix;
    if (prefix != null && scope.symbols.containsKey(prefix)) return;
    DartSurface? surface;
    try {
      surface = _isLocalDart(node)
          ? _localDartSurface(node)
          : node.uri.startsWith('package:')
              ? (() {
                  final from =
                      node.span.file == '<input>' ? _file : node.span.file;
                  final file = packageDartFile(from, node.uri,
                      packageConfigFrom: _packageConfigFrom);
                  return file == null ? null : readDartFile(file, from: from);
                })()
              : readDartLibrary(node.uri);
    } catch (_) {
      surface = null;
    }
    if (surface == null) return;
    surface = _nativeSurface(node.uri, surface);
    final space = prefix == null ? scope.symbols : <String, Symbol>{};
    for (final name in surface.names.keys) {
      if (!_keeps(name, node) || space.containsKey(name)) continue;
      final top = surface.names[name];
      if (top == null) continue;
      if (top.isType) {
        model.activeAliasShadows.add(prefix ?? name);
        if (home != null && top.type.startsWith('@dart.')) {
          _libraryTypes[home]?[prefix == null ? name : '$prefix.$name'] =
              top.type;
        }
      }
      final shape = surface.types[name];
      if (shape != null) model.dartShapes[name] = shape;
      space[name] = symbolForDart(top, shape);
    }
    if (prefix != null) {
      scope.symbols[prefix] =
          Symbol(prefix, prefix, 'prefix', namespace: space);
    }
  }

  void analyzeFunction(FunctionDeclaration function) {
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    _typeNames.addAll(function.typeParameters.map((item) => item.name));
    for (final parameter in function.typeParameters) {
      _typeBounds.remove(parameter.name);
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    if (_checked.contains(function)) {
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
      return;
    }
    if (!_checking.add(function)) {
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
      if (model.declarations[function]!.type == '<infer>') {
        fail('Recursive expression functions require a return annotation',
            function);
      }
      return;
    }
    final savedScope = _scope,
        savedFunction = _function,
        savedReturn = _returnType;
    final savedPromoted = Map<String, String>.from(_promoted);
    final savedConsumed = Map<Symbol, SourceSpan>.from(_consumed);
    final savedLateAssigned = Set<Symbol>.from(_lateAssigned);
    _promoted.clear();
    _consumed.clear();
    // A top-level function does not close over the caller's locals. Calls
    // re-check a function that has defaults, and that call may sit inside
    // another function. Parent the body at the global scope in that case.
    // An imported function is parented at its own library so private helpers
    // and that library's prefixes stay visible.
    final home = model.declarations[function]?.library ?? '';
    final _Scope parent;
    if (_methodOwners.containsKey(function)) {
      parent = savedScope;
    } else if (home.isNotEmpty && home != library) {
      parent = _libraryScope(home);
    } else if (_declaredAtTopLevel(function)) {
      parent = _global;
    } else {
      parent = savedScope;
    }
    final savedAliasShadows = {...model.activeAliasShadows};
    if (home.isNotEmpty && home != library) {
      model.activeAliasShadows.addAll(parent.symbols.keys);
    }
    _scope = _Scope(parent);
    _function = function;
    final declared = model.declarations[function]!.type;
    final bareReturn =
        declared.startsWith('readonly ') ? declared.substring(9) : declared;
    final container = function.generator == 'sync'
        ? 'Iterable<'
        : function.generator == 'async'
            ? 'Stream<'
            : function.isAsync
                ? 'Future<'
                : '';
    _returnType = container.isNotEmpty &&
            bareReturn.startsWith(container) &&
            bareReturn.endsWith('>')
        ? _readonlyView(declared,
            bareReturn.substring(container.length, bareReturn.length - 1))
        : declared;
    final parameterNames = <String>[];
    for (final parameter in function.parameters) {
      if (parameter.isCovariant &&
          (!_methodOwners.containsKey(function) || function.isStatic)) {
        error(
            'E300',
            'covariant can only be applied to instance method parameters',
            parameter);
      }
      final stored =
          parameter.variadic ? 'List<${parameter.type}>' : parameter.type;
      validateType(stored, parameter, allowVoid: false);
      if (_lookupNonCore(parameter.name) != null) {
        fail('Parameter would shadow an existing symbol: ${parameter.name}',
            parameter);
      }
      final symbol = create(parameter.name, stored, mutable: parameter.mutable);
      _scope.symbols[parameter.name] = symbol;
      model.declarations[parameter] = symbol;
      if (parameter.defaultValue case final value?) {
        restrictDefault(value, parameterNames.toSet(),
            function.parameters.map((item) => item.name).toSet());
        final savedDefaultExpected = _expected;
        _expected = parameter.type;
        final String type;
        try {
          type = expression(value);
        } finally {
          _expected = savedDefaultExpected;
        }
        if (!_acceptExpected(value, type, parameter.type)) {
          fail('Default type $type is incompatible with ${parameter.type}',
              value);
        }
      }
      parameterNames.add(parameter.name);
    }
    // Type-check leading `require` precondition clauses (QUDS-172).
    for (final clause in function.requires) {
      _requireBool(clause.condition, 'require condition must be bool');
      if (clause.message case final msg?) {
        final msgType = expression(msg);
        if (!compatible(msgType, 'String')) {
          fail('require message must be String, got $msgType', msg);
        }
      }
    }
    if (function.isExternal) {
      if (model.declarations[function]!.type == '<infer>') {
        model.declarations[function]!.type = 'void';
      }
    } else if (function.expressionBody case final value?) {
      final savedExpected = _expected;
      _expected = _returnType == '<infer>' ? null : _returnType;
      final String type;
      try {
        type = expression(value);
      } finally {
        _expected = savedExpected;
      }
      if (_returnType == '<infer>') {
        model.declarations[function]!.type = function.generator == 'sync'
            ? 'Iterable<$type>'
            : function.generator == 'async'
                ? 'Stream<$type>'
                : function.isAsync
                    ? 'Future<$type>'
                    : type;
      } else if (!_acceptExpected(value, type, _returnType!)) {
        fail('Return type $type is incompatible with $_returnType', value);
      }
    } else {
      statements(function.body!);
      if (function.generator.isEmpty &&
          _returnType != 'void' &&
          !returns(function.body!)) {
        fail(
            'Non-void function must explicitly return on every path', function);
      }
    }
    // Type-check leading `ensure` / `ensure!` postcondition clauses (QUDS-172)
    // with `result` bound to the unwrapped function return type.
    if (function.ensures.isNotEmpty) {
      final resolvedDecl = model.declarations[function]!.type;
      final resolvedBare = resolvedDecl.startsWith('readonly ')
          ? resolvedDecl.substring(9)
          : resolvedDecl;
      final resolvedBodyRet = container.isNotEmpty &&
              resolvedBare.startsWith(container) &&
              resolvedBare.endsWith('>')
          ? _readonlyView(resolvedDecl,
              resolvedBare.substring(container.length, resolvedBare.length - 1))
          : resolvedDecl;
      final prevScope = _scope;
      final ensureScope = _Scope(prevScope);
      if (resolvedBodyRet != 'void' && resolvedBodyRet != '<infer>') {
        final resSym = create('result', resolvedBodyRet);
        ensureScope.symbols['result'] = resSym;
        model.ensureResultSymbols[function] = resSym;
      }
      _scope = ensureScope;
      try {
        for (final clause in function.ensures) {
          _requireBool(
              clause.condition, '${clause.kind} condition must be bool');
          if (clause.message case final msg?) {
            final msgType = expression(msg);
            if (!compatible(msgType, 'String')) {
              fail('${clause.kind} message must be String, got $msgType', msg);
            }
          }
        }
      } finally {
        _scope = prevScope;
      }
      // Static compile-time verification of constant return values (E421).
      if (function.expressionBody case final value?) {
        _checkStaticEnsures(function, value);
      } else if (function.body case final bodyStmts?) {
        void scanReturns(List<Statement> stmts) {
          for (final s in stmts) {
            if (s is ReturnStatement && s.value != null) {
              _checkStaticEnsures(function, s.value!);
            } else if (s is IfStatement) {
              scanReturns(s.thenBody);
              scanReturns(s.elseBody);
            } else if (s is ForStatement) {
              scanReturns(s.body);
              scanReturns(s.elseBody);
            } else if (s is WhileStatement) {
              scanReturns(s.body);
              scanReturns(s.elseBody);
            } else if (s is TryStatement) {
              scanReturns(s.body);
              for (final c in s.catches) {
                scanReturns(c.body);
              }
              scanReturns(s.elseBody);
              scanReturns(s.finallyBody);
            } else if (s is UsingStatement) {
              scanReturns(s.body);
            } else if (s is LockStatement) {
              scanReturns(s.body);
            } else if (s is WhenStatement && !model.skipped.contains(s)) {
              scanReturns(s.body);
            }
          }
        }

        scanReturns(bodyStmts);
      }
    }
    _scope = savedScope;
    _function = savedFunction;
    _returnType = savedReturn;
    model.activeAliasShadows
      ..clear()
      ..addAll(savedAliasShadows);
    _promoted
      ..clear()
      ..addAll(savedPromoted);
    _consumed
      ..clear()
      ..addAll(savedConsumed);
    _lateAssigned
      ..clear()
      ..addAll(savedLateAssigned);
    _checking.remove(function);
    _checked.add(function);
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _typeBounds
      ..clear()
      ..addAll(savedBounds);
  }

  void _checkLoopConsumed(
      List<Statement> body, _Scope outerScope, Map<Symbol, SourceSpan> before) {
    if (_alwaysExits(body)) return;
    for (final entry in _consumed.entries) {
      if (before.containsKey(entry.key)) continue;
      if (outerScope.lookup(entry.key.name) == entry.key) {
        throw CompilerException(
            'E315',
            'Value ${entry.key.name} cannot be consumed inside a loop that may run more than once',
            entry.value);
      }
    }
  }

  bool returns(List<Statement> body) {
    for (final statement in body) {
      // Throwing paths cannot fall through to a missing return value.
      if (statement is ReturnStatement ||
          statement is ThrowStatement ||
          statement is RethrowStatement) {
        return true;
      }
      if (statement is GuardedStatement &&
          statement.alternate != null &&
          statement.statement is ReturnStatement) {
        return true;
      }
      if (statement is UsingStatement && returns(statement.body)) {
        return true;
      }
      if (statement is LockStatement && returns(statement.body)) {
        return true;
      }
      if (statement is WhenStatement &&
          !model.skipped.contains(statement) &&
          returns(statement.body)) {
        return true;
      }
      if (statement is TryStatement &&
          (returns(statement.finallyBody) ||
              (returns([...statement.body, ...statement.elseBody]) &&
                  statement.catches.every((clause) => returns(clause.body))))) {
        return true;
      }
      if (statement is IfStatement &&
          returns(statement.thenBody) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is IfCaseStatement &&
          returns(statement.body) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is IfLetStatement &&
          returns(statement.thenBody) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is ForStatement &&
          !_mentionsBreak(statement.body) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is WhileStatement &&
          !_mentionsBreak(statement.body) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is RepeatStatement &&
          !_mentionsBreak(statement.body) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is CForStatement &&
          !_mentionsBreak(statement.body) &&
          returns(statement.elseBody)) {
        return true;
      }
      if (statement is MatchStatement &&
          statement.arms.isNotEmpty &&
          statement.arms.every((arm) => returns(arm.body))) {
        final hasCatchAll = statement.arms.any((arm) =>
            arm.guard == null &&
            (arm.pattern is WildcardPattern || arm.pattern is BindingPattern));
        if (hasCatchAll) return true;
        final matched = model.types[statement.value];
        if (matched != null &&
            _isMatchExhaustive(
                matched,
                statement.arms.map((arm) => arm.pattern),
                statement.arms.map((arm) => arm.guard))) {
          return true;
        }
      }
    }
    return false;
  }

  bool _mentionsBreak(List<Statement> body) {
    for (final statement in body) {
      switch (statement) {
        case BreakStatement():
          return true;
        case UsingStatement():
          if (_mentionsBreak(statement.body)) return true;
        case LockStatement():
          if (_mentionsBreak(statement.body)) return true;
        case WhenStatement():
          if (!model.skipped.contains(statement) &&
              _mentionsBreak(statement.body)) {
            return true;
          }
        case DestructureStatement():
          if (statement.elseBody != null &&
              _mentionsBreak(statement.elseBody!)) {
            return true;
          }
        case GuardStatement():
          if (_mentionsBreak(statement.elseBody)) {
            return true;
          }
        case IfStatement():
          if (_mentionsBreak(statement.thenBody) ||
              _mentionsBreak(statement.elseBody)) {
            return true;
          }
        case IfCaseStatement():
          if (_mentionsBreak(statement.body) ||
              _mentionsBreak(statement.elseBody)) {
            return true;
          }
        case IfLetStatement():
          if (_mentionsBreak(statement.thenBody) ||
              _mentionsBreak(statement.elseBody)) {
            return true;
          }
        case GuardedStatement():
          if (statement.statement is BreakStatement) return true;
        case LabelStatement():
          if (_mentionsBreak([statement.statement])) return true;
        default:
          break;
      }
    }
    return false;
  }

  void _checkStaticEnsures(FunctionDeclaration function, Expression valueExpr) {
    final (knownVal, resVal) = _tryEvalStaticContract(valueExpr, const {});
    if (!knownVal) return;
    final env = <String, Object?>{'result': resVal};
    for (final clause in function.ensures) {
      final (known, ok) = _tryEvalStaticContract(clause.condition, env);
      if (known && ok == false) {
        final label = clause.source != null ? ': ${clause.source}' : '';
        error('E421', 'Postcondition failed at compile time$label', valueExpr);
      }
    }
  }

  Object? _unwrapConstValue(ConstValue? cv) => switch (cv) {
        ConstInt(:final value) => value,
        ConstDouble(:final value) => value,
        ConstBool(:final value) => value,
        ConstString(:final value) => value,
        ConstNull() => null,
        _ => const _UnknownContractValue(),
      };

  bool? _compareStatic(String op, Object? l, Object? r) {
    if (op == '==') return l == r;
    if (op == '!=') return l != r;
    if (l is num && r is num) {
      return switch (op) {
        '<' => l < r,
        '<=' => l <= r,
        '>' => l > r,
        '>=' => l >= r,
        _ => null,
      };
    }
    return null;
  }

  @override
  (bool, Object?) _tryEvalStaticContract(
      Expression expr, Map<String, Object?> env) {
    switch (expr) {
      case Literal(:final value):
        return (true, value);
      case Identifier(:final name):
        if (env.containsKey(name)) return (true, env[name]);
        final sym = model.references[expr];
        if (sym != null && sym.constant && sym.constantValue != null) {
          final unwrapped = _unwrapConstValue(sym.constantValue);
          if (unwrapped is! _UnknownContractValue) return (true, unwrapped);
        }
        return (false, null);
      case ListExpression(:final elements):
        final items = <Object?>[];
        for (final el in elements) {
          if (el is SpreadElement) return (false, null);
          final (k, v) = _tryEvalStaticContract(el, env);
          items.add(k ? v : const _UnknownContractValue());
        }
        return (true, items);
      case SetExpression(:final elements):
        final items = <Object?>[];
        for (final el in elements) {
          if (el is SpreadElement) return (false, null);
          final (k, v) = _tryEvalStaticContract(el, env);
          items.add(k ? v : const _UnknownContractValue());
        }
        return (true, items);
      case MapExpression(:final keys):
        return (true, List<Object?>.filled(keys.length, null));
      case UnaryExpression(:final operator, :final operand):
        final (k, v) = _tryEvalStaticContract(operand, env);
        if (!k) return (false, null);
        if (operator == '-' && v is num) return (true, -v);
        if (operator == '+' && v is num) return (true, v);
        if ((operator == 'not' || operator == '!') && v is bool) {
          return (true, !v);
        }
        return (false, null);
      case MemberAccess(:final object, :final name):
        final (k, v) = _tryEvalStaticContract(object, env);
        if (!k) return (false, null);
        if (v is String) {
          return switch (name) {
            'length' => (true, v.length),
            'isEmpty' => (true, v.isEmpty),
            'isNotEmpty' => (true, v.isNotEmpty),
            _ => (false, null),
          };
        }
        if (v is List) {
          return switch (name) {
            'length' => (true, v.length),
            'isEmpty' => (true, v.isEmpty),
            'isNotEmpty' => (true, v.isNotEmpty),
            _ => (false, null),
          };
        }
        if (v is num) {
          return switch (name) {
            'isFinite' => (true, v.isFinite),
            'isNaN' => (true, v.isNaN),
            'isNegative' => (true, v.isNegative),
            'isInfinite' => (true, v.isInfinite),
            _ => (false, null),
          };
        }
        return (false, null);
      case ChainComparison(:final operands, :final operators):
        final vals = <Object?>[];
        for (final opnd in operands) {
          final (k, v) = _tryEvalStaticContract(opnd, env);
          if (!k) return (false, null);
          vals.add(v);
        }
        for (var i = 0; i < operators.length; i++) {
          final cmp = _compareStatic(operators[i], vals[i], vals[i + 1]);
          if (cmp == null) return (false, null);
          if (!cmp) return (true, false);
        }
        return (true, true);
      case BinaryExpression(:final left, :final operator, :final right):
        if (operator == 'and' || operator == '&&') {
          final (lk, lv) = _tryEvalStaticContract(left, env);
          if (lk && lv == false) return (true, false);
          final (rk, rv) = _tryEvalStaticContract(right, env);
          if (rk && rv == false) return (true, false);
          if (lk && rk && lv is bool && rv is bool) return (true, lv && rv);
          return (false, null);
        }
        if (operator == 'or' || operator == '||') {
          final (lk, lv) = _tryEvalStaticContract(left, env);
          if (lk && lv == true) return (true, true);
          final (rk, rv) = _tryEvalStaticContract(right, env);
          if (rk && rv == true) return (true, true);
          if (lk && rk && lv is bool && rv is bool) return (true, lv || rv);
          return (false, null);
        }
        if ((operator == 'in' || operator == 'not in') &&
            right is RangeExpression) {
          final (lk, lv) = _tryEvalStaticContract(left, env);
          final (sk, sv) = _tryEvalStaticContract(right.start, env);
          final (ek, ev) = _tryEvalStaticContract(right.end, env);
          if (!lk || !sk || !ek) return (false, null);
          if (lv is num && sv is num && ev is num) {
            final inside = right.inclusive
                ? (lv >= sv && lv <= ev)
                : (lv >= sv && lv < ev);
            return (true, operator == 'in' ? inside : !inside);
          }
          return (false, null);
        }
        final (lk, lv) = _tryEvalStaticContract(left, env);
        final (rk, rv) = _tryEvalStaticContract(right, env);
        if (!lk || !rk) return (false, null);
        final cmp = _compareStatic(operator, lv, rv);
        if (cmp != null) return (true, cmp);
        if (lv is num && rv is num) {
          return switch (operator) {
            '+' => (true, lv + rv),
            '-' => (true, lv - rv),
            '*' => (true, lv * rv),
            '/' => rv == 0 ? (false, null) : (true, lv / rv),
            '~/' => rv == 0 ? (false, null) : (true, lv ~/ rv),
            '%' => rv == 0 ? (false, null) : (true, lv % rv),
            _ => (false, null),
          };
        }
        return (false, null);
      default:
        return (false, null);
    }
  }
}

class _UnknownContractValue {
  const _UnknownContractValue();
}
