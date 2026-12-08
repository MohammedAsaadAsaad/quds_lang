/// Point 15: Sandboxed AI Tool-Calling & MCP Runtime (`quds:mcp`).
///
/// Automatically extracts `@tool`-annotated Quds functions (or explicitly
/// registered Quds functions), generates MCP / OpenAI-compatible JSON Schemas
/// from their typed parameter lists, enforces strict runtime argument type
/// validation and policy capability checks, and records every tool invocation.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:convert';

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'policy.dart';
import 'values.dart';
import 'values.dart' as qv show qudsTypeName;

/// Descriptor for one sandboxed Quds function exposed as an MCP/AI tool.
class QudsMcpToolDescriptor {
  const QudsMcpToolDescriptor({
    required this.name,
    required this.description,
    required this.callable,
    required this.parameters,
    this.requiredCapability,
    this.readOnly = true,
  });

  final String name;
  final String description;
  final Object callable;
  final List<Parameter> parameters;
  final String? requiredCapability;
  final bool readOnly;

  /// Generates standard MCP / OpenAI JSON Schema for this tool's arguments.
  Map<String, Object?> toMcpSchema() {
    final props = <String, Object?>{};
    final required = <String>[];
    for (final p in parameters) {
      final rawType = p.type.trim();
      final nullable = rawType.endsWith('?');
      final base =
          nullable ? rawType.substring(0, rawType.length - 1) : rawType;
      final jsonType = switch (base) {
        'int' => 'integer',
        'double' || 'num' => 'number',
        'bool' => 'boolean',
        'String' => 'string',
        'List' => 'array',
        'Map' => 'object',
        _ => 'string',
      };
      props[p.name] = {
        'type': jsonType,
        'qudsType': rawType,
        if (p.defaultValue != null) 'hasDefault': true,
      };
      if (!nullable && p.defaultValue == null) {
        required.add(p.name);
      }
    }
    return {
      'name': name,
      'description': description,
      'inputSchema': {
        'type': 'object',
        'properties': props,
        'required': required,
        'additionalProperties': false,
      },
      'annotations': {
        'readOnlyHint': readOnly,
        if (requiredCapability != null)
          'requiredCapability': requiredCapability,
      },
    };
  }
}

/// Recorded execution audit of an MCP tool call.
class QudsMcpCallRecord {
  const QudsMcpCallRecord({
    required this.toolName,
    required this.arguments,
    required this.succeeded,
    required this.elapsedMicros,
    this.result,
    this.error,
  });

  final String toolName;
  final Map<String, Object?> arguments;
  final bool succeeded;
  final int elapsedMicros;
  final Object? result;
  final String? error;

  Map<String, Object?> toJson() => {
        'toolName': toolName,
        'arguments': arguments,
        'succeeded': succeeded,
        'elapsedMs': elapsedMicros / 1000.0,
        if (result != null) 'result': '$result',
        if (error != null) 'error': error,
      };
}

/// Registry & strict sandboxed dispatcher for `@tool` Quds functions.
class QudsMcpToolRegistry implements QudsMemberObject {
  QudsMcpToolRegistry({required this.getPolicy});

  final QudsExecutionPolicy Function() getPolicy;
  final Map<String, QudsMcpToolDescriptor> _tools = {};
  final List<QudsMcpCallRecord> _history = [];

  @override
  String get qudsTypeName => 'McpToolRegistry';

  List<QudsMcpToolDescriptor> get tools =>
      _tools.values.toList(growable: false);
  List<QudsMcpCallRecord> get history => List.unmodifiable(_history);

  /// Registers a Quds function as an MCP tool with auto-extracted parameter schema.
  QudsMcpToolDescriptor registerFunction(
    QudsUserFunction fn, {
    String? name,
    String? description,
    String? requiredCapability,
    bool readOnly = true,
  }) {
    final toolName = name ?? fn.name;
    final desc = description ?? 'Quds tool `$toolName`';
    final spec = QudsMcpToolDescriptor(
      name: toolName,
      description: desc,
      callable: fn,
      parameters: fn.parameters,
      requiredCapability: requiredCapability,
      readOnly: readOnly,
    );
    _tools[toolName] = spec;
    return spec;
  }

  /// Scans Quds [source] for `@tool(...)` annotated top-level functions and
  /// registers their live [QudsUserFunction] instances looked up via [lookupFn].
  List<QudsMcpToolDescriptor> registerAnnotatedFromSource(
    String source,
    Object? Function(String name) lookupFn, {
    String file = '<mcp>',
  }) {
    final tokens = Lexer().tokenize(source, file: file);
    final program = Parser(tokens).parse();
    final added = <QudsMcpToolDescriptor>[];
    for (final stmt in program.statements) {
      if (stmt is! FunctionDeclaration) continue;
      Metadata? toolMeta;
      for (final m in stmt.annotations) {
        if (m.name == 'tool') {
          toolMeta = m;
          break;
        }
      }
      if (toolMeta == null) continue;
      final rawLive = lookupFn(stmt.name);
      final live = rawLive is QudsUserFunction
          ? rawLive
          : (rawLive is QudsNativeFunction ? rawLive.promotedFrom : null);
      if (live == null) continue;

      String? desc;
      String? cap;
      var readOnly = true;
      for (final arg in toolMeta.arguments) {
        final lit = arg.value is Literal ? (arg.value as Literal).value : null;
        if (arg.name == null && lit is String && desc == null) {
          desc = lit;
        } else if (arg.name == 'description' && lit is String) {
          desc = lit;
        } else if (arg.name == 'capability' && lit is String) {
          cap = lit;
        } else if (arg.name == 'readOnly' && lit is bool) {
          readOnly = lit;
        }
      }
      added.add(registerFunction(
        live,
        description: desc,
        requiredCapability: cap,
        readOnly: readOnly,
      ));
    }
    return added;
  }

  /// Returns the MCP `tools/list` schema payload.
  List<Map<String, Object?>> listToolSchemas() =>
      [for (final t in _tools.values) t.toMcpSchema()];

  /// Validates arguments & capability policy, then invokes the registered tool.
  Future<Map<String, Object?>> invokeTool(
    String name,
    Map<String, Object?> arguments,
    Future<Object?> Function(
            Object?, List<Object?>, Map<String, Object?>, SourceSpan)
        invokeCallable,
    SourceSpan span,
  ) async {
    final sw = Stopwatch()..start();
    final spec = _tools[name];
    if (spec == null) {
      final hints = qudsSuggestSimilar(name, _tools.keys);
      final msg = hints.isEmpty
          ? 'Unknown MCP tool `$name`.'
          : 'Unknown MCP tool `$name`. Did you mean ${hints.map((h) => '`$h`').join(' or ')}?';
      sw.stop();
      _history.add(QudsMcpCallRecord(
        toolName: name,
        arguments: arguments,
        succeeded: false,
        elapsedMicros: sw.elapsedMicroseconds,
        error: msg,
      ));
      return {
        'isError': true,
        'error': msg,
        'content': [
          {'type': 'text', 'text': msg},
        ],
      };
    }

    // 1. Strict capability check (including active timed/one-time leases!)
    if (spec.requiredCapability != null) {
      final policy = getPolicy();
      try {
        await policy.authorizeCall(
          functionName: 'mcp:$name',
          positional: const [],
          named: arguments,
          span: span,
          requiredCapability: spec.requiredCapability,
        );
      } catch (err) {
        sw.stop();
        _history.add(QudsMcpCallRecord(
          toolName: name,
          arguments: arguments,
          succeeded: false,
          elapsedMicros: sw.elapsedMicroseconds,
          error: '$err',
        ));
        return {
          'isError': true,
          'error': '$err',
          'capabilityDenied': spec.requiredCapability,
          'content': [
            {'type': 'text', 'text': '$err'},
          ],
        };
      }
    }

    // 2. Strict JSON Schema parameter & type validation!
    final positional = <Object?>[];
    for (final p in spec.parameters) {
      final provided = arguments.containsKey(p.name);
      final val = arguments[p.name];
      final rawType = p.type.trim();
      final nullable = rawType.endsWith('?');
      final base =
          nullable ? rawType.substring(0, rawType.length - 1) : rawType;

      if (!provided) {
        if (!nullable && p.defaultValue == null) {
          final msg = 'MCP tool `$name` missing required argument `${p.name}`.';
          sw.stop();
          _history.add(QudsMcpCallRecord(
            toolName: name,
            arguments: arguments,
            succeeded: false,
            elapsedMicros: sw.elapsedMicroseconds,
            error: msg,
          ));
          return {
            'isError': true,
            'error': msg,
            'content': [
              {'type': 'text', 'text': msg},
            ],
          };
        }
        continue;
      }

      if (val == null && !nullable && base != 'any' && base != 'Object') {
        final msg = 'MCP tool `$name` argument `${p.name}` cannot be null.';
        sw.stop();
        _history.add(QudsMcpCallRecord(
          toolName: name,
          arguments: arguments,
          succeeded: false,
          elapsedMicros: sw.elapsedMicroseconds,
          error: msg,
        ));
        return {
          'isError': true,
          'error': msg,
          'content': [
            {'type': 'text', 'text': msg},
          ],
        };
      }

      if (val != null && !_matchesSchemaType(val, base)) {
        final msg =
            'MCP tool `$name` argument `${p.name}` expected `$rawType`, got `${qv.qudsTypeName(val)}`.';
        sw.stop();
        _history.add(QudsMcpCallRecord(
          toolName: name,
          arguments: arguments,
          succeeded: false,
          elapsedMicros: sw.elapsedMicroseconds,
          error: msg,
        ));
        return {
          'isError': true,
          'error': msg,
          'content': [
            {'type': 'text', 'text': msg},
          ],
        };
      }
      positional.add(base == 'double' && val is int ? val.toDouble() : val);
    }

    // 3. Sandboxed execution!
    try {
      final result =
          await invokeCallable(spec.callable, positional, const {}, span);
      sw.stop();
      _history.add(QudsMcpCallRecord(
        toolName: name,
        arguments: arguments,
        succeeded: true,
        elapsedMicros: sw.elapsedMicroseconds,
        result: result,
      ));
      return {
        'isError': false,
        'structuredContent': result,
        'elapsedMs': sw.elapsedMicroseconds / 1000.0,
        'content': [
          {'type': 'text', 'text': qudsFormatValue(result)},
        ],
      };
    } catch (err) {
      sw.stop();
      _history.add(QudsMcpCallRecord(
        toolName: name,
        arguments: arguments,
        succeeded: false,
        elapsedMicros: sw.elapsedMicroseconds,
        error: '$err',
      ));
      return {
        'isError': true,
        'error': '$err',
        'content': [
          {'type': 'text', 'text': '$err'},
        ],
      };
    }
  }

  static bool _matchesSchemaType(Object val, String base) {
    return switch (base) {
      'int' => val is int,
      'double' || 'num' => val is num,
      'bool' => val is bool,
      'String' => val is String,
      'List' => val is List,
      'Map' => val is Map,
      _ => true,
    };
  }

  @override
  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'count' => _tools.length,
      'listTools' => QudsNativeFunction(
          'Mcp.listTools',
          (pos, named, ctx) => listToolSchemas(),
          isSync: true,
        ),
      'schemasJson' => QudsNativeFunction(
          'Mcp.schemasJson',
          (pos, named, ctx) => jsonEncode(listToolSchemas()),
          isSync: true,
        ),
      'history' => QudsNativeFunction(
          'Mcp.history',
          (pos, named, ctx) => [for (final h in _history) h.toJson()],
          isSync: true,
        ),
      _ => throw QudsRuntimeException(
          'McpToolRegistry has no member `$name`.', span),
    };
  }
}

/// Builds the `quds:mcp` [QudsHostModule] bound to a session's [QudsMcpToolRegistry].
QudsHostModule buildQudsMcpModule(QudsMcpToolRegistry registry) {
  return QudsHostModule(
    uri: 'quds:mcp',
    description:
        'Sandboxed AI Tool-Calling & MCP Runtime with automatic JSON Schema generation from Quds typed functions and strict capability enforcement.',
    exports: {
      'register': QudsNativeFunction('mcp.register', (pos, named, ctx) {
        final rawFn = pos.isNotEmpty ? pos[0] : null;
        final userFn = rawFn is QudsUserFunction
            ? rawFn
            : (rawFn is QudsNativeFunction ? rawFn.promotedFrom : null);
        if (userFn == null) {
          throw QudsRuntimeException(
            'mcp.register(fn, description: ..., capability: ...) requires a Quds function.',
            ctx.span,
          );
        }
        final spec = registry.registerFunction(
          userFn,
          name: named['name']?.toString(),
          description: named['description']?.toString(),
          requiredCapability: named['capability']?.toString(),
          readOnly: named['readOnly'] != false,
        );
        return spec.toMcpSchema();
      }, isSync: true),
      'listTools': QudsNativeFunction(
        'mcp.listTools',
        (pos, named, ctx) => registry.listToolSchemas(),
        isSync: true,
      ),
      'schemasJson': QudsNativeFunction(
        'mcp.schemasJson',
        (pos, named, ctx) => jsonEncode(registry.listToolSchemas()),
        isSync: true,
      ),
      'call': QudsNativeFunction('mcp.call', (pos, named, ctx) {
        if (pos.isEmpty || pos[0] is! String) {
          throw QudsRuntimeException(
            'mcp.call(toolName, argsMap) requires a tool name String.',
            ctx.span,
          );
        }
        final toolName = pos[0] as String;
        final args = <String, Object?>{};
        if (pos.length > 1 && pos[1] is Map) {
          for (final e in (pos[1] as Map).entries) {
            args['${e.key}'] = e.value;
          }
        }
        return registry.invokeTool(
            toolName, args, ctx.invokeCallable, ctx.span);
      }),
      'history': QudsNativeFunction(
        'mcp.history',
        (pos, named, ctx) => [for (final h in registry.history) h.toJson()],
        isSync: true,
      ),
    },
  );
}
