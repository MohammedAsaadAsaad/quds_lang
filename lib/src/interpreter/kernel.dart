/// **Quds Extensible Host Kernel (`QudsKernel`)** — 100% Pure Dart.
///
/// Enables any external domain application (e.g. a MATLAB/Simulink workbench,
/// CAD/PCB studio, audio DAW, GIS engine, or enterprise platform) to establish
/// its own self-contained Quds runtime kernel — with domain-specific host
/// modules, zero-copy opaque handles ([QudsHostHandle]), capability governance,
/// custom display widget descriptors, isolated `.qapp` RPC bridging, and an
/// exportable [QudsKernelSchema] (`quds_kernel.json`) for IDE autocomplete &
/// static analysis — **without modifying the Quds core language or SDK**.
library;

import 'dart:async';
import 'dart:convert';

import '../source.dart';
import 'host_bridge.dart';
import 'notebook.dart';
import 'policy.dart';
import 'qapp_format.dart';
import 'session.dart';
import 'values.dart';
import 'workspace.dart';

/// Lightweight, serializable opaque handle referencing a native/host object
/// (such as a `Float64List` signal buffer, dense Matrix, GPU texture, or
/// simulation solver) owned by a [QudsKernel]'s [QudsHostHandleStore].
///
/// Passes cleanly through Quds state maps, `quds:ui` node props, and `Isolate`
/// boundaries without copying large payloads.
class QudsHostHandle {
  const QudsHostHandle({
    required this.type,
    required this.id,
    this.meta = const {},
  });

  /// Discriminator key included in map representations (`toMap()` / JSON).
  static const String markerKey = '__qudsHandle__';

  /// Logical host object type (e.g. `'SignalBuffer'`, `'Matrix'`, `'Mesh3D'`).
  final String type;

  /// Unique handle identifier inside the owning [QudsHostHandleStore].
  final String id;

  /// Optional lightweight descriptive metadata (e.g. `{'length': 10000, 'sampleRate': 44100}`).
  final Map<String, Object?> meta;

  /// Encodes this handle as a plain Quds/JSON/Isolate-safe map.
  Map<String, Object?> toMap() => <String, Object?>{
        markerKey: true,
        'type': type,
        'id': id,
        if (meta.isNotEmpty) 'meta': Map<String, Object?>.from(meta),
      };

  Map<String, Object?> toJson() => toMap();

  /// Attempts to decode a [QudsHostHandle] from either a [QudsHostHandle]
  /// instance or its serialized map representation.
  static QudsHostHandle? tryFrom(Object? raw) {
    if (raw is QudsHostHandle) return raw;
    if (raw is Map && raw[markerKey] == true && raw['id'] != null) {
      final rawMeta = raw['meta'];
      return QudsHostHandle(
        type: '${raw['type'] ?? 'Object'}',
        id: '${raw['id']}',
        meta: rawMeta is Map
            ? {for (final e in rawMeta.entries) '${e.key}': e.value}
            : const {},
      );
    }
    return null;
  }

  /// Decodes a [QudsHostHandle] from its serialized map form, if valid.
  static QudsHostHandle? tryFromMap(Object? raw) =>
      raw is Map ? tryFrom(raw) : null;

  /// Returns `true` when [raw] is a serialized [QudsHostHandle] map.
  static bool isHandleMap(Object? raw) => tryFromMap(raw) != null;

  /// Extracts a handle ID from a [QudsHostHandle], its map encoding, or a raw
  /// handle string ID.
  static String? extractId(Object? raw) {
    final decoded = tryFrom(raw);
    if (decoded != null) return decoded.id;
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QudsHostHandle && other.type == type && other.id == id;

  @override
  int get hashCode => Object.hash(type, id);

  @override
  String toString() => 'QudsHostHandle($type#$id)';
}

class _StoredHandleEntry {
  _StoredHandleEntry({
    required this.handle,
    required this.value,
    this.onDispose,
  });

  final QudsHostHandle handle;
  final Object value;
  final void Function(Object value)? onDispose;
}

/// Host-side registry storing native objects referenced by [QudsHostHandle]s
/// for zero-copy access from host modules and custom Flutter display widgets.
class QudsHostHandleStore {
  final Map<String, _StoredHandleEntry> _entries = {};
  int _seq = 0;

  int get count => _entries.length;
  List<String> get ids => List<String>.unmodifiable(_entries.keys);

  /// Stores [value] under a new unique handle of logical [type] and returns its
  /// lightweight [QudsHostHandle].
  QudsHostHandle put<T extends Object>(
    String type,
    T value, {
    String? customId,
    Map<String, Object?> meta = const {},
    void Function(T value)? onDispose,
  }) {
    final cleanType = type.trim().isEmpty ? 'Object' : type.trim();
    final id = (customId != null && customId.trim().isNotEmpty)
        ? customId.trim()
        : '${cleanType.toLowerCase()}_${++_seq}';
    final existing = _entries.remove(id);
    if (existing != null) {
      existing.onDispose?.call(existing.value);
    }
    final handle = QudsHostHandle(
      type: cleanType,
      id: id,
      meta: Map<String, Object?>.unmodifiable(meta),
    );
    _entries[id] = _StoredHandleEntry(
      handle: handle,
      value: value,
      onDispose: onDispose == null ? null : (v) => onDispose(v as T),
    );
    return handle;
  }

  /// Looks up a typed host object by [QudsHostHandle], serialized handle map,
  /// or string ID. Returns `null` if missing or incompatible with [T].
  T? get<T>(Object? handleOrId) {
    final id = QudsHostHandle.extractId(handleOrId);
    if (id == null) return null;
    final entry = _entries[id];
    if (entry == null) return null;
    return entry.value is T ? entry.value as T : null;
  }

  /// Looks up the raw host object without type filtering.
  Object? getRaw(Object? handleOrId) {
    final id = QudsHostHandle.extractId(handleOrId);
    if (id == null) return null;
    return _entries[id]?.value;
  }

  /// Returns the [QudsHostHandle] descriptor for [handleOrId], if still live.
  QudsHostHandle? describe(Object? handleOrId) {
    final id = QudsHostHandle.extractId(handleOrId);
    if (id == null) return null;
    return _entries[id]?.handle;
  }

  bool has(Object? handleOrId) {
    final id = QudsHostHandle.extractId(handleOrId);
    return id != null && _entries.containsKey(id);
  }

  /// Releases the handle and runs its optional `onDispose` callback.
  bool release(Object? handleOrId) {
    final id = QudsHostHandle.extractId(handleOrId);
    if (id == null) return false;
    final removed = _entries.remove(id);
    if (removed == null) return false;
    removed.onDispose?.call(removed.value);
    return true;
  }

  /// Releases every stored handle cleanly.
  void clear() {
    final copy = List<_StoredHandleEntry>.from(_entries.values);
    _entries.clear();
    for (final entry in copy) {
      entry.onDispose?.call(entry.value);
    }
  }
}

/// Property schema entry for a custom display widget in [QudsWidgetDescriptor].
class QudsWidgetPropSpec {
  const QudsWidgetPropSpec({
    required this.name,
    this.type = 'any',
    this.required = false,
    this.defaultValue,
    this.documentation,
  });

  final String name;
  final String type;
  final bool required;
  final Object? defaultValue;
  final String? documentation;

  Map<String, Object?> toJson() => {
        'name': name,
        'type': type,
        if (required) 'required': true,
        if (defaultValue != null) 'defaultValue': defaultValue,
        if (documentation != null) 'documentation': documentation,
      };

  static QudsWidgetPropSpec fromJson(Map<String, Object?> json) =>
      QudsWidgetPropSpec(
        name: '${json['name'] ?? ''}',
        type: '${json['type'] ?? 'any'}',
        required: json['required'] == true,
        defaultValue: json['defaultValue'],
        documentation: json['documentation'] as String?,
      );
}

/// Pure-Dart metadata describing a custom display widget registered by either
/// a native host kernel (`source: 'host'`) or a pure-Quds package (`source: 'package'`).
class QudsWidgetDescriptor {
  const QudsWidgetDescriptor({
    required this.name,
    this.description = '',
    this.props = const [],
    this.acceptsChildren = false,
    this.emitsActions = const [],
    this.source = 'host',
  });

  final String name;
  final String description;
  final List<QudsWidgetPropSpec> props;
  final bool acceptsChildren;
  final List<String> emitsActions;
  final String source; // 'host' | 'package'

  String get formattedSignature {
    final params = <String>[
      for (final p in props) '${p.name}${p.required ? '' : '?'}: ${p.type}',
      if (acceptsChildren) 'children?: List',
    ];
    return '$name(${params.join(', ')})';
  }

  Map<String, Object?> toJson() => {
        'name': name,
        if (description.isNotEmpty) 'description': description,
        if (props.isNotEmpty) 'props': [for (final p in props) p.toJson()],
        if (acceptsChildren) 'acceptsChildren': true,
        if (emitsActions.isNotEmpty) 'emitsActions': emitsActions,
        'source': source,
      };

  static QudsWidgetDescriptor fromJson(Map<String, Object?> json) =>
      QudsWidgetDescriptor(
        name: '${json['name'] ?? ''}',
        description: '${json['description'] ?? ''}',
        props: [
          if (json['props'] is List)
            for (final raw in (json['props'] as List))
              if (raw is Map)
                QudsWidgetPropSpec.fromJson(
                  {for (final e in raw.entries) '${e.key}': e.value},
                ),
        ],
        acceptsChildren: json['acceptsChildren'] == true,
        emitsActions: [
          if (json['emitsActions'] is List)
            for (final a in (json['emitsActions'] as List)) '$a',
        ],
        source: '${json['source'] ?? 'host'}',
      );
}

/// Serializable schema for one [QudsHostModule] exported by a [QudsKernel].
class QudsKernelModuleSchema {
  const QudsKernelModuleSchema({
    required this.uri,
    this.description = '',
    this.docs = const [],
  });

  final String uri;
  final String description;
  final List<QudsHostSymbolDoc> docs;

  Map<String, Object?> toJson() => {
        'uri': uri,
        if (description.isNotEmpty) 'description': description,
        'symbols': [
          for (final d in docs)
            {
              'name': d.name,
              'kind': d.kind,
              if (d.signature != null) 'signature': d.signature,
              if (d.documentation != null) 'documentation': d.documentation,
              if (d.requiredCapability != null)
                'requiredCapability': d.requiredCapability,
            },
        ],
      };

  static QudsKernelModuleSchema fromJson(Map<String, Object?> json) {
    final rawSyms = json['symbols'];
    final docs = <QudsHostSymbolDoc>[];
    if (rawSyms is List) {
      for (final s in rawSyms) {
        if (s is! Map) continue;
        docs.add(
          QudsHostSymbolDoc(
            name: '${s['name'] ?? ''}',
            kind: '${s['kind'] ?? 'function'}',
            signature: s['signature'] as String?,
            documentation: s['documentation'] as String?,
            requiredCapability: s['requiredCapability'] as String?,
          ),
        );
      }
    }
    return QudsKernelModuleSchema(
      uri: '${json['uri'] ?? ''}',
      description: '${json['description'] ?? ''}',
      docs: docs,
    );
  }

  /// Creates a metadata-only [QudsHostModule] stub suitable for
  /// `QudsEditorEngine` autocomplete, hover docs, and static import analysis
  /// without requiring the external kernel's executable Dart code.
  QudsHostModule toStubHostModule() {
    final exports = <String, Object?>{};
    for (final d in docs) {
      if (d.kind == 'constant') {
        exports[d.name] = null;
      } else {
        exports[d.name] = QudsNativeFunction(
          '$uri::${d.name}',
          (_, __, ___) => null,
          requiredCapability: d.requiredCapability,
          signature: d.signature,
          documentation: d.documentation,
          isDecorator: d.kind == 'decorator',
        );
      }
    }
    return QudsHostModule(
      uri: uri,
      description: description.isEmpty ? null : description,
      exports: exports,
      docs: docs,
    );
  }
}

/// Complete declarative schema (`quds_kernel.json`) describing an external
/// project's custom [QudsKernel] (identity, host modules, symbols, custom
/// widgets, and capabilities).
///
/// Can be placed as `quds_kernel.json` in any workspace so `QudsEditorEngine`
/// and **Quds IDE** provide full autocomplete, hover docs, signature help, and
/// static checking for external kernels without hardcoding anything into Quds.
class QudsKernelSchema {
  const QudsKernelSchema({
    required this.kernelId,
    this.kernelVersion = '1.0.0',
    this.description = '',
    this.modules = const [],
    this.widgets = const [],
    this.capabilities = const {},
  });

  /// Canonical workspace filename automatically discovered by `QudsEditorEngine`.
  static const String defaultFileName = 'quds_kernel.json';

  final String kernelId;
  final String kernelVersion;
  final String description;
  final List<QudsKernelModuleSchema> modules;
  final List<QudsWidgetDescriptor> widgets;
  final Map<String, int> capabilities;

  QudsWidgetDescriptor? findWidget(String name) {
    for (final w in widgets) {
      if (w.name == name) return w;
    }
    return null;
  }

  /// Builds metadata-only [QudsHostModule] stubs for every module in this
  /// kernel (including the built-in `host:kernel` reflection module).
  List<QudsHostModule> toStubHostModules() {
    final out = <QudsHostModule>[
      for (final m in modules) m.toStubHostModule(),
    ];
    if (!modules.any((m) => m.uri == QudsKernel.reflectionModuleUri)) {
      out.add(_buildKernelReflectionStubModule(kernelId, kernelVersion));
    }
    return out;
  }

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'kernelId': kernelId,
        'kernelVersion': kernelVersion,
        if (description.isNotEmpty) 'description': description,
        'modules': [for (final m in modules) m.toJson()],
        'widgets': [for (final w in widgets) w.toJson()],
        if (capabilities.isNotEmpty) 'capabilities': capabilities,
      };

  String toJsonString({bool pretty = true}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  static QudsKernelSchema fromJson(Map<String, Object?> json) {
    final mods = <QudsKernelModuleSchema>[];
    if (json['modules'] is List) {
      for (final raw in (json['modules'] as List)) {
        if (raw is Map) {
          mods.add(
            QudsKernelModuleSchema.fromJson(
              {for (final e in raw.entries) '${e.key}': e.value},
            ),
          );
        }
      }
    }
    final wids = <QudsWidgetDescriptor>[];
    if (json['widgets'] is List) {
      for (final raw in (json['widgets'] as List)) {
        if (raw is Map) {
          wids.add(
            QudsWidgetDescriptor.fromJson(
              {for (final e in raw.entries) '${e.key}': e.value},
            ),
          );
        }
      }
    }
    final caps = <String, int>{};
    if (json['capabilities'] is Map) {
      for (final e in (json['capabilities'] as Map).entries) {
        caps['${e.key}'] = e.value is num ? (e.value as num).toInt() : 1;
      }
    }
    return QudsKernelSchema(
      kernelId: '${json['kernelId'] ?? 'custom_kernel'}',
      kernelVersion: '${json['kernelVersion'] ?? '1.0.0'}',
      description: '${json['description'] ?? ''}',
      modules: mods,
      widgets: wids,
      capabilities: caps,
    );
  }

  static QudsKernelSchema? tryFromJsonString(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return fromJson({for (final e in decoded.entries) '${e.key}': e.value});
    } catch (_) {
      return null;
    }
  }
}

/// Runtime context exposed to [QudsKernelBuilder.defineModule] callbacks.
class QudsKernelContext {
  const QudsKernelContext({
    required this.kernelId,
    required this.kernelVersion,
    required this.handles,
    required Map<String, Object?> services,
  }) : _services = services;

  final String kernelId;
  final String kernelVersion;
  final QudsHostHandleStore handles;
  final Map<String, Object?> _services;

  /// Retrieves a host service registered via [QudsKernelBuilder.service].
  T? service<T>(String key) {
    final v = _services[key];
    return v is T ? v : null;
  }
}

/// Self-contained, embeddable, extensible Quds Runtime Kernel for standalone
/// domain hosts (such as a MATLAB workbench, CAD studio, or custom player).
class QudsKernel {
  QudsKernel._({
    required this.id,
    required this.version,
    required this.description,
    required Map<String, QudsHostModule> modules,
    required List<QudsWidgetDescriptor> widgets,
    required this.handles,
    required Map<String, int> capabilities,
    required List<QudsCapability> capabilityGrants,
    required Map<String, Object?> services,
    required this.basePolicy,
  })  : _modules = Map<String, QudsHostModule>.from(modules),
        _widgets = Map<String, QudsWidgetDescriptor>.fromEntries(
          widgets.map((w) => MapEntry(w.name, w)),
        ),
        _capabilities = Map<String, int>.from(capabilities),
        _capabilityGrants = List<QudsCapability>.from(capabilityGrants),
        _services = Map<String, Object?>.from(services);

  /// Built-in host reflection module automatically exposed by every [QudsKernel].
  static const String reflectionModuleUri = 'host:kernel';

  /// Starts building a new standalone [QudsKernel].
  static QudsKernelBuilder builder(
    String id, {
    String version = '1.0.0',
    String description = '',
  }) =>
      QudsKernelBuilder(id, version: version, description: description);

  final String id;
  final String version;
  final String description;
  final QudsHostHandleStore handles;
  final QudsExecutionPolicy basePolicy;

  final Map<String, QudsHostModule> _modules;
  final Map<String, QudsWidgetDescriptor> _widgets;
  final Map<String, int> _capabilities;
  final List<QudsCapability> _capabilityGrants;
  final Map<String, Object?> _services;

  List<QudsHostModule> get modules =>
      List<QudsHostModule>.unmodifiable(_modules.values);

  List<QudsWidgetDescriptor> get widgets =>
      List<QudsWidgetDescriptor>.unmodifiable(_widgets.values);

  Map<String, int> get capabilities =>
      Map<String, int>.unmodifiable(_capabilities);

  QudsHostModule? moduleByUri(String uri) => _modules[uri];

  bool hasModule(String uri) =>
      uri == reflectionModuleUri || _modules.containsKey(uri);

  bool hasWidget(String name) => _widgets.containsKey(name);

  T? service<T>(String key) {
    final v = _services[key];
    return v is T ? v : null;
  }

  /// Dynamically registers or updates a host module on this kernel.
  void registerModule(QudsHostModule module) {
    _modules[module.uri] = module;
    _capabilities.putIfAbsent(module.uri, () => 1);
  }

  /// Dynamically registers widget metadata (automatically called by
  /// `QudsFlutterKernel.registerWidget`).
  void registerWidgetDescriptor(QudsWidgetDescriptor descriptor) {
    _widgets[descriptor.name] = descriptor;
  }

  /// Exports this kernel's complete declarative schema (`quds_kernel.json`)
  /// for IDE autocomplete, static checking, and isolated worker proxying.
  QudsKernelSchema toSchema() => QudsKernelSchema(
        kernelId: id,
        kernelVersion: version,
        description: description,
        modules: [
          for (final m in _modules.values)
            QudsKernelModuleSchema(
              uri: m.uri,
              description: m.description ?? '',
              docs: m.docs,
            ),
        ],
        widgets: widgets,
        capabilities: capabilities,
      );

  /// Produces a [QudsRuntimeInfo] advertising this kernel's identity, version,
  /// and capabilities for `.qapp` / `.qpkg` compatibility checking.
  QudsRuntimeInfo toRuntimeInfo({
    QudsRuntimeType hostType = QudsRuntimeType.ui,
    String? targetPlatform,
  }) {
    final base = hostType == QudsRuntimeType.core
        ? QudsRuntimeInfo.currentCore
        : QudsRuntimeInfo.currentPlayer;
    final mergedCaps = <String, int>{
      ...base.capabilities,
      ..._capabilities,
      reflectionModuleUri: 1,
      for (final m in _modules.values) m.uri: _capabilities[m.uri] ?? 1,
    };
    final info = QudsRuntimeInfo(
      runtimeVersion: base.runtimeVersion,
      languageSpec: base.languageSpec,
      bytecodeAbi: base.bytecodeAbi,
      hostType: hostType,
      profile: 'kernel:$id',
      capabilities: mergedCaps,
      kernelId: id,
      kernelVersion: version,
    );
    return (targetPlatform != null && targetPlatform.trim().isNotEmpty)
        ? info.withPlatform(targetPlatform)
        : info;
  }

  /// Builds an execution policy extending [base] (or [basePolicy]) with all
  /// non-denied module URIs and capabilities provided by this kernel.
  QudsExecutionPolicy createPolicy({
    QudsExecutionPolicy? base,
    Set<String> deniedCapabilities = const {},
  }) {
    final effectiveBase = base ?? basePolicy;
    final deniedNorm = {
      for (final d in deniedCapabilities) d.trim(),
    };
    final kernelUris = <String>{
      reflectionModuleUri,
      for (final uri in _modules.keys)
        if (!deniedNorm.contains(uri)) uri,
    };
    final nextAllowed = effectiveBase.allowedLibraries == null
        ? null
        : <String>{
            ...effectiveBase.allowedLibraries!,
            ...kernelUris,
          };
    final nextDenied = <String>{
      ...effectiveBase.deniedLibraries,
      for (final uri in _modules.keys)
        if (deniedNorm.contains(uri)) uri,
    };
    final nextCaps = <QudsCapability>[
      ...effectiveBase.capabilities,
      for (final grant in _capabilityGrants)
        if (!deniedNorm.contains(grant.name) &&
            !effectiveBase.capabilities.any((c) => c.name == grant.name))
          grant,
    ];
    return effectiveBase.copyWith(
      name: 'kernel:$id',
      allowedLibraries: nextAllowed,
      deniedLibraries: nextDenied,
      capabilities: nextCaps,
    );
  }

  /// Attaches all kernel host modules and the `host:kernel` reflection module
  /// to an existing [QudsSession].
  void attachToSession(
    QudsSession session, {
    Set<String> deniedCapabilities = const {},
  }) {
    final deniedNorm = {
      for (final d in deniedCapabilities) d.trim(),
    };
    session.registerHostModule(_buildReflectionModule());
    for (final mod in _modules.values) {
      if (deniedNorm.contains(mod.uri)) continue;
      session.registerHostModule(mod);
    }
  }

  /// Creates a new [QudsSession] pre-configured with this kernel's policy,
  /// host modules, and `host:kernel` reflection API.
  QudsSession createSession({
    QudsExecutionPolicy? policy,
    QudsWorkspace? workspace,
    bool allowTopLevelRebind = false,
    Set<String> deniedCapabilities = const {},
  }) {
    final session = QudsSession(
      policy: createPolicy(
        base: policy,
        deniedCapabilities: deniedCapabilities,
      ),
      projectWorkspace: workspace,
      allowTopLevelRebind: allowTopLevelRebind,
    );
    attachToSession(session, deniedCapabilities: deniedCapabilities);
    return session;
  }

  /// Creates a multi-cell [QudsNotebook] (MATLAB/Jupyter style) backed by this
  /// kernel's custom modules, handles, and execution policy.
  QudsNotebook createNotebook({
    String title = 'Quds Kernel Notebook',
    QudsExecutionPolicy? policy,
    QudsWorkspace? workspace,
    Set<String> deniedCapabilities = const {},
  }) =>
      QudsNotebook(
        title: title,
        session: createSession(
          policy: policy,
          workspace: workspace,
          allowTopLevelRebind: true,
          deniedCapabilities: deniedCapabilities,
        ),
      );

  /// Invokes a function or reads a constant from one of this kernel's modules
  /// (used by both in-process tools and the `QappIsolatedRunner` RPC bridge).
  Future<Object?> invokeModuleMember(
    String moduleUri,
    String memberName,
    List<Object?> positional,
    Map<String, Object?> named, {
    Set<String> deniedCapabilities = const {},
  }) async {
    final deniedNorm = {
      for (final d in deniedCapabilities) d.trim(),
    };
    if (deniedNorm.contains(moduleUri)) {
      throw StateError(
        'Permission denied: kernel module `$moduleUri` is disabled.',
      );
    }
    final mod = moduleUri == reflectionModuleUri
        ? _buildReflectionModule()
        : _modules[moduleUri];
    if (mod == null) {
      throw StateError(
        'Kernel `$id` has no registered host module `$moduleUri`.',
      );
    }
    if (!mod.exports.containsKey(memberName)) {
      throw StateError(
        'Kernel module `$moduleUri` does not export `$memberName`.',
      );
    }
    final member = mod.exports[memberName];
    if (member is QudsNativeFunction) {
      final reqCap = member.requiredCapability;
      if (reqCap != null && deniedNorm.contains(reqCap)) {
        throw StateError(
          'Permission denied: capability `$reqCap` is disabled for `$moduleUri::$memberName`.',
        );
      }
      final ctx = QudsCallContext(
        span: SourceSpan(1, 1, 1, file: '<kernel:$id>'),
        functionName: '$moduleUri::$memberName',
        emitOutput: (_) {},
        emitPrint: (_) {},
        invokeCallable: (_, __, ___, ____) async => null,
      );
      final rawResult = await member.callback(positional, named, ctx);
      return _encodeHandlesDeep(rawResult);
    }
    return _encodeHandlesDeep(member);
  }

  /// Releases all stored native handles cleanly.
  void dispose() {
    handles.clear();
  }

  QudsHostModule _buildReflectionModule() {
    final b = QudsHostModuleBuilder(
      reflectionModuleUri,
      description: 'Runtime reflection API for QudsKernel `$id`.',
    );
    b.function(
      'info',
      (_, __, ___) => <Object?, Object?>{
        'id': id,
        'version': version,
        'description': description,
        'modules': _modules.keys.toList(),
        'widgets': _widgets.keys.toList(),
        'capabilities': <Object?, Object?>{..._capabilities},
      },
      signature: 'info() -> Map',
      documentation:
          'Returns a summary map with kernel id, version, description, modules, widgets, and capabilities.',
      isSync: true,
    );
    b.function(
      'id',
      (_, __, ___) => id,
      signature: 'id() -> String',
      documentation: 'Returns the active host kernel identifier.',
      isSync: true,
    );
    b.function(
      'version',
      (_, __, ___) => version,
      signature: 'version() -> String',
      documentation: 'Returns the active host kernel semantic version.',
      isSync: true,
    );
    b.function(
      'modules',
      (_, __, ___) => _modules.keys.toList(),
      signature: 'modules() -> List<String>',
      documentation:
          'Lists all custom host module URIs provided by this kernel.',
      isSync: true,
    );
    b.function(
      'hasModule',
      (pos, named, _) {
        final uri = '${named['uri'] ?? (pos.isNotEmpty ? pos[0] : '')}';
        return uri == reflectionModuleUri || _modules.containsKey(uri);
      },
      signature: 'hasModule(uri: String) -> bool',
      documentation: 'Returns true if this kernel provides host module `uri`.',
      isSync: true,
    );
    b.function(
      'capabilities',
      (_, __, ___) => <Object?, Object?>{..._capabilities},
      signature: 'capabilities() -> Map<String, int>',
      documentation:
          'Returns the map of custom capabilities advertised by this kernel.',
      isSync: true,
    );
    b.function(
      'widgets',
      (_, __, ___) => _widgets.keys.toList(),
      signature: 'widgets() -> List<String>',
      documentation:
          'Lists all custom native display widget names registered by this kernel.',
      isSync: true,
    );
    b.function(
      'hasWidget',
      (pos, named, _) {
        final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : '')}';
        return _widgets.containsKey(name);
      },
      signature: 'hasWidget(name: String) -> bool',
      documentation:
          'Returns true if this kernel registers native display widget `name`.',
      isSync: true,
    );
    b.function(
      'hasHandle',
      (pos, named, _) {
        final raw = named['handle'] ?? (pos.isNotEmpty ? pos[0] : null);
        return handles.has(raw);
      },
      signature: 'hasHandle(handle: any) -> bool',
      documentation:
          'Checks whether an opaque host handle is still live in kernel memory.',
      isSync: true,
    );
    b.function(
      'releaseHandle',
      (pos, named, _) {
        final raw = named['handle'] ?? (pos.isNotEmpty ? pos[0] : null);
        return handles.release(raw);
      },
      signature: 'releaseHandle(handle: any) -> bool',
      documentation: 'Releases an opaque host handle from kernel memory.',
      isSync: true,
    );
    b.function(
      'handleCount',
      (_, __, ___) => handles.count,
      signature: 'handleCount() -> int',
      documentation: 'Returns the number of currently allocated host handles.',
      isSync: true,
    );
    return b.build();
  }

  static Object? _encodeHandlesDeep(Object? value) {
    if (value is QudsHostHandle) return value.toMap();
    if (value is List) {
      return [for (final item in value) _encodeHandlesDeep(item)];
    }
    if (value is Map) {
      return {
        for (final e in value.entries) e.key: _encodeHandlesDeep(e.value),
      };
    }
    return value;
  }
}

/// Fluent builder for constructing a standalone [QudsKernel].
class QudsKernelBuilder {
  QudsKernelBuilder(
    this.id, {
    this.version = '1.0.0',
    this.description = '',
  });

  final String id;
  final String version;
  final String description;

  final QudsHostHandleStore _handles = QudsHostHandleStore();
  final Map<String, QudsHostModule> _modules = {};
  final List<QudsWidgetDescriptor> _widgets = [];
  final Map<String, int> _capabilities = {};
  final List<QudsCapability> _capabilityGrants = [];
  final Map<String, Object?> _services = {};
  QudsExecutionPolicy _basePolicy = QudsExecutionPolicy.scientific();

  /// Direct access to the handle store during kernel construction.
  QudsHostHandleStore get handles => _handles;

  /// Registers a host service accessible by kernel modules and custom Flutter widgets.
  QudsKernelBuilder service<T>(String key, T instance) {
    _services[key] = instance;
    return this;
  }

  /// Sets the base [QudsExecutionPolicy] inherited by sessions spawned from this kernel.
  QudsKernelBuilder basePolicy(QudsExecutionPolicy policy) {
    _basePolicy = policy;
    return this;
  }

  /// Registers a prebuilt [QudsHostModule].
  QudsKernelBuilder module(QudsHostModule module) {
    _modules[module.uri] = module;
    _capabilities.putIfAbsent(module.uri, () => 1);
    return this;
  }

  /// Registers multiple prebuilt [QudsHostModule]s.
  QudsKernelBuilder modules(Iterable<QudsHostModule> modules) {
    for (final m in modules) {
      module(m);
    }
    return this;
  }

  /// Defines a [QudsHostModule] inline with access to [QudsKernelContext]
  /// (`ctx.handles`, `ctx.service<T>(...)`, `ctx.kernelId`).
  QudsKernelBuilder defineModule(
    String uri,
    void Function(QudsHostModuleBuilder b, QudsKernelContext ctx) build, {
    String? description,
  }) {
    final b = QudsHostModuleBuilder(uri, description: description);
    final ctx = QudsKernelContext(
      kernelId: id,
      kernelVersion: version,
      handles: _handles,
      services: _services,
    );
    build(b, ctx);
    return module(b.build());
  }

  /// Registers declarative metadata for a custom display widget supported by this kernel.
  QudsKernelBuilder widgetDescriptor(QudsWidgetDescriptor descriptor) {
    _widgets.add(descriptor);
    return this;
  }

  /// Advertises and optionally grants a kernel-level capability.
  QudsKernelBuilder capability(
    String name, {
    int apiVersion = 1,
    bool grantByDefault = true,
    Map<String, Object?> scope = const {},
    String? description,
  }) {
    _capabilities[name] = apiVersion;
    if (grantByDefault) {
      _capabilityGrants.add(
        QudsCapability(name, scope: scope, description: description),
      );
    }
    return this;
  }

  QudsKernel build() => QudsKernel._(
        id: id,
        version: version,
        description: description,
        modules: _modules,
        widgets: _widgets,
        handles: _handles,
        capabilities: _capabilities,
        capabilityGrants: _capabilityGrants,
        services: _services,
        basePolicy: _basePolicy,
      );
}

QudsHostModule _buildKernelReflectionStubModule(
  String kernelId,
  String kernelVersion,
) {
  final b = QudsHostModuleBuilder(
    QudsKernel.reflectionModuleUri,
    description: 'Runtime reflection API for QudsKernel `$kernelId`.',
  );
  b.function('info', (_, __, ___) => const <Object?, Object?>{},
      signature: 'info() -> Map');
  b.function('id', (_, __, ___) => kernelId, signature: 'id() -> String');
  b.function('version', (_, __, ___) => kernelVersion,
      signature: 'version() -> String');
  b.function('modules', (_, __, ___) => const <String>[],
      signature: 'modules() -> List<String>');
  b.function('hasModule', (_, __, ___) => false,
      signature: 'hasModule(uri: String) -> bool');
  b.function('capabilities', (_, __, ___) => const <Object?, Object?>{},
      signature: 'capabilities() -> Map<String, int>');
  b.function('widgets', (_, __, ___) => const <String>[],
      signature: 'widgets() -> List<String>');
  b.function('hasWidget', (_, __, ___) => false,
      signature: 'hasWidget(name: String) -> bool');
  b.function('hasHandle', (_, __, ___) => false,
      signature: 'hasHandle(handle: any) -> bool');
  b.function('releaseHandle', (_, __, ___) => false,
      signature: 'releaseHandle(handle: any) -> bool');
  b.function('handleCount', (_, __, ___) => 0,
      signature: 'handleCount() -> int');
  return b.build();
}
