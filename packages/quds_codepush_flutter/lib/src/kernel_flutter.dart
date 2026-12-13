import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'controller.dart';
import 'sdui_renderer.dart';

/// Rich context passed to native Flutter widgets registered in a
/// [QudsWidgetRegistry] or [QudsFlutterKernel].
///
/// Gives custom display widgets full access to:
/// - declarative `props` and nested `children` (`renderChild` / `renderChildren`)
/// - zero-copy host handles via `resolveHandle<T>(key)` (e.g., `Float64List`
///   waveforms, OpenGL textures, circuit graphs, DataFrames)
/// - typed host services via `service<T>(key)`
/// - interactive action dispatch back into Quds (`dispatch(action, payload)`)
class QudsWidgetContext {
  const QudsWidgetContext({
    required this.context,
    required this.name,
    required this.props,
    required this.children,
    required this.dispatch,
    required this.renderChild,
    this.kernel,
  });

  final BuildContext context;
  final String name;
  final Map<String, Object?> props;
  final List<Map<Object?, Object?>> children;
  final QudsSduiActionDispatcher dispatch;
  final Widget Function(Map<Object?, Object?> node) renderChild;
  final QudsKernel? kernel;

  /// Renders all declarative Quds child nodes using the active [QudsSduiRenderer].
  List<Widget> renderChildren() => [
        for (final child in children) renderChild(child),
      ];

  /// Zero-copy dereference of a [QudsHostHandle] stored at `props[key]`.
  ///
  /// Works seamlessly whether `props[key]` is a live [QudsHostHandle] (in-process)
  /// or its serialized handle map (across an isolated `.qapp` worker).
  T? resolveHandle<T>(String key) => kernel?.handles.get<T>(props[key]);

  /// Looks up a typed host service registered on the active [QudsKernel].
  T? service<T>(String key) => kernel?.service<T>(key);

  /// Reads a numeric prop as `double`, parsing numeric strings if needed.
  double? numProp(String key) {
    final v = props[key];
    if (v is num) return v.toDouble();
    return v is String ? double.tryParse(v) : null;
  }

  /// Reads an integer prop as `int`, parsing numeric strings if needed.
  int? intProp(String key) {
    final v = props[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return v is String ? int.tryParse(v) : null;
  }

  /// Reads a non-empty string prop.
  String? strProp(String key) {
    final v = props[key];
    if (v == null) return null;
    final s = '$v';
    return s.isEmpty ? null : s;
  }

  /// Reads a boolean prop with an optional [fallback].
  bool boolProp(String key, {bool fallback = false}) {
    final v = props[key];
    if (v is bool) return v;
    if (v is String) {
      final lower = v.toLowerCase();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return fallback;
  }
}

/// Builder signature for rich custom Flutter display widgets backed by a
/// [QudsWidgetRegistry] or [QudsFlutterKernel].
typedef QudsRichWidgetBuilder = Widget Function(QudsWidgetContext ctx);

/// Open, composable registry of native Flutter display widgets referenced by
/// Quds scripts via `ui.custom("name", ...)` or `ui.widget("name", ...)`.
///
/// Allows specialized projects (e.g., MATLAB/Simulink workbenches, CAD tools,
/// medical instrumentation) to supply rich domain-specific Flutter widgets
/// without modifying Quds core or `Quds Player`.
class QudsWidgetRegistry {
  QudsWidgetRegistry();

  final Map<String, QudsRichWidgetBuilder> _builders = {};
  final Map<String, QudsWidgetDescriptor> _descriptors = {};

  /// Registers a rich Flutter widget builder with optional schema [descriptor].
  QudsWidgetRegistry register(
    String name,
    QudsRichWidgetBuilder builder, {
    QudsWidgetDescriptor? descriptor,
  }) {
    final key = name.trim();
    if (key.isEmpty) {
      throw ArgumentError('Widget name must not be empty.');
    }
    _builders[key] = builder;
    if (descriptor != null) {
      _descriptors[key] = descriptor;
    } else {
      _descriptors.putIfAbsent(key, () => QudsWidgetDescriptor(name: key));
    }
    return this;
  }

  /// Registers a legacy [QudsCustomWidgetBuilder] inside this registry.
  QudsWidgetRegistry registerLegacy(
    String name,
    QudsCustomWidgetBuilder builder, {
    QudsWidgetDescriptor? descriptor,
  }) =>
      register(
        name,
        (ctx) => builder(ctx.context, ctx.props, ctx.dispatch),
        descriptor: descriptor,
      );

  /// Removes a previously registered widget by [name].
  bool unregister(String name) {
    final removed = _builders.remove(name) != null;
    _descriptors.remove(name);
    return removed;
  }

  /// Merges all widgets and descriptors from [other] into this registry.
  QudsWidgetRegistry merge(QudsWidgetRegistry other) {
    _builders.addAll(other._builders);
    _descriptors.addAll(other._descriptors);
    return this;
  }

  bool has(String name) => _builders.containsKey(name);

  List<String> get names => _builders.keys.toList()..sort();

  List<QudsWidgetDescriptor> get descriptors =>
      List<QudsWidgetDescriptor>.unmodifiable(_descriptors.values);

  QudsWidgetDescriptor? descriptorFor(String name) => _descriptors[name];

  /// Builds the registered widget for [ctx], or returns `null` if unregistered.
  Widget? build(QudsWidgetContext ctx) {
    final builder = _builders[ctx.name];
    return builder?.call(ctx);
  }
}

/// Complete Flutter Host Kernel pairing a pure-Dart [QudsKernel] (custom
/// `host:*` modules, zero-copy [QudsHostHandleStore], policies, capabilities)
/// with a [QudsWidgetRegistry] of custom native Flutter display widgets.
class QudsFlutterKernel {
  QudsFlutterKernel(
    this.kernel, {
    QudsWidgetRegistry? widgets,
  }) : widgets = widgets ?? QudsWidgetRegistry() {
    for (final d in this.widgets.descriptors) {
      kernel.registerWidgetDescriptor(d);
    }
  }

  final QudsKernel kernel;
  final QudsWidgetRegistry widgets;

  /// Registers a native Flutter display widget AND publishes its metadata
  /// descriptor onto [kernel] so `toSchema()` (`quds_kernel.json`) and
  /// `host:kernel.widgets()` automatically advertise it.
  QudsFlutterKernel registerWidget(
    String name,
    QudsRichWidgetBuilder builder, {
    QudsWidgetDescriptor? descriptor,
  }) {
    final resolved = descriptor ?? QudsWidgetDescriptor(name: name);
    widgets.register(name, builder, descriptor: resolved);
    kernel.registerWidgetDescriptor(resolved);
    return this;
  }

  /// Registers a legacy 3-argument custom Flutter widget builder.
  QudsFlutterKernel registerLegacyWidget(
    String name,
    QudsCustomWidgetBuilder builder, {
    QudsWidgetDescriptor? descriptor,
  }) {
    final resolved = descriptor ?? QudsWidgetDescriptor(name: name);
    widgets.registerLegacy(name, builder, descriptor: resolved);
    kernel.registerWidgetDescriptor(resolved);
    return this;
  }

  /// Creates a [QudsSduiRenderer] wired to this kernel's [widgets] and
  /// zero-copy handle store.
  QudsSduiRenderer createRenderer({
    required QudsSduiActionDispatcher onAction,
    Widget? topOverlay,
    Map<String, QudsCustomWidgetBuilder> extraCustomWidgets = const {},
  }) =>
      QudsSduiRenderer(
        onAction: onAction,
        customWidgets: extraCustomWidgets,
        widgetRegistry: widgets,
        kernel: kernel,
        topOverlay: topOverlay,
      );

  /// Creates a [QudsSession] pre-bound to this kernel's modules and policy.
  QudsSession createSession({
    QudsExecutionPolicy? policy,
    QudsWorkspace? workspace,
    bool allowTopLevelRebind = false,
    Set<String> deniedCapabilities = const {},
  }) =>
      kernel.createSession(
        policy: policy,
        workspace: workspace,
        allowTopLevelRebind: allowTopLevelRebind,
        deniedCapabilities: deniedCapabilities,
      );

  /// Creates a multi-cell [QudsNotebook] backed by this kernel.
  QudsNotebook createNotebook({
    String title = 'Quds Kernel Notebook',
    QudsExecutionPolicy? policy,
    QudsWorkspace? workspace,
    Set<String> deniedCapabilities = const {},
  }) =>
      kernel.createNotebook(
        title: title,
        policy: policy,
        workspace: workspace,
        deniedCapabilities: deniedCapabilities,
      );

  /// Creates a [QudsCodePushController] running OTA screens against this kernel.
  QudsCodePushController createController({
    required QudsCodePushConfig config,
    Map<String, QudsHostActionHandler> hostActions = const {},
    QudsCodePushStorage? storage,
    QudsCodePushTransport? transport,
    QudsExecutionPolicy? policy,
  }) =>
      QudsCodePushController(
        config: config,
        hostActions: hostActions,
        storage: storage,
        transport: transport,
        policy: policy,
        kernel: kernel,
      );

  /// Exports the full `quds_kernel.json` schema including all registered
  /// host modules and native Flutter custom widget descriptors.
  QudsKernelSchema toSchema() => kernel.toSchema();

  /// Releases all host handles owned by the underlying [QudsKernel].
  void dispose() => kernel.dispose();
}

/// Drop-in Flutter widget that boots and interactively hosts any Quds script
/// or multi-file [QudsWorkspace] directly inside a custom [QudsFlutterKernel].
///
/// Ideal for standalone projects (e.g. a MATLAB/Signal Analysis workbench)
/// that embed Quds as their domain scripting + declarative UI engine without
/// depending on `Quds Player` or an OTA server.
class QudsKernelHostView extends StatefulWidget {
  const QudsKernelHostView({
    super.key,
    required this.flutterKernel,
    this.source,
    this.workspace,
    this.entryFile = 'main.quds',
    this.initialState = const {},
    this.policy,
    this.extraCustomWidgets = const {},
    this.loadingBuilder,
    this.errorBuilder,
    this.onActionDispatched,
  }) : assert(
          source != null || workspace != null,
          'Provide either `source` or `workspace` to QudsKernelHostView.',
        );

  final QudsFlutterKernel flutterKernel;
  final String? source;
  final QudsWorkspace? workspace;
  final String entryFile;
  final Map<String, Object?> initialState;
  final QudsExecutionPolicy? policy;
  final Map<String, QudsCustomWidgetBuilder> extraCustomWidgets;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext context, String error)? errorBuilder;
  final void Function(String action, Map<String, Object?> payload)?
      onActionDispatched;

  @override
  State<QudsKernelHostView> createState() => _QudsKernelHostViewState();
}

class _QudsKernelHostViewState extends State<QudsKernelHostView> {
  QudsSession? _session;
  late Map<String, Object?> _state;
  Map<Object?, Object?>? _tree;
  String? _error;
  bool _loading = true;
  int _bootGeneration = 0;

  @override
  void initState() {
    super.initState();
    _state = Map<String, Object?>.from(widget.initialState);
    unawaited(_boot());
  }

  @override
  void didUpdateWidget(covariant QudsKernelHostView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flutterKernel != widget.flutterKernel ||
        oldWidget.source != widget.source ||
        oldWidget.workspace != widget.workspace ||
        oldWidget.entryFile != widget.entryFile) {
      _state = Map<String, Object?>.from(widget.initialState);
      unawaited(_boot());
    }
  }

  Future<void> _boot() async {
    final gen = ++_bootGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    final prev = _session;
    _session = null;
    if (prev != null) {
      await prev.dispose();
    }

    final entrySource =
        widget.source ?? widget.workspace?.readFile(widget.entryFile);
    if (entrySource == null) {
      if (mounted && gen == _bootGeneration) {
        setState(() {
          _loading = false;
          _error = 'Entry script "${widget.entryFile}" not found in workspace.';
        });
      }
      return;
    }

    final session = widget.flutterKernel.createSession(
      policy: widget.policy,
      workspace: widget.workspace,
      allowTopLevelRebind: true,
    );

    try {
      final loadRes = await session.run(entrySource, file: widget.entryFile);
      if (!loadRes.succeeded) {
        await session.dispose();
        if (mounted && gen == _bootGeneration) {
          setState(() {
            _loading = false;
            _error = '${loadRes.error}';
          });
        }
        return;
      }

      if (session.workspace.containsKey('initState')) {
        final initRes = await session.run(
          'initState()',
          file: '__kernel_host__#initState',
        );
        if (initRes.succeeded && initRes.value is Map) {
          _state = _fromQudsMap(initRes.value as Map)..addAll(_state);
        }
      }

      final rendered = await _evaluateRender(session, _state);
      if (!mounted || gen != _bootGeneration) {
        await session.dispose();
        return;
      }
      _session = session;
      setState(() {
        _tree = rendered;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      await session.dispose();
      if (mounted && gen == _bootGeneration) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Future<Map<Object?, Object?>> _evaluateRender(
    QudsSession session,
    Map<String, Object?> state,
  ) async {
    if (!session.workspace.containsKey('render')) {
      throw StateError(
        'Script "${widget.entryFile}" must define `render(state: Map) -> Map:`.',
      );
    }
    session.setVariable('__kh_state', _toQudsMap(state));
    final res = await session.run(
      'render(__kh_state)',
      file: '__kernel_host__#render',
    );
    if (!res.succeeded) {
      throw StateError('${res.error}');
    }
    if (res.value is! Map) {
      throw StateError(
        'render(state) must return a UI Map, got ${res.value.runtimeType}.',
      );
    }
    return Map<Object?, Object?>.from(res.value as Map);
  }

  Future<void> _handleAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    widget.onActionDispatched?.call(action, payload);
    final session = _session;
    if (session == null) return;
    try {
      if (session.workspace.containsKey('onAction')) {
        session.setVariable('__kh_action', action);
        session.setVariable('__kh_state', _toQudsMap(_state));
        session.setVariable('__kh_payload', _toQudsMap(payload));
        final actionRes = await session.run(
          'onAction(__kh_action, __kh_state, __kh_payload)',
          file: '__kernel_host__#onAction',
        );
        if (!actionRes.succeeded) {
          throw StateError('${actionRes.error}');
        }
        if (actionRes.value is Map) {
          _state = _fromQudsMap(actionRes.value as Map);
        }
      } else if (payload.isNotEmpty) {
        _state = {..._state, ...payload};
      }
      final nextTree = await _evaluateRender(session, _state);
      if (mounted) {
        setState(() {
          _tree = nextTree;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
        });
      }
    }
  }

  static Map<Object?, Object?> _toQudsMap(Map<String, Object?> src) =>
      <Object?, Object?>{
        for (final e in src.entries) e.key: e.value,
      };

  static Map<String, Object?> _fromQudsMap(Map src) => <String, Object?>{
        for (final e in src.entries) '${e.key}': e.value,
      };

  @override
  void dispose() {
    _bootGeneration++;
    final s = _session;
    _session = null;
    if (s != null) {
      unawaited(s.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _tree == null) {
      return widget.loadingBuilder?.call(context) ??
          const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && _tree == null) {
      return widget.errorBuilder?.call(context, _error!) ??
          Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            ),
          );
    }
    final tree = _tree;
    if (tree == null) {
      return const SizedBox.shrink();
    }
    final renderer = widget.flutterKernel.createRenderer(
      onAction: _handleAction,
      extraCustomWidgets: widget.extraCustomWidgets,
    );
    return renderer.render(context, tree);
  }
}
