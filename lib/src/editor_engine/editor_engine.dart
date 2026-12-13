/// Pure-Dart embedded Quds Code Editor Engine (`QudsEditorEngine`).
///
/// Provides syntax & semantic highlighting, official Quds formatting, live
/// syntax + policy-aware diagnostics with quick fixes, context-aware
/// autocomplete (including live `QudsSession` workspace, `quds:*` SDKs,
/// `::sections`, `quds:viz`, and custom `QudsHostModule`s), hover docs,
/// signature help, document outline, folding, and indentation-aware editing.
///
/// Zero `dart:io` or Flutter dependencies — works on Flutter Desktop/Mobile/Web
/// and Dart VM/CLI without affecting `quds lsp` or desktop editor extensions.
library;

import '../ast.dart';
import '../format.dart';
import '../interpreter/audio_module.dart';
import '../interpreter/dart_stdlib_bridge.dart';
import '../interpreter/data_module.dart';
import '../interpreter/decorators_module.dart';
import '../interpreter/engine3d_module.dart';
import '../interpreter/environment.dart';
import '../interpreter/game_module.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/kernel.dart';
import '../interpreter/pen_module.dart';
import '../interpreter/physics_module.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/ui_module.dart';
import '../interpreter/values.dart';
import '../interpreter/viz_module.dart';
import '../interpreter/workspace.dart';
import '../keyword_docs_data.dart';
import '../lexer.dart';
import '../library_uri.dart';
import '../loop_context_docs.dart';
import '../parser.dart';
import '../sdk_sources.dart';
import '../walk.dart';
import 'editor_source_utils.dart';
import 'highlighter.dart';
import 'live_static_analyzer.dart';
import 'models.dart';
import 'sdk_catalog.dart';

/// Embedded language & code-editing engine designed to pair with [QudsSession]
/// or a standalone [QudsKernel].
class QudsEditorEngine {
  QudsEditorEngine({
    this.session,
    QudsExecutionPolicy? policy,
    List<QudsHostModule> hostModules = const [],
    QudsWorkspace? workspace,
    QudsKernel? kernel,
    QudsKernelSchema? kernelSchema,
  })  : _explicitPolicy = policy,
        _explicitHostModules = List<QudsHostModule>.from(hostModules),
        _explicitWorkspace = workspace,
        _explicitKernel = kernel,
        _explicitKernelSchema = kernelSchema;

  /// Creates an editor engine pre-bound to a custom [QudsKernel]'s modules,
  /// policy, and custom display widget schema.
  factory QudsEditorEngine.fromKernel(
    QudsKernel kernel, {
    QudsSession? session,
    QudsWorkspace? workspace,
    QudsExecutionPolicy? policy,
  }) =>
      QudsEditorEngine(
        session: session,
        workspace: workspace,
        policy: policy,
        kernel: kernel,
      );

  /// Optional live session for workspace autocomplete, active policy, and host modules.
  final QudsSession? session;
  final QudsExecutionPolicy? _explicitPolicy;
  final List<QudsHostModule> _explicitHostModules;
  final QudsWorkspace? _explicitWorkspace;
  final QudsKernel? _explicitKernel;
  final QudsKernelSchema? _explicitKernelSchema;

  String? _cachedWorkspaceKernelJson;
  QudsKernelSchema? _cachedWorkspaceKernelSchema;
  final Map<
      (QudsWorkspace, String, String),
      ({
        Map<String, String> depSources,
        List<QudsCompletionItem> items,
      })> _workspaceSymbolCache = {};

  QudsExecutionPolicy? get _effectivePolicy =>
      _explicitPolicy ?? session?.policy ?? _explicitKernel?.createPolicy();

  QudsWorkspace? get _effectiveWorkspace =>
      _explicitWorkspace ?? session?.projectWorkspace;

  /// Resolves the active external [QudsKernelSchema] from explicit parameters,
  /// an attached [QudsKernel], or a `quds_kernel.json` file in the workspace.
  QudsKernelSchema? get effectiveKernelSchema {
    if (_explicitKernelSchema != null) return _explicitKernelSchema;
    if (_explicitKernel != null) return _explicitKernel.toSchema();
    final ws = _effectiveWorkspace;
    if (ws == null) return null;
    final raw = ws.readFile(QudsKernelSchema.defaultFileName);
    if (raw == null || raw.trim().isEmpty) return null;
    if (raw == _cachedWorkspaceKernelJson) {
      return _cachedWorkspaceKernelSchema;
    }
    _cachedWorkspaceKernelJson = raw;
    _cachedWorkspaceKernelSchema = QudsKernelSchema.tryFromJsonString(raw);
    return _cachedWorkspaceKernelSchema;
  }

  static final List<QudsHostModule> _cachedBuiltInHostModules = [
    buildQudsVizModule(),
    buildQudsDecoratorsModule(),
    buildQudsPhysicsModule(),
    buildQudsEngine3DModule(),
    buildQudsGameModule(),
    buildQudsAudioModule(),
    buildQudsDataModule(),
    buildQudsPenModule(),
    buildQudsUiModule(),
  ];

  List<QudsHostModule> get _effectiveHostModules {
    final byUri = <String, QudsHostModule>{
      for (final m in _cachedBuiltInHostModules) m.uri: m,
    };
    final schema = effectiveKernelSchema;
    if (schema != null) {
      for (final m in schema.toStubHostModules()) {
        byUri[m.uri] = m;
      }
    }
    if (_explicitKernel != null) {
      for (final m in _explicitKernel.modules) {
        byUri[m.uri] = m;
      }
    }
    if (session != null) {
      for (final m in session!.hostModules) {
        byUri[m.uri] = m;
      }
    }
    for (final m in _explicitHostModules) {
      byUri[m.uri] = m;
    }
    return byUri.values.toList();
  }

  /// Produces ordered UTF-16 syntax & semantic highlight spans for [source].
  List<QudsHighlightSpan> highlight(String source) =>
      highlightQudsSource(source);

  /// Formats [source] using the official Quds formatter (`formatQuds`).
  String format(
    String source, {
    int indent = 2,
    int width = 80,
    bool singleLineIf = true,
  }) =>
      formatQuds(
        source,
        indent: indent,
        width: width,
        singleLineIf: singleLineIf,
      );

  /// Analyzes [source] for syntax errors, policy violations, semantic warnings,
  /// document outline symbols, highlights, and foldable block ranges.
  QudsEditorAnalysis analyze(
    String source, {
    String file = '<editor>',
    bool includeWarnings = false,
  }) {
    final highlights = highlight(source);
    final diagnostics = <QudsEditorDiagnostic>[];
    final symbols = <QudsDocumentSymbol>[];
    final foldRanges = _computeFoldRanges(source);
    final lineStarts = _computeLineStarts(source);

    Program? program;
    var validSyntax = true;

    final parsed = tryParseQudsSourceDetailed(source, file, partial: true);
    if (parsed.fatalError != null) {
      validSyntax = false;
      diagnostics.add(_fromCompilerException(
        parsed.fatalError!,
        source,
        lineStarts,
      ));
    } else {
      program = parsed.program;
      if (parsed.parserErrors.isNotEmpty) {
        validSyntax = false;
        for (final err in parsed.parserErrors) {
          diagnostics.add(_fromCompilerException(err, source, lineStarts));
        }
      }
    }

    if (program != null) {
      _extractSymbols(program.statements, symbols);
      _runPolicyAndStaticChecks(
        program.statements,
        source,
        lineStarts,
        diagnostics,
        file: file,
        includeWarnings: includeWarnings,
      );
    }

    return QudsEditorAnalysis(
      highlights: highlights,
      diagnostics: diagnostics,
      symbols: symbols,
      foldRanges: foldRanges,
      validSyntax: validSyntax &&
          !diagnostics.any((d) => d.severity == QudsDiagnosticSeverity.error),
    );
  }

  /// Context-aware autocomplete at a 0-based UTF-16 [offset] in [source].
  List<QudsCompletionItem> completeAt(
    String source,
    int offset, {
    String? file,
  }) {
    final clamped = offset.clamp(0, source.length);
    final before = source.substring(0, clamped);
    final lineStart = before.lastIndexOf('\n') + 1;
    final currentLine = before.substring(lineStart);

    // 1. `use <uri>` import & `::section` completion (including `^.` parent paths)
    final useMatch = RegExp(r'^\s*(?:use|export)\s+([A-Za-z0-9_:/.\^-]*)$')
        .firstMatch(currentLine);
    if (useMatch != null) {
      return _completeImport(useMatch.group(1)!, file: file);
    }

    // 2. `@decorator` / `@annotation` completion
    final atMatch = RegExp(r'@([A-Za-z0-9_.]*)$').firstMatch(currentLine);
    if (atMatch != null) {
      final raw = _completeDecorator(source, atMatch.group(1)!);
      final withAtLen = atMatch.group(0)!.length;
      final afterAtLen = atMatch.group(1)!.length;
      return [
        for (final item in raw)
          item.replaceLength != null
              ? item
              : item.withReplaceLength(
                  item.insertText.startsWith('@') ? withAtLen : afterAtLen,
                ),
      ];
    }

    // 2b. String-literal completions: custom widgets, live `assets/`, `sfx("...")`, `preset: "..."`
    final widgetMatch = RegExp(
      r'\b(?:custom|widget|component|hasWidget|undefineWidget)\s*\(\s*(?:name\s*:\s*)?"([^"]*)$',
    ).firstMatch(currentLine);
    if (widgetMatch != null) {
      final typed = widgetMatch.group(1)!;
      final widgetItems = _completeCustomWidgetName(source, typed);
      if (widgetItems.isNotEmpty) {
        return [
          for (final item in widgetItems)
            item.replaceLength != null
                ? item
                : item.withReplaceLength(typed.length),
        ];
      }
    }
    final sfxMatch = RegExp(r'\bsfx\s*\(\s*"([^"]*)$').firstMatch(currentLine);
    if (sfxMatch != null) {
      final typed = sfxMatch.group(1)!;
      return [
        for (final item in _completeSfxName(typed))
          item.replaceLength != null
              ? item
              : item.withReplaceLength(typed.length),
      ];
    }
    final presetMatch =
        RegExp(r'\bpreset\s*:\s*"([^"]*)$').firstMatch(currentLine);
    if (presetMatch != null) {
      final typed = presetMatch.group(1)!;
      return [
        for (final item in _completePresetName(typed))
          item.replaceLength != null
              ? item
              : item.withReplaceLength(typed.length),
      ];
    }
    final assetMatch = RegExp(
      r'(?:(?:texture|image|src|path|file|loadText|loadJson|loadCsv|loadBytes)\s*[:(]\s*"([^"]*)|"(assets/[^"]*))$',
    ).firstMatch(currentLine);
    if (assetMatch != null) {
      final typedAsset = assetMatch.group(1) ?? assetMatch.group(2) ?? '';
      final imagesOnly = RegExp(r'(?:texture|image)\s*:').hasMatch(currentLine);
      final assetItems = _completeAssetPath(typedAsset, imagesOnly: imagesOnly);
      if (assetItems.isNotEmpty) {
        return [
          for (final item in assetItems)
            item.replaceLength != null
                ? item
                : item.withReplaceLength(typedAsset.length),
        ];
      }
    }

    // 3. Member completion after `.` or `?.`
    final memberMatch =
        RegExp(r'([A-Za-z_\$][A-Za-z0-9_]*)\??\.([A-Za-z0-9_]*)$')
            .firstMatch(currentLine);
    if (memberMatch != null) {
      final receiver = memberMatch.group(1)!;
      final prefix = memberMatch.group(2)!;
      return [
        for (final item
            in _completeMember(source, receiver, prefix, file: file))
          item.replaceLength != null
              ? item
              : item.withReplaceLength(prefix.length),
      ];
    }

    // 4. General identifier / keyword / workspace / imported symbol completion
    final wordMatch =
        RegExp(r'([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(currentLine);
    final prefix = wordMatch?.group(1) ?? '';
    return [
      for (final item in _completeGeneral(source, prefix, file: file))
        item.replaceLength != null
            ? item
            : item.withReplaceLength(prefix.length),
    ];
  }

  List<QudsCompletionItem> _completeAssetPath(
    String typed, {
    bool imagesOnly = false,
  }) {
    final ws = _effectiveWorkspace;
    if (ws == null) return const [];
    final lower = typed.toLowerCase();
    final items = <QudsCompletionItem>[];
    final paths = <String>{
      ...ws.files.keys,
      ...ws.binaryAssets.keys,
    }.toList()
      ..sort();
    for (final p in paths) {
      if (!p.startsWith('assets/') && !lower.startsWith(p.toLowerCase())) {
        continue;
      }
      final pl = p.toLowerCase();
      final isImg = pl.endsWith('.png') ||
          pl.endsWith('.jpg') ||
          pl.endsWith('.jpeg') ||
          pl.endsWith('.bmp') ||
          pl.endsWith('.webp') ||
          pl.endsWith('.svg');
      if (imagesOnly && !isImg) continue;
      if (pl.contains(lower) || lower.isEmpty) {
        items.add(QudsCompletionItem(
          label: p,
          insertText: p,
          kind: QudsCompletionKind.snippet,
          detail: isImg ? 'Image asset' : 'Workspace asset',
          documentation: 'Workspace resource `$p`.',
          sortPriority: isImg ? 5 : 12,
        ));
      }
    }
    return items;
  }

  List<QudsCompletionItem> _completeCustomWidgetName(
      String source, String typed) {
    final lower = typed.toLowerCase();
    final items = <QudsCompletionItem>[];
    final seen = <String>{};

    // 1. Host kernel widget descriptors (from QudsKernel / quds_kernel.json)
    final schema = effectiveKernelSchema;
    if (schema != null) {
      for (final widget in schema.widgets) {
        if (widget.name.toLowerCase().startsWith(lower) &&
            seen.add(widget.name)) {
          final propsDoc = widget.props.isEmpty
              ? ''
              : '\nProps: ${widget.props.map((p) => '${p.name}: ${p.type}${p.required ? '' : '?'}').join(', ')}';
          final childDoc =
              widget.acceptsChildren ? '\nAccepts `children: [...]`.' : '';
          final desc = widget.description.isNotEmpty
              ? widget.description
              : '${schema.kernelId} custom widget';
          items.add(QudsCompletionItem(
            label: widget.name,
            insertText: widget.name,
            kind: QudsCompletionKind.classType,
            detail: desc,
            documentation:
                'Kernel widget `${widget.name}` (${schema.kernelId})${widget.description.isNotEmpty ? ' — ${widget.description}' : ''}$propsDoc$childDoc',
            sortPriority: 4,
          ));
        }
      }
    }

    // 2. Pure-Quds package widgets declared via `ui.defineWidget("name", ...)`
    final defineRe = RegExp(
      r'\bdefineWidget\s*\(\s*(?:name\s*:\s*)?"([^"]+)"',
    );
    void scanSource(String text, String origin) {
      for (final m in defineRe.allMatches(text)) {
        final name = m.group(1)!;
        if (name.toLowerCase().startsWith(lower) && seen.add(name)) {
          items.add(QudsCompletionItem(
            label: name,
            insertText: name,
            kind: QudsCompletionKind.classType,
            detail: 'Quds custom widget ($origin)',
            documentation:
                'Package-defined Quds widget `"$name"` registered with `ui.defineWidget` in `$origin`.',
            sortPriority: 6,
          ));
        }
      }
    }

    scanSource(source, 'current file');
    final ws = _effectiveWorkspace;
    if (ws != null) {
      for (final path in ws.listFiles()) {
        if (!path.endsWith('.quds')) continue;
        final content = ws.readFile(path);
        if (content != null && content.contains('defineWidget')) {
          scanSource(content, path);
        }
      }
    }

    return items;
  }

  List<QudsCompletionItem> _completeSfxName(String typed) {
    final lower = typed.toLowerCase();
    const sfxCatalog = <(String, String)>[
      ('jump', 'Upward jump whoosh / قفز'),
      ('coin', 'Bright collectible chime / عملة'),
      ('hit', 'Impact thud / اصطدام'),
      ('laser', 'Sci-fi laser zap / ليزر'),
      ('explosion', 'Explosion rumble / انفجار'),
      ('powerup', 'Rising power-up arpeggio / ترقية'),
      ('levelup', 'Victory fanfare / مستوى جديد'),
      ('success', 'Completion chime / نجاح'),
      ('click', 'Crisp UI tap / نقرة'),
      ('pop', 'Bubble pop / فرقعة'),
      ('bounce', 'Elastic spring bounce / ارتداد'),
      ('whoosh', 'Fast air swoosh / اندفاع'),
    ];
    return [
      for (final (name, desc) in sfxCatalog)
        if (name.startsWith(lower))
          QudsCompletionItem(
            label: name,
            insertText: name,
            kind: QudsCompletionKind.constant,
            detail: desc,
            documentation: 'Built-in procedural SFX "$name" — $desc',
            sortPriority: 8,
          ),
    ];
  }

  List<QudsCompletionItem> _completePresetName(String typed) {
    final lower = typed.toLowerCase();
    const presets = <(String, String)>[
      ('sky', 'Bright blue sky gradient / سماء مشرقة'),
      ('outdoor', 'Daylight outdoor 3D sun & sky / نهار خارجي'),
      ('night', 'Starry midnight theme / ليلي'),
      ('neon', 'Dark neon arcade theme / نيون'),
      ('cyber', 'Cyberpunk 3D arena lighting / سايبر'),
      ('space', 'Deep space cosmos / فضاء'),
      ('table', 'Warm tabletop wood & felt / طاولة ألعاب'),
      ('sunset', 'Warm golden sunset / غروب'),
      ('desert', 'Sunny canyon desert / صحراء'),
      ('forest', 'Lush emerald forest / غابة'),
      ('paper', 'Clean light notebook canvas / ورقي فاتح'),
      ('studio', 'Neutral soft studio lighting / استوديو'),
    ];
    return [
      for (final (name, desc) in presets)
        if (name.startsWith(lower))
          QudsCompletionItem(
            label: name,
            insertText: name,
            kind: QudsCompletionKind.constant,
            detail: desc,
            documentation: 'Built-in scene preset "$name" — $desc',
            sortPriority: 8,
          ),
    ];
  }

  List<QudsCompletionItem> _completeDecorator(String source, String typed) {
    final lower = typed.toLowerCase();
    final items = <QudsCompletionItem>[];
    final seen = <String>{};

    void addItem(String label, String insertText, String detail,
        {int priority = 20}) {
      if (label.toLowerCase().startsWith(lower) && seen.add(label)) {
        items.add(QudsCompletionItem(
          label: label,
          insertText: insertText,
          kind: QudsCompletionKind.function,
          detail: detail,
          documentation: detail,
          sortPriority: priority,
        ));
      }
    }

    // User-declared `decorator name(...)` in current file
    for (final m in RegExp(
            r'^\s*decorator\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)',
            multiLine: true)
        .allMatches(source)) {
      final name = m.group(1)!;
      final params = m.group(2)!.trim();
      addItem(name, name, 'decorator $name($params)', priority: 5);
    }

    // Built-in `quds:game`, `quds:viz`, `quds:engine3d`, `quds:decorators` & `quds:web`
    for (final entry in const [
      (
        'game.once',
        'game.once',
        'Run game setup once on first frame (quds:game)'
      ),
      (
        'game.on',
        'game.on("jump", caption: "⬆️ قفز")',
        'Bind button handler (quds:game)'
      ),
      (
        'game.every',
        'game.every(1.5)',
        'Run handler periodically every N seconds (quds:game)'
      ),
      ('game.loop', 'game.loop', 'Run game update every frame (quds:game)'),
      (
        'game.state',
        'game.state',
        'Persistent reactive game state (quds:game)'
      ),
      ('viz.once', 'viz.once', 'Run 2D setup once on first frame (quds:viz)'),
      (
        'viz.on',
        'viz.on("action", caption: "⚡ تنفيذ")',
        'Bind 2D button handler (quds:viz)'
      ),
      ('viz.loop', 'viz.loop', 'Run 2D update every frame (quds:viz)'),
      ('viz.state', 'viz.state', 'Persistent reactive 2D state (quds:viz)'),
      (
        'e3d.once',
        'e3d.once',
        'Run 3D setup once on first frame (quds:engine3d)'
      ),
      (
        'e3d.on',
        'e3d.on("jump", caption: "⬆️ قفز")',
        'Bind 3D button handler (quds:engine3d)'
      ),
      ('e3d.loop', 'e3d.loop', 'Run 3D update every frame (quds:engine3d)'),
      (
        'e3d.state',
        'e3d.state',
        'Persistent reactive 3D state (quds:engine3d)'
      ),
      (
        'dec.memo',
        'dec.memo',
        'Memoize function/method results (quds:decorators)'
      ),
      (
        'dec.cache',
        'dec.cache(maxSize: 128)',
        'LRU cache decorator (quds:decorators)'
      ),
      (
        'dec.retry',
        'dec.retry(3)',
        'Retry failing call up to N times (quds:decorators)'
      ),
      (
        'dec.timed',
        'dec.timed',
        'Measure execution time in ms (quds:decorators)'
      ),
      (
        'dec.throttle',
        'dec.throttle(100)',
        'Throttle calls faster than N ms (quds:decorators)'
      ),
      (
        'dec.once',
        'dec.once',
        'Run function once and cache result (quds:decorators)'
      ),
      (
        'dec.logCall',
        'dec.logCall',
        'Log arguments and return value (quds:decorators)'
      ),
      (
        'dec.singleton',
        'dec.singleton',
        'Singleton class decorator (quds:decorators)'
      ),
      (
        'dec.clamp',
        'dec.clamp(0, 100)',
        'Clamp numeric field to [min, max] (quds:decorators)'
      ),
      (
        'dec.range',
        'dec.range(0, 100)',
        'Validate numeric field range (quds:decorators)'
      ),
      (
        'dec.nonEmpty',
        'dec.nonEmpty',
        'Reject null/empty field values (quds:decorators)'
      ),
      (
        'dec.trimmed',
        'dec.trimmed',
        'Trim whitespace on String fields (quds:decorators)'
      ),
      (
        'dec.observable',
        'dec.observable((oldVal, newVal) -> ...)',
        'Run callback when field changes (quds:decorators)'
      ),
      (
        'web.get',
        'web.get("/api/")',
        'Register HTTP GET route handler (quds:web)'
      ),
      (
        'web.post',
        'web.post("/api/")',
        'Register HTTP POST route handler (quds:web)'
      ),
      (
        'web.put',
        'web.put("/api/")',
        'Register HTTP PUT route handler (quds:web)'
      ),
      (
        'web.patch',
        'web.patch("/api/")',
        'Register HTTP PATCH route handler (quds:web)'
      ),
      (
        'web.delete',
        'web.delete("/api/")',
        'Register HTTP DELETE route handler (quds:web)'
      ),
      (
        'web.controller',
        'web.controller("/api/")',
        'Mount class methods as HTTP routes (quds:web)'
      ),
      ('web.auth', 'web.auth', 'Require authenticated session/role (quds:web)'),
      (
        'web.requireFields',
        'web.requireFields(["field"])',
        'Validate required request inputs (quds:web)'
      ),
      ('Json', 'Json', 'Compile-time JSON serialization annotation'),
      (
        'JsonKey',
        'JsonKey(name: "")',
        'Compile-time JSON field rename/ignore annotation'
      ),
      (
        'Reflectable',
        'Reflectable',
        'Compile-time reflection metadata annotation'
      ),
      ('deprecated', 'deprecated', 'Compile-time deprecation annotation'),
    ]) {
      addItem(entry.$1, entry.$2, entry.$3);
    }

    items.sort((a, b) {
      final p = a.sortPriority.compareTo(b.sortPriority);
      return p != 0 ? p : a.label.compareTo(b.label);
    });
    return items;
  }

  /// Convenience wrapper accepting 1-based [line] and [column].
  List<QudsCompletionItem> completeAtLineColumn(
    String source,
    int line,
    int column, {
    String? file,
  }) =>
      completeAt(source, _offsetForLineColumn(source, line, column),
          file: file);

  /// Returns hover documentation for the symbol at UTF-16 [offset], if any.
  QudsHoverInfo? hoverAt(String source, int offset, {String? file}) {
    if (source.isEmpty) return null;
    final clamped = offset.clamp(0, source.length);

    // Check quoted custom widget name from active kernel schema (e.g. "signal:scope")
    final schema = effectiveKernelSchema;
    if (schema != null && schema.widgets.isNotEmpty) {
      final lineStart =
          source.lastIndexOf('\n', clamped > 0 ? clamped - 1 : 0) + 1;
      final nextNl = source.indexOf('\n', clamped);
      final lineEnd = nextNl == -1 ? source.length : nextNl;
      final lineText = source.substring(lineStart, lineEnd);
      final localPos = clamped - lineStart;
      final qStart = lineText.lastIndexOf('"', localPos > 0 ? localPos - 1 : 0);
      final qEnd = qStart >= 0 ? lineText.indexOf('"', qStart + 1) : -1;
      if (qStart >= 0 &&
          qEnd > qStart &&
          localPos > qStart &&
          localPos <= qEnd) {
        final quoted = lineText.substring(qStart + 1, qEnd);
        final widget = schema.findWidget(quoted);
        if (widget != null) {
          final propSummary = widget.props.isEmpty
              ? ''
              : '\n\nProps:\n${widget.props.map((p) => '- `${p.name}` (`${p.type}`${p.required ? ', required' : ''})${p.documentation != null ? ': ${p.documentation}' : ''}').join('\n')}';
          final docHeader = widget.description.isNotEmpty
              ? widget.description
              : 'Custom display widget provided by kernel `${schema.kernelId}`.';
          return QudsHoverInfo(
            title: widget.name,
            signature:
                'custom widget "${widget.name}" (${schema.kernelId} ${schema.kernelVersion})',
            documentation: '$docHeader$propSummary',
            startOffset: lineStart + qStart + 1,
            endOffset: lineStart + qEnd,
          );
        }
      }
    }

    final bounds = _wordRangeAt(source, clamped);
    if (bounds == null) return null;
    final word = source.substring(bounds.$1, bounds.$2);

    // Check `$.member`
    if (bounds.$1 >= 2 && source.substring(bounds.$1 - 2, bounds.$1) == r'$.') {
      final doc = loopContextDocs[word];
      if (doc != null) {
        return QudsHoverInfo(
          title: '\$.$word',
          signature: '\$.$word',
          documentation: doc,
          startOffset: bounds.$1,
          endOffset: bounds.$2,
        );
      }
    }

    // Check `prefix.member` (e.g. `viz.scene` or host module function)
    if (bounds.$1 >= 1 && source[bounds.$1 - 1] == '.') {
      final recvBounds = _wordRangeAt(source, bounds.$1 - 2);
      if (recvBounds != null) {
        final recv = source.substring(recvBounds.$1, recvBounds.$2);
        final memberItems = _completeMember(source, recv, '', file: file);
        for (final item in memberItems) {
          if (item.label == word) {
            return QudsHoverInfo(
              title: '$recv.$word',
              signature: item.detail,
              documentation: item.documentation ?? item.detail ?? word,
              startOffset: bounds.$1,
              endOffset: bounds.$2,
            );
          }
        }
      }
    }

    // Check live session workspace variable
    final ws = session?.workspace[word];
    if (ws != null) {
      return QudsHoverInfo(
        title: word,
        signature: '${ws.mutable ? 'var ' : ''}$word: ${ws.typeName}',
        documentation: 'Current workspace value: `${ws.summary}`',
        startOffset: bounds.$1,
        endOffset: bounds.$2,
      );
    }

    // Check file-local declarations
    final local = _findLocalSymbol(source, word);
    if (local != null) {
      return QudsHoverInfo(
        title: local.label,
        signature: local.detail,
        documentation: local.documentation ?? local.detail ?? local.label,
        startOffset: bounds.$1,
        endOffset: bounds.$2,
      );
    }

    // Check imported SDK / host / workspace module symbols
    final imported = _importedSymbolsForSource(source, file: file);
    for (final item in imported) {
      if (item.label == word) {
        return QudsHoverInfo(
          title: item.label,
          signature: item.detail,
          documentation: item.documentation ?? item.detail ?? item.label,
          startOffset: bounds.$1,
          endOffset: bounds.$2,
        );
      }
    }

    // Check official Quds keyword documentation
    final kwDoc = keywordDocumentation[word];
    if (kwDoc != null) {
      return QudsHoverInfo(
        title: word,
        signature: 'keyword $word',
        documentation: kwDoc,
        startOffset: bounds.$1,
        endOffset: bounds.$2,
      );
    }

    return null;
  }

  /// Returns active function call signature help at UTF-16 [offset], if inside `fn(...)`.
  QudsSignatureHelp? signatureHelpAt(
    String source,
    int offset, {
    String? file,
  }) {
    final clamped = offset.clamp(0, source.length);
    var depth = 0;
    var commas = 0;
    var openParen = -1;
    for (var i = clamped - 1; i >= 0; i--) {
      final ch = source[i];
      if (ch == ')') {
        depth++;
      } else if (ch == '(') {
        if (depth == 0) {
          openParen = i;
          break;
        }
        depth--;
      } else if (ch == ',' && depth == 0) {
        commas++;
      } else if (ch == '\n' && depth == 0) {
        // Allow multiline calls, keep scanning up to a reasonable limit.
        if (clamped - i > 400) break;
      }
    }
    if (openParen <= 0) return null;

    final calleeRange = _wordRangeAt(source, openParen - 1);
    if (calleeRange == null) return null;
    final fnName = source.substring(calleeRange.$1, calleeRange.$2);

    // Search member call (`viz.point(`) or top-level call (`mean(`)
    QudsCompletionItem? match;
    if (calleeRange.$1 >= 1 && source[calleeRange.$1 - 1] == '.') {
      final recvRange = _wordRangeAt(source, calleeRange.$1 - 2);
      if (recvRange != null) {
        final recv = source.substring(recvRange.$1, recvRange.$2);
        for (final item in _completeMember(source, recv, '', file: file)) {
          if (item.label == fnName) {
            match = item;
            break;
          }
        }
      }
    }
    match ??= _findLocalSymbol(source, fnName);
    if (match == null) {
      for (final item in _importedSymbolsForSource(source, file: file)) {
        if (item.label == fnName) {
          match = item;
          break;
        }
      }
    }
    if (match == null) {
      for (final item in _coreBuiltinCompletions()) {
        if (item.label == fnName) {
          match = item;
          break;
        }
      }
    }
    if (match == null || match.detail == null) return null;

    final sig = match.detail!;
    final lp = sig.indexOf('(');
    final rp = sig.lastIndexOf(')');
    final params = (lp >= 0 && rp > lp)
        ? sig
            .substring(lp + 1, rp)
            .split(',')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList()
        : const <String>[];

    return QudsSignatureHelp(
      functionName: fnName,
      label: sig,
      parameters: params,
      activeParameter: params.isEmpty ? 0 : commas.clamp(0, params.length - 1),
      documentation: match.documentation,
    );
  }

  // -------------------------------------------------------------------------
  // Smart Indentation & Editing Helpers (Indentation-based Quds UX)
  // -------------------------------------------------------------------------

  /// Handles pressing Enter at [cursorOffset], preserving indentation,
  /// auto-indenting after `:` blocks, and auto-dedenting after `return`/`break`.
  QudsEditResult handleNewline(
    String text,
    int cursorOffset, {
    int indent = 2,
  }) {
    final pos = cursorOffset.clamp(0, text.length);
    final lineStart = pos == 0
        ? 0
        : (text[pos - 1] == '\n' ? pos : text.lastIndexOf('\n', pos - 1) + 1);
    final lineBeforeCursor = text.substring(lineStart, pos);
    final leadingSpaces =
        lineBeforeCursor.length - lineBeforeCursor.trimLeft().length;
    final trimmedRaw = lineBeforeCursor.trim();
    final trimmed = _stripLineComment(trimmedRaw).trim();

    // Check remaining text on the same line after the cursor.
    final nextNl = text.indexOf('\n', pos);
    final lineEnd = nextNl < 0 ? text.length : nextNl;
    final restOfLine = text.substring(pos, lineEnd);

    // Pressing Enter on a whitespace-only indented line exits one indent level
    // cleanly (and strips stray spaces from the blank line).
    if (trimmedRaw.isEmpty && restOfLine.trim().isEmpty && leadingSpaces > 0) {
      final nextIndent = (leadingSpaces - indent).clamp(0, leadingSpaces);
      final replacement = '\n${' ' * nextIndent}';
      final updated = text.replaceRange(lineStart, lineEnd, replacement);
      return QudsEditResult(
        text: updated,
        selectionStart: lineStart + replacement.length,
      );
    }

    var nextIndent = leadingSpaces;
    if (trimmed.endsWith(':')) {
      nextIndent += indent;
    } else if (trimmed == 'return' ||
        trimmed.startsWith('return ') ||
        trimmed == 'break' ||
        trimmed.startsWith('break ') ||
        trimmed == 'continue' ||
        trimmed.startsWith('continue ') ||
        trimmed == 'pass' ||
        trimmed.startsWith('throw ')) {
      nextIndent = (leadingSpaces - indent).clamp(0, leadingSpaces);
    }

    final insertion = '\n${' ' * nextIndent}';
    // If splitting mid-line, strip leading spaces from the moved remainder.
    final leadingRestSpaces = restOfLine.length - restOfLine.trimLeft().length;
    final updated = text.replaceRange(pos, pos + leadingRestSpaces, insertion);
    return QudsEditResult(
      text: updated,
      selectionStart: pos + insertion.length,
    );
  }

  /// Smart backspace: when the cursor is inside leading indentation whitespace,
  /// deletes back to the previous indent stop (VS Code style). Returns `null`
  /// when normal single-character backspace should occur.
  QudsEditResult? handleBackspace(
    String text,
    int cursorOffset, {
    int indent = 2,
  }) {
    final pos = cursorOffset.clamp(0, text.length);
    if (pos == 0) return null;
    final lineStart =
        text[pos - 1] == '\n' ? pos : text.lastIndexOf('\n', pos - 1) + 1;
    final before = text.substring(lineStart, pos);
    if (before.isEmpty || before.trim().isNotEmpty) return null;

    // Delete back to the previous indent stop (e.g. 4 -> 2, 3 -> 2, 2 -> 0).
    final remainder = before.length % indent;
    final removeCount = remainder == 0 ? indent : remainder;
    final deleteStart = (pos - removeCount).clamp(lineStart, pos);
    final updated = text.replaceRange(deleteStart, pos, '');
    return QudsEditResult(
      text: updated,
      selectionStart: deleteStart,
    );
  }

  /// Auto-dedents block continuation clauses (`else:`, `elif ...:`, `catch ...:`,
  /// `finally:`) when the user types `:` at the end of an indented line.
  /// Returns `null` if no dedent adjustment is needed.
  QudsEditResult? handleTypedColon(
    String text,
    int cursorOffset, {
    int indent = 2,
  }) {
    final pos = cursorOffset.clamp(0, text.length);
    if (pos == 0 || text[pos - 1] != ':') return null;
    final lineStart = text.lastIndexOf('\n', pos - 1) + 1;
    final lineBefore = text.substring(lineStart, pos);
    final leadingSpaces = lineBefore.length - lineBefore.trimLeft().length;
    if (leadingSpaces < indent) return null;

    final trimmed = lineBefore.trim();
    final isContinuation = trimmed == 'else:' ||
        trimmed.startsWith('elif ') ||
        trimmed.startsWith('else if ') ||
        trimmed == 'catch:' ||
        trimmed.startsWith('catch ') ||
        trimmed == 'finally:';
    if (!isContinuation) return null;

    // Only dedent if the previous non-empty line is indented at least as deep.
    final prevText = lineStart > 0 ? text.substring(0, lineStart - 1) : '';
    final prevLines = prevText.split('\n');
    int? prevIndent;
    for (var i = prevLines.length - 1; i >= 0; i--) {
      if (prevLines[i].trim().isNotEmpty) {
        prevIndent = prevLines[i].length - prevLines[i].trimLeft().length;
        break;
      }
    }
    if (prevIndent == null || prevIndent < leadingSpaces) return null;

    final remove = indent.clamp(0, leadingSpaces);
    final updated = text.replaceRange(lineStart, lineStart + remove, '');
    return QudsEditResult(
      text: updated,
      selectionStart: pos - remove,
    );
  }

  static String _stripLineComment(String line) {
    var inSingle = false;
    var inDouble = false;
    var escaped = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\' && (inSingle || inDouble)) {
        escaped = true;
        continue;
      }
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
      } else if (ch == '#' && !inSingle && !inDouble) {
        return line.substring(0, i);
      }
    }
    return line;
  }

  /// Indents or outdents the selected line(s) by [indent] spaces (VS Code style).
  QudsEditResult handleTab(
    String text,
    int selectionStart,
    int selectionEnd, {
    bool outdent = false,
    int indent = 2,
  }) {
    final s = selectionStart.clamp(0, text.length);
    final e = selectionEnd.clamp(s, text.length);
    final pad = ' ' * indent;

    if (s == e && !outdent) {
      final lineStart = s == 0 ? 0 : text.lastIndexOf('\n', s - 1) + 1;
      final before = text.substring(lineStart, s);
      final spacesToInsert =
          before.trim().isEmpty ? (indent - (before.length % indent)) : indent;
      final insert = ' ' * spacesToInsert;
      final updated = text.replaceRange(s, e, insert);
      return QudsEditResult(
        text: updated,
        selectionStart: s + spacesToInsert,
      );
    }

    final blockStart = s == 0 ? 0 : text.lastIndexOf('\n', s - 1) + 1;
    final nextNl = text.indexOf('\n', e);
    final blockEnd = nextNl < 0 ? text.length : nextNl;
    final block = text.substring(blockStart, blockEnd);
    final lines = block.split('\n');
    var firstLineDelta = 0;
    var totalDelta = 0;

    final transformed = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!outdent) {
        transformed.add('$pad$line');
        if (i == 0) firstLineDelta = indent;
        totalDelta += indent;
      } else {
        var remove = 0;
        while (remove < indent && remove < line.length && line[remove] == ' ') {
          remove++;
        }
        transformed.add(line.substring(remove));
        if (i == 0) firstLineDelta = -remove;
        totalDelta -= remove;
      }
    }

    final replacement = transformed.join('\n');
    final updated = text.replaceRange(blockStart, blockEnd, replacement);
    return QudsEditResult(
      text: updated,
      selectionStart: (s + firstLineDelta).clamp(blockStart, updated.length),
      selectionEnd: (e + totalDelta).clamp(blockStart, updated.length),
    );
  }

  /// Toggles `# ` line comments across all lines intersecting `[selectionStart, selectionEnd]`.
  QudsEditResult toggleLineComment(
    String text,
    int selectionStart,
    int selectionEnd,
  ) {
    final s = selectionStart.clamp(0, text.length);
    final e = selectionEnd.clamp(s, text.length);
    final blockStart = s == 0 ? 0 : text.lastIndexOf('\n', s - 1) + 1;
    final nextNl = text.indexOf('\n', e);
    final blockEnd = nextNl < 0 ? text.length : nextNl;
    final lines = text.substring(blockStart, blockEnd).split('\n');

    final nonEmpty = lines.where((l) => l.trim().isNotEmpty).toList();
    final allCommented = nonEmpty.isNotEmpty &&
        nonEmpty.every((l) => l.trimLeft().startsWith('#'));

    final out = <String>[];
    for (final line in lines) {
      if (line.trim().isEmpty) {
        out.add(line);
        continue;
      }
      final lead = line.length - line.trimLeft().length;
      final prefix = line.substring(0, lead);
      final body = line.substring(lead);
      if (allCommented) {
        if (body.startsWith('# ')) {
          out.add('$prefix${body.substring(2)}');
        } else if (body.startsWith('#')) {
          out.add('$prefix${body.substring(1)}');
        } else {
          out.add(line);
        }
      } else {
        out.add('$prefix# $body');
      }
    }

    final replacement = out.join('\n');
    final updated = text.replaceRange(blockStart, blockEnd, replacement);
    final delta = replacement.length - (blockEnd - blockStart);
    return QudsEditResult(
      text: updated,
      selectionStart: s,
      selectionEnd: (e + delta).clamp(blockStart, updated.length),
    );
  }

  /// Applies a list of [QudsTextEdit]s (e.g. from a [QudsQuickFix]) safely.
  String applyEdits(String text, List<QudsTextEdit> edits) {
    final sorted = List<QudsTextEdit>.from(edits)
      ..sort((a, b) => b.startOffset.compareTo(a.startOffset));
    var out = text;
    for (final edit in sorted) {
      final start = edit.startOffset.clamp(0, out.length);
      final end = edit.endOffset.clamp(start, out.length);
      out = out.replaceRange(start, end, edit.replacement);
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // Internals: Analysis, Diagnostics, Completion
  // -------------------------------------------------------------------------

  QudsEditorDiagnostic _fromCompilerException(
    CompilerException err,
    String source,
    List<int> lineStarts,
  ) {
    final start = _offsetFromLineStarts(
        lineStarts, err.span.line, err.span.column, source.length);
    final len = err.span.length > 0 ? err.span.length : 1;
    final end = (start + len).clamp(start, source.length);
    return QudsEditorDiagnostic(
      code: err.code,
      message: err.message,
      severity: QudsDiagnosticSeverity.error,
      line: err.span.line,
      column: err.span.column,
      startOffset: start,
      endOffset: end,
      help: _diagnosticHint(err.code, err.message),
    );
  }

  void _runPolicyAndStaticChecks(
    List<Statement> statements,
    String source,
    List<int> lineStarts,
    List<QudsEditorDiagnostic> diagnostics, {
    String file = '<editor>',
    bool includeWarnings = false,
  }) {
    final policy = _effectivePolicy;
    final workspace = _effectiveWorkspace;
    final knownHostUris = {for (final m in _effectiveHostModules) m.uri};
    void checkStatements(
      List<Statement> stmts, {
      required bool isTopLevel,
      Map<String, ({bool mutable, SourceSpan span})>? outerBindings,
    }) {
      final scopeBindings =
          outerBindings ?? <String, ({bool mutable, SourceSpan span})>{};
      for (final stmt in stmts) {
        if (stmt is ImportDeclaration) {
          final target = libraryTarget(stmt.uri);
          final section = librarySection(stmt.uri);
          final start = _offsetFromLineStarts(
              lineStarts, stmt.span.line, stmt.span.column, source.length);
          final end = (start + stmt.span.length).clamp(start, source.length);

          final wsPath = workspace?.resolveImportPath(
            stmt.uri,
            fromFile: file,
          );

          if (policy != null) {
            if (!policy.allowImports) {
              diagnostics.add(QudsEditorDiagnostic(
                code: 'P101',
                message: 'Imports are disabled by policy `${policy.name}`.',
                severity: QudsDiagnosticSeverity.error,
                line: stmt.span.line,
                column: stmt.span.column,
                startOffset: start,
                endOffset: end,
              ));
              continue;
            }
            if (wsPath != null) {
              final wsDot = (wsPath.endsWith('.quds')
                      ? wsPath.substring(0, wsPath.length - 5)
                      : wsPath)
                  .replaceAll('/', '.');
              if (policy.deniedLibraries.contains(stmt.uri) ||
                  policy.deniedLibraries.contains(target) ||
                  policy.deniedLibraries.contains(wsPath) ||
                  policy.deniedLibraries.contains(wsDot)) {
                diagnostics.add(QudsEditorDiagnostic(
                  code: 'P102',
                  message:
                      'Workspace library `${stmt.uri}` is denied by active policy `${policy.name}`.',
                  severity: QudsDiagnosticSeverity.error,
                  line: stmt.span.line,
                  column: stmt.span.column,
                  startOffset: start,
                  endOffset: end,
                ));
                continue;
              }
            } else {
              final isWebWorkspace = workspace != null &&
                  (workspace.hasAnyFile('quds_web.yaml') ||
                      workspace.hasAnyFile('framework.yaml') ||
                      workspace.hasAnyFile('app/index.qhtml') ||
                      workspace.hasAnyFile('routes/index.qhtml'));
              final isAppOrGameWorkspace = workspace != null &&
                  (workspace.hasAnyFile('pubspec.yaml') ||
                      workspace.hasAnyFile('quds_app.json') ||
                      workspace.hasAnyFile('quds_game.json') ||
                      workspace.hasAnyFile(QudsKernelSchema.defaultFileName));
              final kernelSchema = effectiveKernelSchema;
              final isKernelSchemaImport = kernelSchema != null &&
                  (target == 'host:kernel' ||
                      kernelSchema.modules.any((m) => m.uri == target));
              final isFlutterPackageWorkspace =
                  isAppOrGameWorkspace && target.startsWith('package:');
              final isHostModuleImport =
                  isAppOrGameWorkspace && target.startsWith('host:');
              final isWebRuntimeImport = target == 'quds:web' ||
                  target == 'quds:cli' ||
                  target == 'quds:ui' ||
                  target == 'quds:storage' ||
                  target == 'quds:workdir' ||
                  isHostModuleImport ||
                  isKernelSchemaImport ||
                  isFlutterPackageWorkspace ||
                  (isWebWorkspace &&
                      (target.startsWith('host:') ||
                          target.startsWith('native:') ||
                          target.startsWith('framework.') ||
                          target.startsWith('framework/')));
              final isExternalScheme = target.startsWith('quds:') ||
                  target.startsWith('dart:') ||
                  target.startsWith('host:') ||
                  target.startsWith('native:') ||
                  isFlutterPackageWorkspace ||
                  knownHostUris.contains(target);
              if (isExternalScheme &&
                  !isWebRuntimeImport &&
                  !policy.isLibraryAllowed(stmt.uri)) {
                diagnostics.add(QudsEditorDiagnostic(
                  code: 'P102',
                  message:
                      'Library `${stmt.uri}` is not allowed by active policy `${policy.name}`.',
                  severity: QudsDiagnosticSeverity.error,
                  line: stmt.span.line,
                  column: stmt.span.column,
                  startOffset: start,
                  endOffset: end,
                  help: policy.allowedLibraries == null
                      ? null
                      : 'Allowed libraries: ${policy.allowedLibraries!.join(', ')}',
                ));
                continue;
              } else if (!isExternalScheme &&
                  workspace == null &&
                  !policy.isLibraryAllowed(stmt.uri)) {
                diagnostics.add(QudsEditorDiagnostic(
                  code: 'P102',
                  message:
                      'Library `${stmt.uri}` is not allowed by active policy `${policy.name}`.',
                  severity: QudsDiagnosticSeverity.error,
                  line: stmt.span.line,
                  column: stmt.span.column,
                  startOffset: start,
                  endOffset: end,
                  help: policy.allowedLibraries == null
                      ? null
                      : 'Allowed libraries: ${policy.allowedLibraries!.join(', ')}',
                ));
                continue;
              }
            }
          }

          // Validate resolved workspace module & optional `::section`
          if (wsPath != null && workspace != null) {
            if (section != null) {
              final validSections = _workspaceSectionsOf(workspace, wsPath);
              final ok = validSections
                  .any((s) => s == section || s.startsWith('$section::'));
              if (!ok) {
                diagnostics.add(QudsEditorDiagnostic(
                  code: 'E900',
                  message:
                      'Workspace file `$wsPath` has no section `::$section`.',
                  severity: QudsDiagnosticSeverity.error,
                  line: stmt.span.line,
                  column: stmt.span.column,
                  startOffset: start,
                  endOffset: end,
                  help: validSections.isEmpty
                      ? null
                      : 'Available sections: ${validSections.join(', ')}',
                ));
              }
            }
            continue;
          }

          // Validate `quds:*` library & section existence
          final isWebWorkspace = workspace != null &&
              (workspace.hasAnyFile('quds_web.yaml') ||
                  workspace.hasAnyFile('framework.yaml') ||
                  workspace.hasAnyFile('app/index.qhtml') ||
                  workspace.hasAnyFile('routes/index.qhtml'));
          if (target.startsWith('quds:')) {
            final libName = sdkLibraryName(target);
            if (libName == null ||
                (!embeddedSdk.containsKey(libName) &&
                    target != 'quds:web' &&
                    target != 'quds:cli' &&
                    target != 'quds:assets' &&
                    target != 'quds:ui' &&
                    target != 'quds:storage' &&
                    target != 'quds:workdir' &&
                    target != 'quds:runtime' &&
                    target != 'quds:channels' &&
                    !knownHostUris.contains(target))) {
              diagnostics.add(QudsEditorDiagnostic(
                code: 'E900',
                message: 'Unknown Quds SDK library `$target`.',
                severity: QudsDiagnosticSeverity.error,
                line: stmt.span.line,
                column: stmt.span.column,
                startOffset: start,
                endOffset: end,
                help: 'Available SDK libraries: ${[
                  ...QudsSdkCatalog.libraryNames,
                  'ui',
                  'storage',
                  'workdir',
                  'runtime',
                  'channels',
                  'assets',
                  'web',
                  'cli'
                ].map((n) => 'quds:$n').join(', ')}',
              ));
            } else if (section != null && embeddedSdk.containsKey(libName)) {
              final validSections = QudsSdkCatalog.sectionsOf(libName);
              final ok = validSections
                  .any((s) => s == section || s.startsWith('$section::'));
              if (!ok) {
                diagnostics.add(QudsEditorDiagnostic(
                  code: 'E900',
                  message: 'Library `$target` has no section `::$section`.',
                  severity: QudsDiagnosticSeverity.error,
                  line: stmt.span.line,
                  column: stmt.span.column,
                  startOffset: start,
                  endOffset: end,
                  help: validSections.isEmpty
                      ? null
                      : 'Available sections: ${validSections.take(10).join(', ')}',
                ));
              }
            }
          } else if (workspace != null &&
              !target.startsWith('dart:') &&
              !((workspace.hasAnyFile('pubspec.yaml') ||
                      workspace.hasAnyFile('quds_app.json') ||
                      workspace.hasAnyFile('quds_game.json')) &&
                  (target.startsWith('host:') ||
                      target.startsWith('package:'))) &&
              !(isWebWorkspace &&
                  (target.startsWith('host:') ||
                      target.startsWith('native:') ||
                      target.startsWith('framework.') ||
                      target.startsWith('framework/'))) &&
              !knownHostUris.contains(target)) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E900',
              message:
                  'Workspace module `${stmt.uri}` was not found in project `${workspace.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset: end,
              help: workspace.listFiles().isEmpty
                  ? null
                  : 'Project files: ${workspace.listFiles().take(8).join(', ')}',
            ));
          }
          continue;
        }

        if (stmt is FunctionDeclaration && stmt.isAsync) {
          if (policy != null && !policy.allowAsync) {
            final start = _offsetFromLineStarts(
                lineStarts, stmt.span.line, stmt.span.column, source.length);
            diagnostics.add(QudsEditorDiagnostic(
              code: 'P103',
              message:
                  'Async function `${stmt.name}` is disabled by policy `${policy.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset: (start + stmt.name.length).clamp(start, source.length),
            ));
          }
        }

        if (stmt is ClassDeclaration &&
            policy != null &&
            !policy.allowClasses) {
          final start = _offsetFromLineStarts(
              lineStarts, stmt.span.line, stmt.span.column, source.length);
          diagnostics.add(QudsEditorDiagnostic(
            code: 'P104',
            message:
                'Class declaration `${stmt.name}` is disabled by policy `${policy.name}`.',
            severity: QudsDiagnosticSeverity.error,
            line: stmt.span.line,
            column: stmt.span.column,
            startOffset: start,
            endOffset: (start + stmt.name.length).clamp(start, source.length),
          ));
        }

        if (stmt is Binding) {
          final wantsMut = stmt.mode == BindingMode.mutable ||
              stmt.mode == BindingMode.shadowMutable ||
              stmt.mode == BindingMode.lateMutable;
          final isShadow = stmt.mode == BindingMode.shadow ||
              stmt.mode == BindingMode.shadowMutable;
          final start = _offsetFromLineStarts(
              lineStarts, stmt.span.line, stmt.span.column, source.length);
          if (wantsMut && policy != null && !policy.allowMutation) {
            diagnostics.add(QudsEditorDiagnostic(
              code: 'P105',
              message:
                  'Mutable binding `var ${stmt.name}` is disabled by policy `${policy.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset:
                  (start + stmt.name.length + 4).clamp(start, source.length),
            ));
          }

          final prev = scopeBindings[stmt.name];
          if (prev != null &&
              stmt.mode == BindingMode.inferred &&
              !prev.mutable) {
            final prevStart = _offsetFromLineStarts(
                lineStarts, prev.span.line, prev.span.column, source.length);
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E202',
              message:
                  'Cannot reassign immutable binding `${stmt.name}` (defined on line ${prev.span.line}).',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset: (start + stmt.name.length).clamp(start, source.length),
              help:
                  'Declare `${stmt.name}` with `var ${stmt.name} = ...` to allow reassignment.',
              quickFixes: [
                QudsQuickFix(
                  title: 'Make `${stmt.name}` mutable (`var ${stmt.name}`)',
                  edits: [
                    QudsTextEdit(
                      startOffset: prevStart,
                      endOffset: prevStart,
                      replacement: 'var ',
                    ),
                  ],
                ),
              ],
            ));
          } else if (stmt.operator == '=' &&
              (prev == null || isShadow || wantsMut)) {
            scopeBindings[stmt.name] = (mutable: wantsMut, span: stmt.span);
          }
        }

        // Recurse into nested bodies with lexical child copies of scopeBindings
        if (stmt is IfStatement) {
          checkStatements(stmt.thenBody,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
          checkStatements(stmt.elseBody,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
        } else if (stmt is ForStatement) {
          final loopScope = Map.of(scopeBindings);
          loopScope[stmt.name] = (mutable: false, span: stmt.span);
          if (stmt.index != null) {
            loopScope[stmt.index!] = (mutable: false, span: stmt.span);
          }
          checkStatements(stmt.body,
              isTopLevel: false, outerBindings: loopScope);
          if (stmt.elseBody.isNotEmpty) {
            checkStatements(stmt.elseBody,
                isTopLevel: false, outerBindings: Map.of(scopeBindings));
          }
        } else if (stmt is WhileStatement) {
          checkStatements(stmt.body,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
        } else if (stmt is RepeatStatement) {
          checkStatements(stmt.body,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
        } else if (stmt is TryStatement) {
          checkStatements(stmt.body,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
          for (final c in stmt.catches) {
            final catchScope = Map.of(scopeBindings);
            if (c.name.isNotEmpty) {
              catchScope[c.name] = (mutable: false, span: c.span);
            }
            checkStatements(c.body,
                isTopLevel: false, outerBindings: catchScope);
          }
          checkStatements(stmt.finallyBody,
              isTopLevel: false, outerBindings: Map.of(scopeBindings));
        } else if (stmt is FunctionDeclaration && stmt.body != null) {
          final fnScope = Map.of(scopeBindings);
          for (final p in stmt.parameters) {
            fnScope[p.name] = (mutable: p.mutable, span: p.span);
          }
          checkStatements(stmt.body!,
              isTopLevel: false, outerBindings: fnScope);
        } else if (stmt is ClassDeclaration) {
          for (final m in stmt.methods) {
            if (m.body == null) continue;
            final mScope = Map.of(scopeBindings);
            for (final f in stmt.fields) {
              mScope[f.name] = (mutable: f.mutable, span: f.span);
            }
            for (final p in m.parameters) {
              mScope[p.name] = (mutable: p.mutable, span: p.span);
            }
            checkStatements(m.body!, isTopLevel: false, outerBindings: mScope);
          }
        }
      }

      // Check duplicate function signatures (QUDS-085 / E201) & duplicate classes in this scope
      final scopeFunctions = <String, List<FunctionDeclaration>>{};
      final scopeClasses = <String, ClassDeclaration>{};
      for (final stmt in stmts) {
        if (stmt is FunctionDeclaration) {
          final prior = scopeFunctions.putIfAbsent(stmt.name, () => []);
          FunctionDeclaration? duplicateOf;
          for (final prev in prior) {
            if (QudsEnvironment.sameParameterShape(
                prev.parameters, stmt.parameters)) {
              duplicateOf = prev;
              break;
            }
          }
          if (duplicateOf != null) {
            final start = _offsetFromLineStarts(
                lineStarts, stmt.span.line, stmt.span.column, source.length);
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E201',
              message:
                  'Duplicate function or unsupported overload: `${stmt.name}` '
                  '(already defined on line ${duplicateOf.span.line}).',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset: (start + stmt.name.length).clamp(start, source.length),
              help:
                  'Rename one declaration or change its parameter count/types to create a valid overload (QUDS-085).',
            ));
          } else {
            prior.add(stmt);
          }
        } else if (stmt is ClassDeclaration && stmt.kind != 'augment') {
          final prev = scopeClasses[stmt.name];
          if (prev != null) {
            final start = _offsetFromLineStarts(
                lineStarts, stmt.span.line, stmt.span.column, source.length);
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E201',
              message:
                  'Duplicate class `${stmt.name}` (already defined on line ${prev.span.line}).',
              severity: QudsDiagnosticSeverity.error,
              line: stmt.span.line,
              column: stmt.span.column,
              startOffset: start,
              endOffset: (start + stmt.name.length).clamp(start, source.length),
            ));
          } else {
            scopeClasses[stmt.name] = stmt;
          }
        }
      }
    }

    checkStatements(statements, isTopLevel: true);
    _checkImportedModuleMembers(
      statements,
      source,
      lineStarts,
      diagnostics,
      file: file,
    );
    _checkUndefinedIdentifiersAndArity(
      statements,
      source,
      lineStarts,
      diagnostics,
      file: file,
      includeWarnings: includeWarnings,
    );
  }

  static const Set<String> _dartMathNumericMethods = {
    'abs',
    'floor',
    'ceil',
    'round',
    'truncate',
    'sign',
    'toInt',
    'toDouble',
  };

  static const Set<String> _coreSdkReExports = {
    'Float32List',
    'Float64List',
    'Int8List',
    'Uint8List',
    'Uint8ClampedList',
    'Int16List',
    'Uint16List',
    'Int32List',
    'Uint32List',
    'ByteData',
    'ByteBuffer',
    'Endian',
    'TypedData',
  };

  static final Map<String, Set<String>> _sdkExportNamesCache = {};

  Set<String> _sdkExportNames(String libName, {String? section}) {
    final key =
        (section == null || section.isEmpty) ? libName : '$libName::$section';
    return _sdkExportNamesCache.putIfAbsent(key, () {
      final base = QudsSdkCatalog.exportNamesOf(libName, section: section);
      if (section != null && section.isNotEmpty) return base;
      if (libName == 'math') {
        final names = Set<String>.from(base);
        final dartMath = resolveDartStdlib('dart:math');
        if (dartMath != null) names.addAll(dartMath.keys);
        names.add('BigInt');
        return Set<String>.unmodifiable(names);
      } else if (libName == 'core') {
        return Set<String>.unmodifiable({...base, ..._coreSdkReExports});
      }
      return base;
    });
  }

  Set<String>? _workspaceExportNamesIfValid(
    QudsWorkspace workspace,
    String wsPath, {
    String? section,
  }) {
    final src = workspace.readFile(wsPath);
    if (src == null) return null;
    final parsed = tryParseQudsSourceDetailed(src, wsPath, partial: true);
    if (parsed.fatalError != null || parsed.parserErrors.isNotEmpty) {
      return null;
    }
    return {
      for (final s in _workspaceSymbolsOf(workspace, wsPath, section: section))
        s.label,
    };
  }

  Set<String>? _resolveImportExports(
    ImportDeclaration stmt, {
    required Map<String, Set<String>> hostByUri,
    required QudsWorkspace? workspace,
    required String file,
  }) {
    final target = libraryTarget(stmt.uri);
    final section = librarySection(stmt.uri);
    Set<String>? base = hostByUri[stmt.uri] ?? hostByUri[target];
    if (base == null) {
      final dartStd = resolveDartStdlib(target);
      if (dartStd != null) {
        base = dartStd.keys.toSet();
      }
    }
    if (base == null && target.startsWith('quds:')) {
      final libName = sdkLibraryName(target);
      if (libName != null && embeddedSdk.containsKey(libName)) {
        base = _sdkExportNames(libName, section: section);
      }
    }
    if (base == null && workspace != null) {
      final wsPath = workspace.resolveImportPath(stmt.uri, fromFile: file);
      if (wsPath != null) {
        base = _workspaceExportNamesIfValid(
          workspace,
          wsPath,
          section: section,
        );
      }
    }
    if (base == null) return null;
    if (stmt.show.isEmpty && stmt.hide.isEmpty) return base;
    var filtered = Set<String>.from(base);
    if (stmt.show.isNotEmpty) {
      filtered = filtered.intersection(stmt.show.toSet());
    } else if (stmt.hide.isNotEmpty) {
      filtered.removeAll(stmt.hide);
    }
    return filtered;
  }

  void _checkImportedModuleMembers(
    List<Statement> statements,
    String source,
    List<int> lineStarts,
    List<QudsEditorDiagnostic> diagnostics, {
    String file = '<editor>',
  }) {
    final workspace = _effectiveWorkspace;
    final hostByUri = <String, Set<String>>{
      for (final m in _effectiveHostModules) m.uri: m.exports.keys.toSet(),
    };
    final aliases =
        <String, ({String uri, ImportDeclaration decl, Set<String> exports})>{};
    for (final stmt in statements) {
      if (stmt is ImportDeclaration && !stmt.export && stmt.prefix != null) {
        final exports = _resolveImportExports(
          stmt,
          hostByUri: hostByUri,
          workspace: workspace,
          file: file,
        );
        if (exports != null) {
          aliases[stmt.prefix!] = (uri: stmt.uri, decl: stmt, exports: exports);
        }
      }
    }
    if (aliases.isEmpty) return;

    final program = Program(statements, statements.first.span);
    final shadowedNames = <String>{};
    // Track direct CallExpression parents so `math.abs(x)` can offer `x.abs()` QuickFix
    final callParents = <MemberAccess, CallExpression>{};
    walkAst(program, (node) {
      if (node is Binding && aliases.containsKey(node.name)) {
        shadowedNames.add(node.name);
      } else if (node is FunctionDeclaration) {
        for (final p in node.parameters) {
          if (aliases.containsKey(p.name)) shadowedNames.add(p.name);
        }
      } else if (node is CallExpression && node.callee is MemberAccess) {
        callParents[node.callee as MemberAccess] = node;
      }
    });

    Set<String>? qudsMathExports;
    bool hasQudsMathExport(String name) {
      qudsMathExports ??= QudsSdkCatalog.exportNamesOf('math');
      return qudsMathExports!.contains(name);
    }

    walkAst(program, (node) {
      if (node is MemberAccess && node.object is Identifier) {
        final alias = (node.object as Identifier).name;
        if (shadowedNames.contains(alias)) return;
        final info = aliases[alias];
        if (info == null) return;
        if (node.name == 'loadLibrary' || info.exports.contains(node.name)) {
          return;
        }

        final accessStart = _offsetFromLineStarts(
          lineStarts,
          node.span.line,
          node.span.column,
          source.length,
        );
        final dotIdx = source.indexOf('.${node.name}', accessStart);
        final memberStart = dotIdx >= 0 ? dotIdx + 1 : accessStart;
        final memberEnd = (memberStart + node.name.length).clamp(
          memberStart,
          source.length,
        );

        final fixes = <QudsQuickFix>[];
        String? help;

        // 1. dart:math numeric method fix: `math.abs(x)` -> `x.abs()` or `(expr).abs()`
        if (info.uri == 'dart:math' &&
            _dartMathNumericMethods.contains(node.name)) {
          final parentCall = callParents[node];
          if (parentCall != null &&
              parentCall.arguments.length == 1 &&
              parentCall.arguments.first.name == null) {
            final callStart = _offsetFromLineStarts(
              lineStarts,
              parentCall.span.line,
              parentCall.span.column,
              source.length,
            );
            final openParen = source.indexOf('(', memberEnd);
            if (openParen >= 0) {
              var depth = 0;
              var closeParen = -1;
              for (var i = openParen; i < source.length; i++) {
                final ch = source.codeUnitAt(i);
                if (ch == 40) {
                  depth++;
                } else if (ch == 41) {
                  depth--;
                  if (depth == 0) {
                    closeParen = i;
                    break;
                  }
                }
              }
              if (closeParen > openParen) {
                final argSrc =
                    source.substring(openParen + 1, closeParen).trim();
                final argNode = parentCall.arguments.first.value;
                final needsParens = argNode is! Identifier &&
                    argNode is! MemberAccess &&
                    argNode is! IndexExpression &&
                    argNode is! CallExpression;
                final receiverSrc = needsParens ? '($argSrc)' : argSrc;
                final replacement = '$receiverSrc.${node.name}()';
                fixes.add(QudsQuickFix(
                  title: 'Replace with `$replacement`',
                  edits: [
                    QudsTextEdit(
                      startOffset: callStart,
                      endOffset: closeParen + 1,
                      replacement: replacement,
                    ),
                  ],
                ));
                help =
                    'In `dart:math`, `${node.name}` is a method on numbers: use `$replacement` or import `quds:math`.';
              }
            }
          }
        }

        // 2. dart:math symbol available in quds:math -> offer switching import
        if (info.uri == 'dart:math' && hasQudsMathExport(node.name)) {
          final impStart = _offsetFromLineStarts(
            lineStarts,
            info.decl.span.line,
            info.decl.span.column,
            source.length,
          );
          final dartMathPos = source.indexOf('dart:math', impStart);
          if (dartMathPos >= 0 && dartMathPos - impStart < 60) {
            fixes.add(QudsQuickFix(
              title: 'Switch import to `quds:math`',
              edits: [
                QudsTextEdit(
                  startOffset: dartMathPos,
                  endOffset: dartMathPos + 'dart:math'.length,
                  replacement: 'quds:math',
                ),
              ],
            ));
            help ??=
                '`${node.name}` is exported by `quds:math` (not `dart:math`).';
          }
        }

        // 3. Close spelling suggestion in the same module
        String? closest;
        var bestDist = 3;
        for (final candidate in info.exports) {
          final d = _editDistance(node.name, candidate);
          if (d < bestDist) {
            bestDist = d;
            closest = candidate;
          }
        }
        if (closest != null) {
          fixes.add(QudsQuickFix(
            title: 'Did you mean `$alias.$closest`?',
            edits: [
              QudsTextEdit(
                startOffset: memberStart,
                endOffset: memberEnd,
                replacement: closest,
              ),
            ],
          ));
          help ??= 'Did you mean `$alias.$closest`?';
        }

        diagnostics.add(QudsEditorDiagnostic(
          code: 'E211',
          message:
              'Module `$alias` (`${info.uri}`) has no exported member `${node.name}`.',
          severity: QudsDiagnosticSeverity.error,
          line: node.span.line,
          column: node.span.column,
          startOffset: memberStart,
          endOffset: memberEnd,
          help: help,
          quickFixes: fixes,
        ));
      }
    });
  }

  List<QudsAutoImportCandidate> _findAutoImportCandidates(
    String symbolName, {
    required String currentFile,
  }) {
    final out = <QudsAutoImportCandidate>[];
    final seenUris = <String>{};

    // 1. Sibling `.quds` workspace files exporting `symbolName`
    final workspace = _effectiveWorkspace;
    if (workspace != null) {
      for (final path in workspace.listFiles()..sort()) {
        if (path == currentFile ||
            !path.endsWith('.quds') ||
            workspace.isBinaryFile(path)) {
          continue;
        }
        // Skip internal `packages/<pkg>/lib/src/...` files; keep user code and
        // top-level package barrels (`packages/<pkg>/lib/<pkg>.quds`).
        if (isExternalPackageWorkspacePath(path) && path.contains('/src/')) {
          continue;
        }
        final src = workspace.readFile(path);
        if (src == null || !src.contains(symbolName)) continue;
        final exports = _workspaceExportNamesIfValid(workspace, path);
        if (exports != null && exports.contains(symbolName)) {
          final modUri = path.endsWith('.quds')
              ? path.substring(0, path.length - 5).replaceAll('/', '.')
              : path;
          if (seenUris.add(modUri)) {
            out.add(QudsAutoImportCandidate(
              uri: modUri,
              importStatement: 'use $modUri show $symbolName',
              label: path,
            ));
          }
        }
      }
    }

    // 2. Embedded `quds:*` SDK libraries exporting `symbolName`
    for (final libName in const [
      'math',
      'text',
      'collection',
      'async',
      'json',
      'isolate',
      'core',
    ]) {
      final exports = _sdkExportNames(libName);
      if (exports.contains(symbolName)) {
        final uri = 'quds:$libName';
        if (seenUris.add(uri)) {
          out.add(QudsAutoImportCandidate(
            uri: uri,
            importStatement: 'use $uri show $symbolName',
            label: uri,
          ));
        }
      }
    }

    // 3. Canonical built-in `quds:*` module aliases (e.g. `web`, `viz`, `ui`,
    // `dec`, `e3d`, `math`) so undefined `@web.post(...)` or `viz.scene(...)`
    // offers a 1-click `use quds:web as web` Auto-Import Quick Fix.
    const builtinAliases = <String, String>{
      'web': 'quds:web',
      'viz': 'quds:viz',
      'ui': 'quds:ui',
      'math': 'quds:math',
      'dec': 'quds:decorators',
      'decorators': 'quds:decorators',
      'e3d': 'quds:engine3d',
      'engine3d': 'quds:engine3d',
      'game': 'quds:game',
      'audio': 'quds:audio',
      'physics': 'quds:physics',
      'storage': 'quds:storage',
      'json': 'quds:json',
      'text': 'quds:text',
      'data': 'quds:data',
      'isolate': 'quds:isolate',
      'shader': 'quds:shader',
      'collection': 'quds:collection',
    };
    final builtinUri = builtinAliases[symbolName];
    if (builtinUri != null && seenUris.add(builtinUri)) {
      out.add(QudsAutoImportCandidate(
        uri: builtinUri,
        importStatement: 'use $builtinUri as $symbolName',
        label: builtinUri,
      ));
    }

    return out;
  }

  void _checkUndefinedIdentifiersAndArity(
    List<Statement> statements,
    String source,
    List<int> lineStarts,
    List<QudsEditorDiagnostic> diagnostics, {
    String file = '<editor>',
    bool includeWarnings = false,
  }) {
    if (statements.isEmpty) return;
    final workspace = _effectiveWorkspace;
    final hostByUri = <String, Set<String>>{
      for (final m in _effectiveHostModules) m.uri: m.exports.keys.toSet(),
    };
    QudsLiveStaticAnalyzer(
      source: source,
      lineStarts: lineStarts,
      diagnostics: diagnostics,
      resolveImportExports: (stmt) => _resolveImportExports(
        stmt,
        hostByUri: hostByUri,
        workspace: workspace,
        file: file,
      ),
      findAutoImports: (sym) =>
          _findAutoImportCandidates(sym, currentFile: file),
      editDistance: _editDistance,
      sessionGlobals: session?.workspace.keys ?? const <String>[],
      includeWarnings: includeWarnings,
    ).analyze(statements);
  }

  static int _editDistance(String a, String b) {
    if (a == b) return 0;
    if ((a.length - b.length).abs() > 2) return 3;
    final m = a.length;
    final n = b.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        curr[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  void _extractSymbols(
    List<Statement> statements,
    List<QudsDocumentSymbol> out,
  ) {
    for (final stmt in statements) {
      if (stmt is FunctionDeclaration) {
        final params = stmt.parameters
            .map((p) => p.type == '<infer>' ? p.name : '${p.name}: ${p.type}')
            .join(', ');
        final ret = stmt.returnType != null && stmt.returnType!.isNotEmpty
            ? ' -> ${stmt.returnType}'
            : '';
        out.add(QudsDocumentSymbol(
          name: stmt.name,
          kind: 'function',
          line: stmt.span.line,
          column: stmt.span.column,
          detail: '${stmt.name}($params)$ret',
        ));
      } else if (stmt is ClassDeclaration) {
        final children = <QudsDocumentSymbol>[
          for (final f in stmt.fields)
            QudsDocumentSymbol(
              name: f.name,
              kind: 'field',
              line: f.span.line,
              column: f.span.column,
              detail: '${f.name}: ${f.type}',
            ),
          for (final m in stmt.methods)
            QudsDocumentSymbol(
              name: m.name,
              kind: 'method',
              line: m.span.line,
              column: m.span.column,
              detail:
                  '${m.name}(${m.parameters.map((p) => p.name).join(', ')})',
            ),
        ];
        out.add(QudsDocumentSymbol(
          name: stmt.name,
          kind: stmt.kind,
          line: stmt.span.line,
          column: stmt.span.column,
          detail: '${stmt.kind} ${stmt.name}',
          children: children,
        ));
      } else if (stmt is Binding) {
        out.add(QudsDocumentSymbol(
          name: stmt.name,
          kind: stmt.mode == BindingMode.constant ? 'constant' : 'variable',
          line: stmt.span.line,
          column: stmt.span.column,
          detail: stmt.type != null ? '${stmt.name}: ${stmt.type}' : stmt.name,
        ));
      } else if (stmt is SectionDeclaration && stmt.path.isNotEmpty) {
        out.add(QudsDocumentSymbol(
          name: ':: ${stmt.path}',
          kind: 'section',
          line: stmt.span.line,
          column: stmt.span.column,
        ));
      }
    }
  }

  List<QudsCompletionItem> _completeImport(String typed, {String? file}) {
    final policy = _effectivePolicy;
    final workspace = _effectiveWorkspace;
    final items = <QudsCompletionItem>[];

    // Section completion (`quds:math::...` or workspace `math.toolbox::...`)
    if (typed.contains('::')) {
      final idx = typed.indexOf('::');
      final libUri = typed.substring(0, idx);
      final rawSecPrefix = typed.substring(idx + 2);
      final secPrefix = rawSecPrefix.toLowerCase();
      final libName = sdkLibraryName(libUri);
      if (libName != null) {
        for (final sec in QudsSdkCatalog.sectionsOf(libName)) {
          if (sec.toLowerCase().startsWith(secPrefix)) {
            items.add(QudsCompletionItem(
              label: sec,
              insertText: sec,
              kind: QudsCompletionKind.section,
              detail: '$libUri::$sec',
              sortPriority: 10,
              replaceLength: rawSecPrefix.length,
            ));
          }
        }
      } else if (workspace != null) {
        final wsPath = workspace.resolveImportPath(libUri, fromFile: file);
        if (wsPath != null) {
          for (final sec in _workspaceSectionsOf(workspace, wsPath)) {
            if (sec.toLowerCase().startsWith(secPrefix)) {
              items.add(QudsCompletionItem(
                label: sec,
                insertText: sec,
                kind: QudsCompletionKind.section,
                detail: '$wsPath::$sec',
                sortPriority: 10,
                replaceLength: rawSecPrefix.length,
              ));
            }
          }
        }
      }
      return items;
    }

    final lower = typed.toLowerCase();
    final seenUris = <String>{};

    // Project workspace modules (highest priority in a multi-file project!)
    if (workspace != null) {
      final normSelf = (file != null && !file.startsWith('<'))
          ? QudsWorkspace.normalizePath(file)
          : null;
      for (final filePath in workspace.listFiles()) {
        if (normSelf != null && filePath == normSelf) continue;
        final uri = workspace.importUriFor(filePath, fromFile: file);
        if (policy != null &&
            (policy.deniedLibraries.contains(uri) ||
                policy.deniedLibraries.contains(filePath))) {
          continue;
        }
        if (uri.toLowerCase().startsWith(lower) && seenUris.add(uri)) {
          items.add(QudsCompletionItem(
            label: uri,
            insertText: uri,
            kind: QudsCompletionKind.module,
            detail: 'project module ($filePath)',
            documentation:
                'Quds workspace file `$filePath` in `${workspace.name}`.',
            sortPriority: 5,
            replaceLength: typed.length,
          ));
        }
      }
    }

    final candidates = <(String, String)>[
      (
        'quds:math',
        '20-domain mathematics SDK (stats, geometry, linalg, graph, calculus, ...)'
      ),
      (
        'quds:viz',
        'Interactive 2D geometry scenes, plots, tables, matrices, and LaTeX'
      ),
      (
        'quds:decorators',
        'Runtime decorators (QUDS-116): memo, cache, retry, timed, throttle, once, singleton, clamp, range, nonEmpty, observable'
      ),
      (
        'quds:physics',
        '2D & 3D rigid-body physics engine (gravity, spheres, boxes, springs, collisions)'
      ),
      (
        'quds:engine3d',
        'Real-time 3D graphics engine with cameras, general primitives, lighting, particles, and textures'
      ),
      (
        'quds:game',
        'Independent 2D & 3D game engine package unifying scenes, physics, audio SFX, textures, input controls, decorators, and game prefabs'
      ),
      (
        'quds:web',
        'Quds Web Server declarative route/controller decorators, SSR templates, HTTP request/response, sessions, and caching'
      ),
      (
        'quds:data',
        'Tabular DataFrames, CSV/JSON parsing, filtering, and aggregation'
      ),
      ('quds:core', 'Core data structures (Stack, Queue, Result, typed views)'),
      (
        'quds:collection',
        'Collection helpers, sorting, grouping, and specialized structures'
      ),
      ('quds:text', 'Unicode text utilities, encoding, and string helpers'),
      (
        'quds:json',
        'Typed JSON validation, path queries, pretty printing, and deep merge'
      ),
      (
        'quds:async',
        'Timeouts, cancellation, concurrency, channels, debouncer, and throttler'
      ),
      (
        'quds:isolate',
        'Persistent IsolateWorker, IsolatePool, and zero-copy binary TransferableTypedData helpers'
      ),
      (
        'quds:math::exact::decimal',
        'Exact arbitrary-precision Decimal and arbitrary-base RadixNumber (base 2..36)'
      ),
      ('quds:ext', 'Standard extension methods'),
      ('dart:math', 'Dart standard mathematics library'),
      ('dart:convert', 'Dart JSON/UTF-8/Base64 encoders and decoders'),
      for (final mod in _effectiveHostModules)
        if (!mod.uri.startsWith('quds:'))
          (mod.uri, mod.description ?? 'Host-provided module'),
    ];

    final kernelSchema = effectiveKernelSchema;
    final kernelUris = kernelSchema == null
        ? const <String>{}
        : {
            'host:kernel',
            for (final m in kernelSchema.modules) m.uri,
          };

    for (final (uri, desc) in candidates) {
      if (policy != null &&
          uri != 'quds:web' &&
          !kernelUris.contains(uri) &&
          !policy.isLibraryAllowed(uri)) {
        continue;
      }
      if (uri.toLowerCase().startsWith(lower) && seenUris.add(uri)) {
        items.add(QudsCompletionItem(
          label: uri,
          insertText: uri,
          kind: QudsCompletionKind.module,
          detail: desc,
          documentation: desc,
          sortPriority: 10,
          replaceLength: typed.length,
        ));
      }
    }
    return items;
  }

  List<QudsCompletionItem> _completeMember(
    String source,
    String receiver,
    String prefix, {
    String? file,
  }) {
    final lower = prefix.toLowerCase();
    final items = <QudsCompletionItem>[];

    // 1. Loop context `$`
    if (receiver == r'$') {
      for (final entry in loopContextDocs.entries) {
        if (entry.key.toLowerCase().startsWith(lower)) {
          items.add(QudsCompletionItem(
            label: entry.key,
            insertText: entry.key,
            kind: QudsCompletionKind.property,
            detail: 'LoopContext.${entry.key}',
            documentation: entry.value,
            sortPriority: 5,
          ));
        }
      }
      for (final extra in const ['first', 'last', 'count', 'prev', 'next']) {
        if (extra.startsWith(lower) && !loopContextDocs.containsKey(extra)) {
          items.add(QudsCompletionItem(
            label: extra,
            insertText: extra,
            kind: QudsCompletionKind.property,
            detail: 'LoopContext.$extra',
            sortPriority: 8,
          ));
        }
      }
      return items;
    }

    // 2. Check prefixed imports (`use quds:viz as viz`, `use quds:math as m`, `use physics.integrator as phys`)
    final workspace = _effectiveWorkspace;
    final imports = _parseImportsFromSource(source);
    for (final imp in imports) {
      if (imp.prefix != receiver) continue;
      final target = libraryTarget(imp.uri);
      final section = librarySection(imp.uri);

      // Workspace module
      if (workspace != null) {
        final wsPath = workspace.resolveImportPath(imp.uri, fromFile: file);
        if (wsPath != null) {
          for (final sym in _workspaceSymbolsOf(
            workspace,
            wsPath,
            section: section,
          )) {
            if (imp.show.isNotEmpty && !imp.show.contains(sym.label)) continue;
            if (imp.hide.contains(sym.label)) continue;
            if (sym.label.toLowerCase().startsWith(lower)) {
              items.add(sym);
            }
          }
          return items;
        }
      }

      // Host module (including `quds:viz`)
      for (final mod in _effectiveHostModules) {
        if (mod.uri == target) {
          for (final doc in mod.docs) {
            if (doc.name.toLowerCase().startsWith(lower)) {
              items.add(QudsCompletionItem(
                label: doc.name,
                insertText: doc.kind == 'function' ? '${doc.name}(' : doc.name,
                kind: doc.kind == 'function'
                    ? QudsCompletionKind.function
                    : QudsCompletionKind.constant,
                detail: doc.signature ?? '${mod.uri}.${doc.name}',
                documentation: doc.documentation,
                sortPriority: 10,
              ));
            }
          }
          return items;
        }
      }

      // Embedded SDK library
      final libName = sdkLibraryName(target);
      if (libName != null) {
        for (final sym in QudsSdkCatalog.symbolsOf(libName, section: section)) {
          if (sym.name.toLowerCase().startsWith(lower)) {
            items.add(QudsCompletionItem(
              label: sym.name,
              insertText: sym.kind == 'function' ? '${sym.name}(' : sym.name,
              kind: _kindFromSdk(sym.kind),
              detail: sym.signature,
              documentation: sym.documentation,
              sortPriority: 15,
            ));
          }
        }
        return items;
      }
    }

    // 3. Detect `viz.scene(...)` variable -> interactive geometry scene builder methods!
    if (RegExp('\\b${RegExp.escape(receiver)}\\s*=\\s*[A-Za-z_][A-Za-z0-9_]*\\.scene\\s*\\(')
            .hasMatch(source) ||
        RegExp('\\b${RegExp.escape(receiver)}\\s*=\\s*scene\\s*\\(')
            .hasMatch(source)) {
      for (final (name, sig, doc) in _sceneBuilderMethods) {
        if (name.toLowerCase().startsWith(lower)) {
          items.add(QudsCompletionItem(
            label: name,
            insertText: '$name(',
            kind: QudsCompletionKind.method,
            detail: sig,
            documentation: doc,
            sortPriority: 8,
          ));
        }
      }
      return items;
    }

    // 4. Inspect live QudsSession workspace value if present
    final live = session?.getVariable(receiver);
    if (live is QudsNamespace) {
      for (final entry in live.members.entries) {
        if (entry.key.toLowerCase().startsWith(lower)) {
          final isFn = entry.value is QudsCallable;
          items.add(QudsCompletionItem(
            label: entry.key,
            insertText: isFn ? '${entry.key}(' : entry.key,
            kind:
                isFn ? QudsCompletionKind.method : QudsCompletionKind.property,
            detail: isFn ? '${entry.key}(...)' : qudsTypeName(entry.value),
            sortPriority: 10,
          ));
        }
      }
      return items;
    }
    if (live is QudsInstance) {
      for (final f in live.fields.keys) {
        if (f.toLowerCase().startsWith(lower)) {
          items.add(QudsCompletionItem(
            label: f,
            insertText: f,
            kind: QudsCompletionKind.field,
            detail:
                '${live.qudsClass.name}.$f: ${qudsTypeName(live.fields[f])}',
            sortPriority: 10,
          ));
        }
      }
      for (final m in live.qudsClass.methods.values) {
        if (m.name.toLowerCase().startsWith(lower)) {
          items.add(QudsCompletionItem(
            label: m.name,
            insertText: '${m.name}(',
            kind: QudsCompletionKind.method,
            detail: '${m.name}(${m.parameters.map((p) => p.name).join(', ')})',
            sortPriority: 12,
          ));
        }
      }
      return items;
    }

    // 5. Infer common type members from live workspace or source text
    final inferredType = _inferReceiverType(source, receiver, live);
    for (final (name, sig, kind) in _membersForCommonType(inferredType)) {
      if (name.toLowerCase().startsWith(lower)) {
        items.add(QudsCompletionItem(
          label: name,
          insertText: kind == QudsCompletionKind.method ? '$name(' : name,
          kind: kind,
          detail: sig,
          sortPriority: 20,
        ));
      }
    }
    return items;
  }

  List<QudsCompletionItem> _completeGeneral(
    String source,
    String prefix, {
    String? file,
  }) {
    final lower = prefix.toLowerCase();
    final items = <QudsCompletionItem>[];
    final seen = <String>{};

    void add(QudsCompletionItem item) {
      if (!item.label.toLowerCase().startsWith(lower)) return;
      if (seen.add(item.label)) {
        items.add(item);
      }
    }

    // 1. Local declarations in current editor buffer
    for (final local in _collectLocalSymbols(source)) {
      add(local);
    }

    // 2. Live session workspace variables & functions
    if (session != null) {
      for (final ws in session!.workspace.values) {
        final kind = ws.value is QudsUserFunction ||
                ws.value is QudsOverloadSet ||
                ws.value is QudsNativeFunction
            ? QudsCompletionKind.function
            : ws.value is QudsClass
                ? QudsCompletionKind.classType
                : QudsCompletionKind.variable;
        add(QudsCompletionItem(
          label: ws.name,
          insertText: ws.name,
          kind: kind,
          detail: '${ws.typeName} = ${ws.summary}',
          documentation: 'Workspace symbol (`${ws.typeName}`): `${ws.summary}`',
          sortPriority: 12,
        ));
      }
    }

    // 3. Imported symbols from `use ...` directives in this buffer
    for (final imp in _importedSymbolsForSource(source, file: file)) {
      add(imp);
    }

    // 4. Core builtins
    for (final b in _coreBuiltinCompletions()) {
      add(b);
    }

    // 5. Quds keywords with official documentation
    for (final entry in keywordDocumentation.entries) {
      add(QudsCompletionItem(
        label: entry.key,
        insertText: entry.key,
        kind: QudsCompletionKind.keyword,
        detail: 'keyword',
        documentation: entry.value,
        sortPriority: 40,
      ));
    }

    // 6. High-value Quds snippets
    for (final snip in _qudsSnippets) {
      add(snip);
    }

    items.sort((a, b) {
      final byPrio = a.sortPriority.compareTo(b.sortPriority);
      if (byPrio != 0) return byPrio;
      return a.label.compareTo(b.label);
    });
    return items;
  }

  List<ImportDeclaration> _parseImportsFromSource(String source) {
    try {
      final tokens = const Lexer().tokenize(source, file: '<complete>');
      final program = Parser(tokens).parse(partial: true);
      return program.statements.whereType<ImportDeclaration>().toList();
    } catch (_) {
      // Fallback regex scan for broken buffers so autocomplete still works while typing!
      final out = <ImportDeclaration>[];
      final re = RegExp(
          r'^\s*use\s+([A-Za-z0-9_:/.\^-]+)(?:\s+as\s+([A-Za-z_][A-Za-z0-9_]*))?',
          multiLine: true);
      for (final m in re.allMatches(source)) {
        out.add(ImportDeclaration(
            m.group(1)!, m.group(2), const SourceSpan(1, 1, 1)));
      }
      return out;
    }
  }

  List<QudsCompletionItem> _importedSymbolsForSource(
    String source, {
    String? file,
  }) {
    final items = <QudsCompletionItem>[];
    final workspace = _effectiveWorkspace;
    final imports = _parseImportsFromSource(source);
    for (final imp in imports) {
      if (imp.prefix != null) {
        items.add(QudsCompletionItem(
          label: imp.prefix!,
          insertText: imp.prefix!,
          kind: QudsCompletionKind.module,
          detail: 'module ${imp.uri}',
          sortPriority: 15,
        ));
        continue;
      }
      final target = libraryTarget(imp.uri);
      final section = librarySection(imp.uri);

      if (workspace != null) {
        final wsPath = workspace.resolveImportPath(imp.uri, fromFile: file);
        if (wsPath != null) {
          for (final sym
              in _workspaceSymbolsOf(workspace, wsPath, section: section)) {
            if (imp.show.isNotEmpty && !imp.show.contains(sym.label)) continue;
            if (imp.hide.contains(sym.label)) continue;
            items.add(sym);
          }
          continue;
        }
      }

      for (final mod in _effectiveHostModules) {
        if (mod.uri == target) {
          for (final doc in mod.docs) {
            if (imp.show.isNotEmpty && !imp.show.contains(doc.name)) continue;
            if (imp.hide.contains(doc.name)) continue;
            items.add(QudsCompletionItem(
              label: doc.name,
              insertText: doc.kind == 'function' ? '${doc.name}(' : doc.name,
              kind: doc.kind == 'function'
                  ? QudsCompletionKind.function
                  : QudsCompletionKind.constant,
              detail: doc.signature ?? '${mod.uri}.${doc.name}',
              documentation: doc.documentation,
              sortPriority: 22,
            ));
          }
        }
      }

      final libName = sdkLibraryName(target);
      if (libName != null && embeddedSdk.containsKey(libName)) {
        for (final sym in QudsSdkCatalog.symbolsOf(libName, section: section)) {
          if (imp.show.isNotEmpty && !imp.show.contains(sym.name)) continue;
          if (imp.hide.contains(sym.name)) continue;
          items.add(QudsCompletionItem(
            label: sym.name,
            insertText: sym.kind == 'function' ? '${sym.name}(' : sym.name,
            kind: _kindFromSdk(sym.kind),
            detail: sym.signature,
            documentation: sym.documentation,
            sortPriority: 24,
          ));
        }
      }
    }
    return items;
  }

  List<String> _workspaceSectionsOf(QudsWorkspace workspace, String wsPath) {
    final source = workspace.readFile(wsPath);
    if (source == null) return const [];
    try {
      final tokens = const Lexer().tokenize(source, file: wsPath);
      final program = Parser(tokens).parse(partial: true);
      return [
        for (final stmt in program.statements)
          if (stmt is SectionDeclaration && stmt.path.isNotEmpty) stmt.path,
      ];
    } catch (_) {
      return const [];
    }
  }

  List<QudsCompletionItem> _workspaceSymbolsOf(
    QudsWorkspace workspace,
    String wsPath, {
    String? section,
    Set<String>? visited,
    Map<String, String>? depSources,
  }) {
    final isRoot = visited == null;
    final cacheKey = (workspace, wsPath, section ?? '');
    if (isRoot) {
      final cached = _workspaceSymbolCache[cacheKey];
      if (cached != null) {
        var valid = true;
        for (final e in cached.depSources.entries) {
          if (workspace.readFile(e.key) != e.value) {
            valid = false;
            break;
          }
        }
        if (valid) return cached.items;
      }
    }

    final seenFiles = visited ?? <String>{};
    if (!seenFiles.add(wsPath)) return const [];
    final source = workspace.readFile(wsPath);
    if (source == null) return const [];
    final deps = depSources ?? <String, String>{};
    deps[wsPath] = source;

    final items = <QudsCompletionItem>[];
    final seenNames = <String>{};
    void addUnique(QudsCompletionItem item) {
      if (seenNames.add(item.label)) items.add(item);
    }

    try {
      final program = tryParseQudsSource(source, wsPath, partial: true);
      if (program == null) return const [];
      var currentSection = '';
      for (final stmt in program.statements) {
        if (stmt is SectionDeclaration) {
          currentSection = stmt.path;
          continue;
        }
        final matchesSection = section == null ||
            currentSection == section ||
            currentSection.startsWith('$section::');

        if (stmt is ImportDeclaration && stmt.export) {
          if (!matchesSection) continue;
          final reExportPath =
              workspace.resolveImportPath(stmt.uri, fromFile: wsPath);
          if (reExportPath != null) {
            final nested = _workspaceSymbolsOf(
              workspace,
              reExportPath,
              section: librarySection(stmt.uri),
              visited: seenFiles,
              depSources: deps,
            );
            for (final sym in nested) {
              if (stmt.show.isNotEmpty && !stmt.show.contains(sym.label)) {
                continue;
              }
              if (stmt.hide.contains(sym.label)) continue;
              addUnique(sym);
            }
          }
          continue;
        }

        if (!matchesSection) continue;
        if (stmt is FunctionDeclaration &&
            stmt.visibility != 'internal' &&
            !stmt.name.startsWith('_')) {
          final params = stmt.parameters
              .map((p) => p.type == '<infer>' ? p.name : '${p.name}: ${p.type}')
              .join(', ');
          final ret = stmt.returnType != null && stmt.returnType!.isNotEmpty
              ? ' -> ${stmt.returnType}'
              : '';
          addUnique(QudsCompletionItem(
            label: stmt.name,
            insertText: '${stmt.name}(',
            kind: QudsCompletionKind.function,
            detail: '${stmt.name}($params)$ret',
            documentation: stmt.documentation ?? 'Exported from `$wsPath`.',
            sortPriority: 14,
          ));
        } else if (stmt is ClassDeclaration &&
            stmt.visibility != 'internal' &&
            !stmt.name.startsWith('_')) {
          addUnique(QudsCompletionItem(
            label: stmt.name,
            insertText: stmt.name,
            kind: QudsCompletionKind.classType,
            detail: '${stmt.kind} ${stmt.name}',
            documentation: stmt.documentation ?? 'Exported from `$wsPath`.',
            sortPriority: 15,
          ));
        } else if (stmt is Binding && !stmt.name.startsWith('_')) {
          addUnique(QudsCompletionItem(
            label: stmt.name,
            insertText: stmt.name,
            kind: stmt.mode == BindingMode.constant
                ? QudsCompletionKind.constant
                : QudsCompletionKind.variable,
            detail: stmt.type != null
                ? '${stmt.name}: ${stmt.type} ($wsPath)'
                : 'binding ($wsPath)',
            sortPriority: 16,
          ));
        }
      }
    } catch (_) {
      // Ignore parse errors in incomplete sibling files.
    }
    final result = List<QudsCompletionItem>.unmodifiable(items);
    if (isRoot) {
      if (_workspaceSymbolCache.length >= 128) {
        _workspaceSymbolCache.remove(_workspaceSymbolCache.keys.first);
      }
      _workspaceSymbolCache[cacheKey] = (depSources: deps, items: result);
    }
    return result;
  }

  List<QudsCompletionItem> _collectLocalSymbols(String source) {
    final items = <QudsCompletionItem>[];
    try {
      final program = tryParseQudsSource(source, '<complete>', partial: true);
      if (program == null) return items;
      for (final stmt in program.statements) {
        if (stmt is FunctionDeclaration) {
          final params = stmt.parameters
              .map((p) => p.type == '<infer>' ? p.name : '${p.name}: ${p.type}')
              .join(', ');
          final ret = stmt.returnType != null && stmt.returnType!.isNotEmpty
              ? ' -> ${stmt.returnType}'
              : '';
          items.add(QudsCompletionItem(
            label: stmt.name,
            insertText: '${stmt.name}(',
            kind: QudsCompletionKind.function,
            detail: '${stmt.name}($params)$ret',
            documentation: stmt.documentation,
            sortPriority: 8,
          ));
        } else if (stmt is ClassDeclaration) {
          items.add(QudsCompletionItem(
            label: stmt.name,
            insertText: stmt.name,
            kind: QudsCompletionKind.classType,
            detail: '${stmt.kind} ${stmt.name}',
            documentation: stmt.documentation,
            sortPriority: 9,
          ));
        } else if (stmt is Binding) {
          items.add(QudsCompletionItem(
            label: stmt.name,
            insertText: stmt.name,
            kind: stmt.mode == BindingMode.constant
                ? QudsCompletionKind.constant
                : QudsCompletionKind.variable,
            detail: stmt.type ?? 'local binding',
            sortPriority: 10,
          ));
        }
      }
    } catch (_) {
      // Fallback regex scan for variables/functions in broken code
      final bindRe = RegExp(
          r'^(?:var\s+|const\s+|shadow\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=',
          multiLine: true);
      for (final m in bindRe.allMatches(source)) {
        final name = m.group(1)!;
        items.add(QudsCompletionItem(
          label: name,
          insertText: name,
          kind: QudsCompletionKind.variable,
          detail: 'local binding',
          sortPriority: 10,
        ));
      }
    }
    return items;
  }

  QudsCompletionItem? _findLocalSymbol(String source, String name) {
    for (final item in _collectLocalSymbols(source)) {
      if (item.label == name) return item;
    }
    return null;
  }

  String _inferReceiverType(String source, String receiver, Object? live) {
    if (live is List) return 'List';
    if (live is String) return 'String';
    if (live is Map) return 'Map';
    if (live is Set) return 'Set';
    if (live is num) return 'num';
    final esc = RegExp.escape(receiver);
    if (RegExp('\\b$esc\\s*(?::\\s*List[^=]*)?=\\s*\\[').hasMatch(source)) {
      return 'List';
    }
    if (RegExp('\\b$esc\\s*(?::\\s*String)?=\\s*["\']').hasMatch(source)) {
      return 'String';
    }
    if (RegExp('\\b$esc\\s*(?::\\s*Map[^=]*)?=\\s*map:').hasMatch(source)) {
      return 'Map';
    }
    if (RegExp('\\b$esc\\s*=\\s*Vec2\\(').hasMatch(source)) return 'Vec2';
    return 'Object';
  }

  List<(String, String, QudsCompletionKind)> _membersForCommonType(
      String type) {
    switch (type) {
      case 'List':
        return const [
          ('length', 'int', QudsCompletionKind.property),
          ('isEmpty', 'bool', QudsCompletionKind.property),
          ('isNotEmpty', 'bool', QudsCompletionKind.property),
          ('first', 'T', QudsCompletionKind.property),
          ('last', 'T', QudsCompletionKind.property),
          ('add', 'add(value: T) -> void', QudsCompletionKind.method),
          (
            'addAll',
            'addAll(items: Iterable<T>) -> void',
            QudsCompletionKind.method
          ),
          ('map', 'map(fn: (T) -> R) -> List<R>', QudsCompletionKind.method),
          (
            'where',
            'where(test: (T) -> bool) -> List<T>',
            QudsCompletionKind.method
          ),
          (
            'fold',
            'fold(init: R, combine: (R, T) -> R) -> R',
            QudsCompletionKind.method
          ),
          (
            'join',
            'join(separator: String = "") -> String',
            QudsCompletionKind.method
          ),
          ('sort', 'sort([compare]) -> void', QudsCompletionKind.method),
          (
            'contains',
            'contains(element: Object?) -> bool',
            QudsCompletionKind.method
          ),
          (
            'sublist',
            'sublist(start: int, [end: int]) -> List<T>',
            QudsCompletionKind.method
          ),
          ('toSet', 'toSet() -> Set<T>', QudsCompletionKind.method),
        ];
      case 'String':
        return const [
          ('length', 'int', QudsCompletionKind.property),
          ('isEmpty', 'bool', QudsCompletionKind.property),
          ('trim', 'trim() -> String', QudsCompletionKind.method),
          (
            'split',
            'split(pattern: String) -> List<String>',
            QudsCompletionKind.method
          ),
          (
            'contains',
            'contains(other: String) -> bool',
            QudsCompletionKind.method
          ),
          (
            'startsWith',
            'startsWith(prefix: String) -> bool',
            QudsCompletionKind.method
          ),
          (
            'endsWith',
            'endsWith(suffix: String) -> bool',
            QudsCompletionKind.method
          ),
          (
            'replaceAll',
            'replaceAll(from: String, to: String) -> String',
            QudsCompletionKind.method
          ),
          ('toLowerCase', 'toLowerCase() -> String', QudsCompletionKind.method),
          ('toUpperCase', 'toUpperCase() -> String', QudsCompletionKind.method),
          (
            'substring',
            'substring(start: int, [end: int]) -> String',
            QudsCompletionKind.method
          ),
        ];
      case 'Map':
        return const [
          ('length', 'int', QudsCompletionKind.property),
          ('isEmpty', 'bool', QudsCompletionKind.property),
          ('keys', 'List<K>', QudsCompletionKind.property),
          ('values', 'List<V>', QudsCompletionKind.property),
          ('entries', 'List<MapEntry<K, V>>', QudsCompletionKind.property),
          (
            'containsKey',
            'containsKey(key: Object?) -> bool',
            QudsCompletionKind.method
          ),
          ('remove', 'remove(key: Object?) -> V?', QudsCompletionKind.method),
        ];
      case 'num':
        return const [
          ('abs', 'abs() -> num', QudsCompletionKind.method),
          ('floor', 'floor() -> int', QudsCompletionKind.method),
          ('ceil', 'ceil() -> int', QudsCompletionKind.method),
          ('round', 'round() -> int', QudsCompletionKind.method),
          (
            'clamp',
            'clamp(low: num, high: num) -> num',
            QudsCompletionKind.method
          ),
          ('toDouble', 'toDouble() -> double', QudsCompletionKind.method),
          ('toInt', 'toInt() -> int', QudsCompletionKind.method),
          (
            'toStringAsFixed',
            'toStringAsFixed(digits: int) -> String',
            QudsCompletionKind.method
          ),
        ];
      case 'Vec2':
        return const [
          ('x', 'double', QudsCompletionKind.field),
          ('y', 'double', QudsCompletionKind.field),
        ];
      default:
        return const [
          ('toString', 'toString() -> String', QudsCompletionKind.method),
        ];
    }
  }

  List<QudsCompletionItem> _coreBuiltinCompletions() => const [
        QudsCompletionItem(
          label: 'print',
          insertText: 'print ',
          kind: QudsCompletionKind.function,
          detail: 'print(value: Object?) -> void',
          documentation: 'Prints a value to the output stream.',
          sortPriority: 28,
        ),
        QudsCompletionItem(
          label: 'range',
          insertText: 'range(',
          kind: QudsCompletionKind.function,
          detail: 'range(start: int, end: int) -> Range<int>',
          documentation: 'Inclusive integer range from start through end.',
          sortPriority: 28,
        ),
        QudsCompletionItem(
          label: 'min',
          insertText: 'min(',
          kind: QudsCompletionKind.function,
          detail: 'min(a: num, b: num) -> num',
          documentation: 'Returns the smaller of two numbers.',
          sortPriority: 28,
        ),
        QudsCompletionItem(
          label: 'max',
          insertText: 'max(',
          kind: QudsCompletionKind.function,
          detail: 'max(a: num, b: num) -> num',
          documentation: 'Returns the larger of two numbers.',
          sortPriority: 28,
        ),
        QudsCompletionItem(
          label: 'Ok',
          insertText: 'Ok(',
          kind: QudsCompletionKind.function,
          detail: 'Ok(value: T) -> Result<T, Never>',
          documentation: 'Wraps a successful Result value.',
          sortPriority: 29,
        ),
        QudsCompletionItem(
          label: 'Error',
          insertText: 'Error(',
          kind: QudsCompletionKind.function,
          detail: 'Error(error: E) -> Result<Never, E>',
          documentation: 'Wraps an error Result value.',
          sortPriority: 29,
        ),
      ];

  QudsCompletionKind _kindFromSdk(String kind) => switch (kind) {
        'function' => QudsCompletionKind.function,
        'class' => QudsCompletionKind.classType,
        'constant' => QudsCompletionKind.constant,
        _ => QudsCompletionKind.variable,
      };

  static const _sceneBuilderMethods = <(String, String, String)>[
    (
      'point',
      'point(id: String, x, y, draggable: bool = false, label: String?, color: String?)',
      'Adds a 2D point or draggable handle to the scene.'
    ),
    (
      'segment',
      'segment(id: String, a, b, color: String?, dashed: bool = false)',
      'Adds a finite line segment between two points.'
    ),
    (
      'line',
      'line(id: String, a, b, color: String?, dashed: bool = false)',
      'Adds an infinite line passing through two points.'
    ),
    (
      'circle',
      'circle(id: String, center, radius: double, stroke: String?, fill: String?)',
      'Adds a circle with center and radius.'
    ),
    (
      'arc',
      'arc(id: String, center, radius: double, startAngle: double, endAngle: double)',
      'Adds a circular arc in radians.'
    ),
    (
      'polygon',
      'polygon(id: String, points: List, stroke: String?, fill: String?)',
      'Adds a closed or open polygon.'
    ),
    (
      'mesh',
      'mesh(prefix: String, triangles: List, vertices: List?)',
      'Adds a triangulated mesh (accepts triangulatePolygon output directly).'
    ),
    (
      'vector',
      'vector(id: String, origin, tip, label: String?, color: String?)',
      'Adds a directed 2D vector arrow.'
    ),
    (
      'angle',
      'angle(id: String, a, vertex, b, showDegrees: bool = true)',
      'Measures and displays the angle ∠AVB.'
    ),
    (
      'curve',
      'curve(id: String, points: List, color: String?, gradient: List<String>?, progress: double = 1.0, glow: bool = false, showHead: bool = false)',
      'Adds a smooth parametric curve with optional multi-stop color gradient, progressive drawing, glow, and live drawing head.'
    ),
    (
      'trail',
      'trail(id: String, points: List, color: String?, gradient: List<String>?, glow: bool = true)',
      'Adds a luminous motion trail along recent positions.'
    ),
    (
      'readout',
      'readout(label: String, value: Object?, unit: String?, color: String?)',
      'Attaches a live telemetry reading badge to the scene HUD.'
    ),
    (
      'metrics',
      'metrics(values: Map<String, Object?>)',
      'Attaches multiple live telemetry readings from a map to the scene HUD.'
    ),
    (
      'label',
      'label(id: String, point, text: String, color: String?)',
      'Adds a text label at world coordinates.'
    ),
    (
      'render',
      'render() -> QudsGeometrySceneOutput',
      'Emits the completed interactive geometry scene to the host UI.'
    ),
  ];

  static const _qudsSnippets = <QudsCompletionItem>[
    QudsCompletionItem(
      label: 'for-in',
      insertText: 'for item in items:\n  print item',
      kind: QudsCompletionKind.snippet,
      detail: 'For-in loop',
      isSnippet: true,
      sortPriority: 60,
    ),
    QudsCompletionItem(
      label: 'if-else',
      insertText: 'if condition:\n  \nelse:\n  ',
      kind: QudsCompletionKind.snippet,
      detail: 'If / else block',
      isSnippet: true,
      sortPriority: 60,
    ),
    QudsCompletionItem(
      label: 'viz-scene',
      insertText:
          'use quds:viz as viz\nscene = viz.scene(title: "Geometry", grid: true, interactive: true)\nscene.point("A", 0.0, 0.0, draggable: true)\nscene.render()',
      kind: QudsCompletionKind.snippet,
      detail: 'Interactive 2D geometry scene template',
      isSnippet: true,
      sortPriority: 61,
    ),
  ];

  List<QudsFoldRange> _computeFoldRanges(String source) =>
      computeFoldRangesForSource(source);

  static final RegExp _multilineHeaderOpenerRe = RegExp(
    r'^(?:if|else\s+if|elif|while|for|guard|match|when|fn|async|class|value|sealed|abstract|enum|interface|mixin|extension)\b',
  );

  /// Computes deduplicated, sorted fold ranges for ALL real Quds blocks:
  /// - Colon-indented blocks (`fn`, `class`, `if`, `else if`, `else`, `for`,
  ///   `while`, `match`, `try`, `catch`, `finally`, `test`, `map:`, `() -> :`,
  ///   Flutter indentation-sugar widgets) including multi-line headers
  /// - Multi-line bracketed blocks (`(...)`, `[...]`, `{...}`) such as
  ///   `ui.page(...)`, `ui.column(...)`, `children: [...]`, `MaterialApp(...)`
  /// - Multi-line triple-quoted strings (`"""..."""`, `'''...'''`)
  /// - Multi-line block comments (`/* ... */`)
  static List<QudsFoldRange> computeFoldRangesForSource(String source) {
    if (source.isEmpty) return const [];
    final lines = source.split('\n');
    final bestEndByStart = <int, int>{};

    void recordRange(int startLine, int endLine) {
      if (startLine < 1 || endLine <= startLine || endLine > lines.length) {
        return;
      }
      final prev = bestEndByStart[startLine];
      if (prev == null || endLine > prev) {
        bestEndByStart[startLine] = endLine;
      }
    }

    int indentOf(String line) {
      var n = 0;
      while (n < line.length) {
        final c = line.codeUnitAt(n);
        if (c == 0x20) {
          n++;
        } else if (c == 0x09) {
          n += 2;
        } else {
          break;
        }
      }
      return n;
    }

    int trimBlockEnd(int startLine, int rawEndLine, int headerIndent) {
      var end = rawEndLine;
      while (end > startLine) {
        final raw = lines[end - 1];
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          end--;
          continue;
        }
        if (trimmed.startsWith('#') && indentOf(raw) <= headerIndent) {
          end--;
          continue;
        }
        break;
      }
      return end;
    }

    int? nextNonBlankLineIndex(int fromIdx) {
      for (var j = fromIdx; j < lines.length; j++) {
        final t = lines[j].trim();
        if (t.isNotEmpty && !t.startsWith('#')) return j;
      }
      return null;
    }

    final indentStack = <({int startLine, int indent, int bracketDepth})>[];
    final bracketStack = <({int openChar, int startLine})>[];

    var blockCommentDepth = 0;
    var blockCommentStartLine = 0;
    int? tripleQuoteChar;
    var tripleQuoteStartLine = 0;

    for (var i = 0; i < lines.length; i++) {
      final lineNum = i + 1;
      final raw = lines[i];
      final trimmed = raw.trim();
      final inMultilineLiteralAtStart =
          blockCommentDepth > 0 || tripleQuoteChar != null;
      final lineStartDepth = bracketStack.length;
      final ind = indentOf(raw);

      // Only close colon-indented blocks on real code lines outside multi-line
      // strings/comments when indentation returns to or past the header indent
      // at the same (or shallower) bracket nesting depth.
      if (!inMultilineLiteralAtStart &&
          trimmed.isNotEmpty &&
          !trimmed.startsWith('#') &&
          !trimmed.startsWith('//')) {
        while (indentStack.isNotEmpty) {
          final top = indentStack.last;
          if (lineStartDepth > top.bracketDepth) break;
          if (ind > top.indent) break;
          indentStack.removeLast();
          final end = trimBlockEnd(top.startLine, lineNum - 1, top.indent);
          recordRange(top.startLine, end);
        }
      }

      // Scan characters on this line tracking strings, comments, brackets, and
      // the last non-whitespace code character outside comments/strings.
      var j = 0;
      final len = raw.length;
      int? singleLineQuote;
      var escaped = false;
      var lastCodeChar = -1;

      while (j < len) {
        final c = raw.codeUnitAt(j);

        // Inside nested `/* ... */` block comment
        if (blockCommentDepth > 0) {
          if (c == 0x2F && j + 1 < len && raw.codeUnitAt(j + 1) == 0x2A) {
            blockCommentDepth++;
            j += 2;
            continue;
          }
          if (c == 0x2A && j + 1 < len && raw.codeUnitAt(j + 1) == 0x2F) {
            blockCommentDepth--;
            j += 2;
            if (blockCommentDepth == 0 && lineNum > blockCommentStartLine) {
              recordRange(blockCommentStartLine, lineNum);
            }
            continue;
          }
          j++;
          continue;
        }

        // Inside multi-line triple-quoted string `"""..."""` or `'''...'''`
        if (tripleQuoteChar != null) {
          if (c == 0x5C && j + 1 < len) {
            j += 2;
            continue;
          }
          if (c == tripleQuoteChar &&
              j + 2 < len &&
              raw.codeUnitAt(j + 1) == tripleQuoteChar &&
              raw.codeUnitAt(j + 2) == tripleQuoteChar) {
            tripleQuoteChar = null;
            j += 3;
            lastCodeChar = c;
            if (lineNum > tripleQuoteStartLine) {
              recordRange(tripleQuoteStartLine, lineNum);
            }
            continue;
          }
          j++;
          continue;
        }

        // Inside single-line string literal
        if (singleLineQuote != null) {
          if (escaped) {
            escaped = false;
            j++;
            continue;
          }
          if (c == 0x5C) {
            escaped = true;
            j++;
            continue;
          }
          if (c == singleLineQuote) {
            singleLineQuote = null;
            lastCodeChar = c;
          }
          j++;
          continue;
        }

        // Whitespace
        if (c == 0x20 || c == 0x09 || c == 0x0D) {
          j++;
          continue;
        }

        // Line comment `#` or `//`
        if (c == 0x23 ||
            (c == 0x2F && j + 1 < len && raw.codeUnitAt(j + 1) == 0x2F)) {
          break;
        }

        // Block comment start `/*`
        if (c == 0x2F && j + 1 < len && raw.codeUnitAt(j + 1) == 0x2A) {
          blockCommentDepth = 1;
          blockCommentStartLine = lineNum;
          j += 2;
          continue;
        }

        // String start (`"""`, `'''`, `"`, `'`)
        if (c == 0x22 || c == 0x27) {
          if (j + 2 < len &&
              raw.codeUnitAt(j + 1) == c &&
              raw.codeUnitAt(j + 2) == c) {
            tripleQuoteChar = c;
            tripleQuoteStartLine = lineNum;
            j += 3;
            lastCodeChar = c;
            continue;
          }
          singleLineQuote = c;
          escaped = false;
          lastCodeChar = c;
          j++;
          continue;
        }

        // Opening bracket: `(`, `[`, `{`
        if (c == 0x28 || c == 0x5B || c == 0x7B) {
          bracketStack.add((openChar: c, startLine: lineNum));
          lastCodeChar = c;
          j++;
          continue;
        }

        // Closing bracket: `)`, `]`, `}`
        if (c == 0x29 || c == 0x5D || c == 0x7D) {
          final wantOpen = c == 0x29 ? 0x28 : (c == 0x5D ? 0x5B : 0x7B);
          // Match nearest matching opener (resilient to mid-edit typos)
          for (var k = bracketStack.length - 1; k >= 0; k--) {
            if (bracketStack[k].openChar == wantOpen) {
              final opened = bracketStack[k];
              bracketStack.removeRange(k, bracketStack.length);
              if (lineNum > opened.startLine) {
                recordRange(opened.startLine, lineNum);
              }
              break;
            }
          }
          lastCodeChar = c;
          j++;
          continue;
        }

        lastCodeChar = c;
        j++;
      }

      // Close any colon blocks that lived inside a bracket pair closed on this line
      final lineEndDepth = bracketStack.length;
      while (indentStack.isNotEmpty &&
          indentStack.last.bracketDepth > lineEndDepth) {
        final top = indentStack.removeLast();
        final end = trimBlockEnd(top.startLine, lineNum - 1, top.indent);
        recordRange(top.startLine, end);
      }

      // Detect colon-indented block header (`... :`)
      if (blockCommentDepth == 0 &&
          tripleQuoteChar == null &&
          lastCodeChar == 0x3A) {
        var openLine = lineNum;
        var openIndent = ind;
        final nextIdx = nextNonBlankLineIndex(i + 1);
        if (nextIdx != null) {
          final nextInd = indentOf(lines[nextIdx]);
          if (nextInd <= openIndent) {
            // Handle multi-line `if` / `while` / `for` header whose continuation
            // line ending with `:` is indented deeper than the block body.
            for (var back = i - 1; back >= 0 && back >= i - 6; back--) {
              final prevRaw = lines[back];
              final prevTrim = prevRaw.trim();
              if (prevTrim.isEmpty || prevTrim.startsWith('#')) break;
              if (_stripInlineCommentForFold(prevRaw)
                  .trimRight()
                  .endsWith(':')) {
                break;
              }
              final prevInd = indentOf(prevRaw);
              if (prevInd < nextInd &&
                  _multilineHeaderOpenerRe.hasMatch(prevTrim)) {
                openLine = back + 1;
                openIndent = prevInd;
                break;
              }
            }
          }
        }
        indentStack.add((
          startLine: openLine,
          indent: openIndent,
          bracketDepth: lineEndDepth,
        ));
      }
    }

    while (indentStack.isNotEmpty) {
      final top = indentStack.removeLast();
      final end = trimBlockEnd(top.startLine, lines.length, top.indent);
      recordRange(top.startLine, end);
    }

    final result = <QudsFoldRange>[
      for (final e in bestEndByStart.entries)
        QudsFoldRange(startLine: e.key, endLine: e.value),
    ]..sort((a, b) => a.startLine.compareTo(b.startLine));
    return result;
  }

  static String _stripInlineCommentForFold(String line) {
    String? quote;
    var escaped = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (quote != null) {
        if (ch == '\\') {
          escaped = true;
        } else if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == '#') {
        return line.substring(0, i);
      }
    }
    return line;
  }

  List<int> _computeLineStarts(String source) {
    final starts = <int>[0];
    for (var i = 0; i < source.length; i++) {
      if (source.codeUnitAt(i) == 10) starts.add(i + 1);
    }
    return starts;
  }

  int _offsetFromLineStarts(
      List<int> starts, int line, int column, int maxLen) {
    final l = (line - 1).clamp(0, starts.length - 1);
    final c = (column - 1).clamp(0, maxLen);
    return (starts[l] + c).clamp(0, maxLen);
  }

  int _offsetForLineColumn(String source, int line, int column) =>
      _offsetFromLineStarts(
          _computeLineStarts(source), line, column, source.length);

  (int, int)? _wordRangeAt(String source, int offset) {
    if (offset < 0 || offset > source.length) return null;
    bool isWord(int c) =>
        (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95 ||
        c >= 0x80;
    var idx = offset;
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
    return (start, end);
  }

  String? _diagnosticHint(String code, String message) {
    if (message.contains('Expected :')) {
      return 'Quds blocks start with `:` followed by an indented block.';
    }
    if (message.contains('indentation') || message.contains('indent')) {
      return 'Use consistent 2-space indentation for blocks.';
    }
    if (code == 'E200') {
      return 'Check variable or function spelling, or declare it before use.';
    }
    if (code == 'E202') {
      return 'Bindings without `var` are immutable. Prefix with `var` to reassign.';
    }
    if (code == 'E212') {
      return 'Check the number and names of arguments against the function signature.';
    }
    return null;
  }

  /// Returns a warm, beginner-friendly explanation of [diag] in Arabic or
  /// English so developers understand *why* an issue occurred and how to fix it.
  static String explainDiagnostic(
    QudsEditorDiagnostic diag, {
    bool isArabic = false,
  }) {
    final code = diag.code;
    final msg = diag.message;
    if (code == 'E200') {
      final m = RegExp(r'`([^`]+)`').firstMatch(msg);
      final name = m?.group(1) ?? '';
      final hint = diag.help;
      if (isArabic) {
        final sug = hint != null && hint.startsWith('Did you mean `')
            ? ' هل تقصد `${hint.substring('Did you mean `'.length, hint.lastIndexOf('`'))}`؟'
            : '';
        return 'الاسم `$name` غير معرّف في هذا النطاق. تأكد من الإملاء أو عرّفه قبل استخدامه.$sug';
      }
      return hint != null ? '$msg $hint' : msg;
    }
    if (code == 'E202') {
      final m = RegExp(r'`([^`]+)`|"([^"]+)"|binding\s+(\w+)').firstMatch(msg);
      final name = m?.group(1) ?? m?.group(2) ?? m?.group(3) ?? 'x';
      return isArabic
          ? 'المتغير `$name` ثابت (غير قابل للتغيير). أضف كلمة `var` قبل تعريفه (`var $name = ...`) أو اضغط إصلاح تلقائي.'
          : 'Binding `$name` is immutable by default. Add `var` before its declaration (`var $name = ...`) or tap Auto-Fix.';
    }
    if (code == 'E201') {
      return isArabic
          ? 'تم تعريف هذه الدالة أو المتغير بنفس التوقيع أكثر من مرة في نفس النطاق. غيّر الاسم أو المعاملات.'
          : 'This function or binding signature is declared more than once in the same scope. Rename it or vary its parameters.';
    }
    if (code == 'E211') {
      final hint = diag.help;
      return isArabic
          ? 'هذا العضو غير موجود في الحزمة المستوردة. تأكد من الإملاء أو جرّب الإكمال التلقائي بعد النقطة.'
          : (hint != null
              ? '$msg $hint'
              : 'That member is not exported by the imported module. Check spelling or use autocomplete after `.`.');
    }
    if (code == 'E212') {
      return isArabic
          ? 'عدم تطابق في معاملات الدالة (عدد خاطئ أو اسم معامل غير موجود). ${diag.help ?? ""}'
              .trim()
          : (diag.help != null ? '$msg ${diag.help}' : msg);
    }
    if (code == 'E213') {
      return isArabic
          ? 'هذا الحقل أو الدالة غير موجودة في هذا الصنف. ${diag.help ?? ""}'
              .trim()
          : (diag.help != null ? '$msg ${diag.help}' : msg);
    }
    if (code == 'E300') {
      return isArabic
          ? 'عدم توافق في النوع أو سياق `async/await`. ${diag.help ?? ""}'
              .trim()
          : (diag.help != null ? '$msg ${diag.help}' : msg);
    }
    if (code == 'W001') {
      return isArabic
          ? 'متغير محلي غير مستخدم. يمكنك حذفه أو إضافة `_` في بدايته.'
          : msg;
    }
    if (code == 'W002') {
      return isArabic
          ? 'استيراد غير مستخدم في هذا الملف — يمكنك إزالته لتنظيف الكود.'
          : msg;
    }
    if (code == 'W003') {
      return isArabic
          ? 'كود ميت لن يُنفّذ أبداً لوجود `return` أو `throw` أو `break` قبله.'
          : msg;
    }
    if (code == 'W004') {
      return isArabic
          ? 'المتغير معرّف بـ `var` لكنه لم يتغير أبداً — يفضّل إزالة `var` ليصبح ثابتاً.'
          : msg;
    }
    if (msg.contains('Expected :')) {
      return isArabic
          ? 'الكتل في Quds تبدأ بنقطتين `:` متبوعةً بمسافتين بادئتين في السطر التالي.'
          : 'Blocks in Quds start with `:` followed by an indented block on the next line.';
    }
    if (msg.contains('indent') || msg.contains('indentation')) {
      return isArabic
          ? 'تأكّد من تناسق المسافات البادئة (مسافتان لكل مستوى).'
          : 'Check block indentation consistency (2 spaces per nesting level).';
    }
    return msg;
  }
}
