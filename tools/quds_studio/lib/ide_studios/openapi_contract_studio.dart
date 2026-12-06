/// OpenAPI 3.1 / Swagger contract viewer and typed Quds API client generator.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import 'api_collections_studio.dart' show discoverQudsWebRoutes;

// =============================================================================
// #4 — OpenAPI 3.1 / Swagger Contract Studio & Typed API Client Generator
// =============================================================================

/// Builds a valid OpenAPI 3.1.0 specification map from `@web.*` decorators
String _routeOpName(String method, String path) {
  final clean = path
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${method.toLowerCase()}_${clean.isEmpty ? 'root' : clean}';
}

/// discovered across workspace `.quds` files.
Map<String, Object?> buildOpenApi31Spec(
  Map<String, String> projectFiles, {
  String title = 'Quds Web API',
  String version = '1.0.0',
}) {
  final routes = discoverQudsWebRoutes(projectFiles);
  final paths = <String, Map<String, Object?>>{};

  for (final r in routes) {
    final methodKey = r.method.toLowerCase();
    final opId = _routeOpName(r.method, r.path);
    final pathEntry = paths.putIfAbsent(r.path, () => <String, Object?>{});

    // Detect @web.requireFields([...]) near route
    final fileSrc = projectFiles[r.filePath] ?? '';
    final reqFields = <String>[];
    final reqMatch = RegExp(
      r'@web\.requireFields\(\s*\[([^\]]*)\]\s*\)',
    ).firstMatch(fileSrc);
    if (reqMatch != null) {
      for (final m
          in RegExp(r'''['"]([^'"]+)['"]''').allMatches(reqMatch.group(1)!)) {
        reqFields.add(m.group(1)!);
      }
    }

    final op = <String, Object?>{
      'operationId': opId,
      'summary': '${r.method} ${r.path} (${r.filePath})',
      'tags': [r.filePath.split('/').first],
      'responses': {
        if (r.method == 'POST')
          '201': {
            'description': 'Created successfully',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'ok': {'type': 'boolean'},
                    'id': {'type': 'string'},
                  },
                },
              },
            },
          }
        else
          '200': {
            'description': 'OK',
            'content': {
              'application/json': {
                'schema': {
                  'type': 'object',
                  'properties': {
                    'ok': {'type': 'boolean'},
                  },
                },
              },
            },
          },
      },
    };

    if ((r.method == 'POST' || r.method == 'PUT' || r.method == 'PATCH') &&
        reqFields.isNotEmpty) {
      op['requestBody'] = {
        'required': true,
        'content': {
          'application/json': {
            'schema': {
              'type': 'object',
              'required': reqFields,
              'properties': {
                for (final f in reqFields) f: {'type': 'string'},
              },
            },
          },
        },
      };
    }

    pathEntry[methodKey] = op;
  }

  return {
    'openapi': '3.1.0',
    'info': {
      'title': title,
      'version': version,
      'description': 'Auto-generated from Quds @web.* route decorators',
    },
    'servers': [
      {'url': 'http://localhost:8080', 'description': 'Local Quds Web Server'},
    ],
    'paths': paths,
  };
}

/// Generates a clean typed Quds 1.2 HTTP API client from discovered routes.
String generateTypedQudsApiClient(Map<String, String> projectFiles) {
  final routes = discoverQudsWebRoutes(projectFiles);
  final buf = StringBuffer()
    ..writeln('use quds:http as http')
    ..writeln('')
    ..writeln('# Auto-generated Typed Quds API Client (OpenAPI 3.1)')
    ..writeln('class ApiClient:')
    ..writeln('  baseUrl: String')
    ..writeln('')
    ..writeln('  new(baseUrl: String = "http://localhost:8080"):')
    ..writeln('    this.baseUrl = baseUrl')
    ..writeln('');

  for (final r in routes) {
    final fnName = _routeOpName(r.method, r.path);
    final hasBody =
        r.method == 'POST' || r.method == 'PUT' || r.method == 'PATCH';
    if (hasBody) {
      buf
        ..writeln('  $fnName(payload: Map<String, Object?>) -> Object?:')
        ..writeln(
            '    return http.${r.method.toLowerCase()}("\${baseUrl}${r.path}", body: payload)')
        ..writeln('');
    } else {
      buf
        ..writeln('  $fnName() -> Object?:')
        ..writeln(
            '    return http.${r.method.toLowerCase()}("\${baseUrl}${r.path}")')
        ..writeln('');
    }
  }
  return buf.toString();
}

/// Feature #4 — Interactive OpenAPI 3.1 / Swagger Contract Studio.
class QudsOpenApiStudioWidget extends StatefulWidget {
  const QudsOpenApiStudioWidget({
    super.key,
    required this.projectFiles,
    required this.arabic,
    required this.isDark,
    required this.onExportOpenApiJson,
    required this.onInsertClientCode,
    required this.onClose,
  });

  final Map<String, String> projectFiles;
  final bool arabic;
  final bool isDark;
  final ValueChanged<String> onExportOpenApiJson;
  final ValueChanged<String> onInsertClientCode;
  final VoidCallback onClose;

  @override
  State<QudsOpenApiStudioWidget> createState() =>
      _QudsOpenApiStudioWidgetState();
}

class _QudsOpenApiStudioWidgetState extends State<QudsOpenApiStudioWidget> {
  int _selectedIdx = 0;
  int _viewMode = 0; // 0 = Swagger UI, 1 = OpenAPI 3.1 JSON, 2 = Typed Client
  String? _statusMsg;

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

    final routes = discoverQudsWebRoutes(widget.projectFiles);
    final spec = buildOpenApi31Spec(widget.projectFiles);
    final specJson = const JsonEncoder.withIndent('  ').convert(spec);
    final clientCode = generateTypedQudsApiClient(widget.projectFiles);
    final activeRoute = routes.isEmpty
        ? null
        : routes[_selectedIdx.clamp(0, routes.length - 1)];

    return Material(
      key: const Key('ide_openapi_studio_view'),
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
                const Icon(Icons.api_rounded,
                    size: 18, color: Color(0xFF10B981)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.arabic
                        ? 'استوديو OpenAPI 3.1 وSwagger التفاعلي (${routes.length} مسار)'
                        : 'OpenAPI 3.1 & Swagger Contract Studio (${routes.length} endpoints)',
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SegmentedButton<int>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    const ButtonSegment(
                        value: 0,
                        label: Text('Swagger', style: TextStyle(fontSize: 11))),
                    const ButtonSegment(
                        value: 1,
                        label: Text('JSON', style: TextStyle(fontSize: 11))),
                    ButtonSegment(
                        value: 2,
                        label: Text(widget.arabic ? 'عميل' : 'Client',
                            style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (s) =>
                      setState(() => _viewMode = s.first),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  key: const Key('ide_openapi_export_btn'),
                  onPressed: () {
                    widget.onExportOpenApiJson(specJson);
                    setState(() => _statusMsg = widget.arabic
                        ? 'تم تصدير openapi.json بنجاح'
                        : 'Exported openapi.json');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'تصدير JSON' : 'Export JSON',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 5),
                OutlinedButton.icon(
                  key: const Key('ide_openapi_insert_client_btn'),
                  onPressed: () => widget.onInsertClientCode(clientCode),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  icon: const Icon(Icons.code_rounded, size: 14),
                  label: Text(
                    widget.arabic ? 'توليد عميل' : 'Client',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close, size: 17, color: muted),
                ),
              ],
            ),
          ),
          if (_statusMsg != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(
                '✓ $_statusMsg',
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                // Endpoints sidebar
                SizedBox(
                  width: 300,
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: routes.length,
                      itemBuilder: (ctx, i) {
                        final r = routes[i];
                        final active = i == _selectedIdx;
                        final color = _httpMethodColor(r.method);
                        return InkWell(
                          onTap: () => setState(() => _selectedIdx = i),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: active
                                  ? color.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active ? color : border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        r.method,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w800,
                                          fontSize: 10.5,
                                          color: color,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        r.path,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                          color: text,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_routeOpName(r.method, r.path)}() • ${r.filePath}',
                                  style: TextStyle(fontSize: 11, color: muted),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                // Main contract panel
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: _viewMode == 0 && activeRoute != null
                        ? _buildSwaggerDetails(
                            activeRoute, spec, text, muted, border)
                        : SingleChildScrollView(
                            child: SelectableText(
                              _viewMode == 1 ? specJson : clientCode,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.45,
                                color: text,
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

  Widget _buildSwaggerDetails(
    dynamic route,
    Map<String, Object?> spec,
    Color text,
    Color muted,
    Color border,
  ) {
    final paths = spec['paths'] as Map<String, Object?>? ?? const {};
    final pathMap = paths[route.path] as Map<String, Object?>? ?? const {};
    final op = pathMap[(route.method as String).toLowerCase()]
            as Map<String, Object?>? ??
        const {};
    final color = _httpMethodColor(route.method as String);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  route.method as String,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                route.path as String,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Operation: ${_routeOpName(route.method as String, route.path as String)}() • Source: ${route.filePath} • OpenAPI 3.1.0',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Text(
            widget.arabic ? 'مثال استدعاء cURL' : 'cURL Example',
            style: TextStyle(
                color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SelectableText(
              'curl -X ${route.method} http://localhost:8080${route.path} \\\n  -H "Content-Type: application/json"',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: Color(0xFF7DD3FC),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.arabic ? 'مخطط العقد (Schema)' : 'Operation Contract Schema',
            style: TextStyle(
                color: text, fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SelectableText(
              const JsonEncoder.withIndent('  ').convert(op),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _httpMethodColor(String method) {
    switch (method.toUpperCase()) {
      case 'GET':
        return const Color(0xFF10B981);
      case 'POST':
        return const Color(0xFF3B82F6);
      case 'PUT':
        return const Color(0xFFF59E0B);
      case 'DELETE':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFFA78BFA);
    }
  }
}
