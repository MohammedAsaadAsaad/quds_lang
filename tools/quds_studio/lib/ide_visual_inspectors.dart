import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart' show QudsModel3DData, parseObjModel3D;

import 'editor_vscode_features.dart';

/// A curated Quds 1.2 code snippet for the IDE Smart Snippets & UI Palette.
class QudsSnippetItem {
  const QudsSnippetItem({
    required this.id,
    required this.trigger,
    required this.category,
    required this.titleAr,
    required this.titleEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.code,
  });

  final String id;
  final String trigger;
  final String category;
  final String titleAr;
  final String titleEn;
  final String descriptionAr;
  final String descriptionEn;
  final String code;

  String title(bool isArabic) => isArabic ? titleAr : titleEn;
  String description(bool isArabic) => isArabic ? descriptionAr : descriptionEn;
}

/// Built-in Quds 1.2 Smart Snippets & UI Palette catalog (Point 14).
const List<QudsSnippetItem> qudsSmartSnippets = [
  QudsSnippetItem(
    id: 'ui_screen',
    trigger: 'ui_screen',
    category: 'UI',
    titleAr: 'شاشة واجهة تفاعلية (quds:ui)',
    titleEn: 'Declarative UI Screen (quds:ui)',
    descriptionAr: 'شاشة كاملة مع حالة تفاعلية وزر وبطاقة',
    descriptionEn: 'Full interactive screen with state, card & action button',
    code: '''use quds:ui as ui

var count = 0

render() -> :
  return ui.scaffold(
    title: "Quds App",
    body: ui.column(
      children: [
        ui.card(
          title: "Counter",
          subtitle: "Current value: \$count",
        ),
        ui.button(
          text: "Increment +1",
          onTap: () -> :
            count = count + 1
            ui.refresh()
        ),
      ],
    ),
  )

ui.run(render)
''',
  ),
  QudsSnippetItem(
    id: 'ui_card',
    trigger: 'ui_card',
    category: 'UI',
    titleAr: 'بطاقة إحصاءات عصرية (ui.card)',
    titleEn: 'Modern Stat Card (ui.card)',
    descriptionAr: 'بطاقة مقاييس أنيقة جاهزة للإدراج داخل عمود أو صف',
    descriptionEn: 'Polished metric card ready to drop into any layout',
    code: '''ui.card(
  title: "Active Users",
  subtitle: "1,284 online (+14%)",
)''',
  ),
  QudsSnippetItem(
    id: 'ui_canvas',
    trigger: 'ui_canvas',
    category: '2D / Graphics',
    titleAr: 'لوحة رسم 2D تفاعلية (ui.canvas)',
    titleEn: '2D Interactive Canvas (ui.canvas)',
    descriptionAr: 'رسم أشكال هندسية ومخططات على لوحة 2D سريعة',
    descriptionEn: 'Draw vector shapes & live visualizations on a 2D canvas',
    code: '''use quds:ui as ui

ui.canvas(
  width: 420,
  height: 260,
  commands: [
    {"op": "fill_rect", "x": 0, "y": 0, "w": 420, "h": 260, "color": "#0F172A"},
    {"op": "circle", "cx": 210, "cy": 130, "r": 64, "color": "#38BDF8"},
    {"op": "text", "x": 150, "y": 225, "text": "Quds 2D Canvas", "color": "#E2E8F0"},
  ],
)''',
  ),
  QudsSnippetItem(
    id: 'ui_viewport3d',
    trigger: 'ui_viewport3d',
    category: '3D',
    titleAr: 'مشهد ثلاثي الأبعاد (ui.viewport3d)',
    titleEn: '3D Viewport Scene (ui.viewport3d)',
    descriptionAr: 'كاميرا 3D ومكعب مضاء قابل للدوران التفاعلي',
    descriptionEn: 'Lit 3D viewport with camera and rotating geometry',
    code: '''use quds:ui as ui

ui.viewport3d(
  width: 480,
  height: 320,
  camera: {"x": 0, "y": 2.2, "z": 5.5},
  meshes: [
    {"kind": "cube", "x": 0, "y": 0, "z": 0, "size": 1.6, "color": "#38BDF8"},
  ],
)''',
  ),
  QudsSnippetItem(
    id: 'uv_shader_obj',
    trigger: 'uv_shader_obj',
    category: '3D / Shader',
    titleAr: 'مجسم OBJ بخامة شيدر UV',
    titleEn: '3D OBJ Mesh + UV Shader Texture',
    descriptionAr: 'تحميل مجسم .obj وتغطيته بخامة quds:shader إجرائية',
    descriptionEn: 'Load a .obj mesh and map a procedural quds:shader texture',
    code: '''use quds:shader as shader
use quds:ui as ui

tex = shader.render_preset("cyber_grid", width: 128, height: 128, time: 0.5)
ui.viewport3d(
  width: 480,
  height: 320,
  meshes: [
    {"kind": "obj", "path": "assets/model.obj", "texture": tex},
  ],
)''',
  ),
  QudsSnippetItem(
    id: 'shader_preset',
    trigger: 'shader_preset',
    category: 'Shader',
    titleAr: 'مؤثر شيدر إجرائي (quds:shader)',
    titleEn: 'Procedural Shader Preset (quds:shader)',
    descriptionAr: 'توليد نسيج شيدر بلازما / شبكي مبرمج في Quds',
    descriptionEn:
        'Generate a procedural plasma or grid texture with quds:shader',
    code: '''use quds:shader as shader

frame = shader.render_preset("aurora_plasma", width: 96, height: 96, time: 1.2)
print("Shader frame ready")''',
  ),
  QudsSnippetItem(
    id: 'web_route',
    trigger: 'web_route',
    category: 'Web',
    titleAr: 'مسار خادم ويب JSON (quds:web)',
    titleEn: 'HTTP Web JSON Route (quds:web)',
    descriptionAr: 'إنشاء نقطة API سريعة ترجع JSON على خادم Quds',
    descriptionEn: 'Create a fast JSON HTTP endpoint with quds:web',
    code: '''use quds:web as web

app = web.app()

app.get("/api/health", (req) -> :
  return web.json({"status": "ok", "engine": "quds"})
)

web.serve(app, port: 8080)''',
  ),
  QudsSnippetItem(
    id: 'mcp_tool',
    trigger: 'mcp_tool',
    category: 'AI / MCP',
    titleAr: 'أداة ذكاء اصطناعي (quds:mcp)',
    titleEn: 'AI MCP Tool Definition (quds:mcp)',
    descriptionAr: 'تعريف أداة MCP قابلة للاستدعاء من نماذج الذكاء الاصطناعي',
    descriptionEn: 'Expose a structured tool via quds:mcp',
    code: '''use quds:mcp as mcp

server = mcp.server("quds-assistant")
server.tool("summarize_metrics", (args) -> :
  return {"ok": true, "summary": "All systems nominal"}
)''',
  ),
  QudsSnippetItem(
    id: 'table_query',
    trigger: 'table_query',
    category: 'Data',
    titleAr: 'تحليل بيانات جدولي (quds:table)',
    titleEn: 'DataFrame Query Pipeline (quds:table)',
    descriptionAr: 'تصفية وترتيب بيانات جدولية باستخدام quds:table',
    descriptionEn: 'Filter, sort & aggregate tabular rows with quds:table',
    code: '''use quds:table as table

rows = [
  {"city": "Al-Quds", "score": 98},
  {"city": "Amman", "score": 92},
]
df = table.from_rows(rows)
print(df.count())''',
  ),
  QudsSnippetItem(
    id: 'workers_map',
    trigger: 'workers_map',
    category: 'Concurrency',
    titleAr: 'معالجة متوازية (quds:workers)',
    titleEn: 'Parallel Workers Map (quds:workers)',
    descriptionAr: 'تنفيذ حسابات متوازية على خيوط متعددة',
    descriptionEn: 'Run CPU-bound tasks concurrently with quds:workers',
    code: '''use quds:workers as workers

nums = [1, 2, 3, 4, 5, 6]
squares = workers.map(nums, (n) -> n * n)
print(squares)''',
  ),
  QudsSnippetItem(
    id: 'quds_class',
    trigger: 'quds_class',
    category: 'Core',
    titleAr: 'صنف Quds كامل (class)',
    titleEn: 'Quds Class Template',
    descriptionAr: 'هيكل صنف مع خصائص وباني ودالة عرض',
    descriptionEn: 'Class declaration with fields, constructor, and method',
    code: '''class Point:
  x: double
  y: double

  Point(this.x, this.y)

  describe() -> String:
    return "(\$x, \$y)"
''',
  ),
  QudsSnippetItem(
    id: 'quds_test',
    trigger: 'quds_test',
    category: 'Testing',
    titleAr: 'اختبار وحدة Quds',
    titleEn: 'Quds Unit Test Case',
    descriptionAr: 'اختبار تلقائي قابل للتنفيذ عبر quds test',
    descriptionEn: 'Executable unit test compatible with quds test',
    code: '''test("addition works", () -> :
  result = 2 + 2
  expect(result, 4)
)''',
  ),
];

/// Interactive 3D Wavefront `.obj` Mesh Inspector Widget (Point 13).
///
/// Parses real `.obj` source via `parseObjModel3D`, lets users drag to orbit
/// (yaw/pitch), zoom in/out, switch between Shaded / Wireframe / UV-Check
/// modes, and inspect exact vertex, triangle, normal & UV metrics.
class QudsObj3dInspectorWidget extends StatefulWidget {
  const QudsObj3dInspectorWidget({
    super.key,
    required this.filePath,
    required this.objSource,
    required this.isDark,
    required this.isArabic,
    this.onEditRaw,
  });

  final String filePath;
  final String objSource;
  final bool isDark;
  final bool isArabic;
  final VoidCallback? onEditRaw;

  @override
  State<QudsObj3dInspectorWidget> createState() =>
      _QudsObj3dInspectorWidgetState();
}

class _QudsObj3dInspectorWidgetState extends State<QudsObj3dInspectorWidget> {
  double _yaw = 0.62;
  double _pitch = 0.34;
  double _zoom = 1.0;
  int _renderMode = 0; // 0 = Shaded, 1 = Wireframe, 2 = UV Check
  QudsModel3DData? _model;
  String? _parseError;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(covariant QudsObj3dInspectorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.objSource != widget.objSource) {
      _parse();
    }
  }

  void _parse() {
    try {
      _model = parseObjModel3D(widget.objSource, normalize: true);
      _parseError = null;
    } catch (e) {
      _model = null;
      _parseError = '$e';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF8FAFC);
    final barBg =
        widget.isDark ? const Color(0xFF252526) : const Color(0xFFEFF3F8);
    final border =
        widget.isDark ? const Color(0xFF2B2B2B) : const Color(0xFFE2E8F0);
    final fg =
        widget.isDark ? const Color(0xFFCCCCCC) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF8C8C8C) : const Color(0xFF64748B);
    final model = _model;
    final hasUvs = (model?.uvs?.isNotEmpty ?? false);

    return Container(
      key: const Key('ide_obj_3d_inspector'),
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: barBg,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.view_in_ar_rounded,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${widget.isArabic ? 'عارض 3D OBJ' : '3D OBJ Inspector'} — ${widget.filePath}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (model != null) ...[
                  _ObjStatChip(
                    label: '${model.vertexCount} V',
                    color: const Color(0xFF38BDF8),
                  ),
                  const SizedBox(width: 4),
                  _ObjStatChip(
                    label: '${model.triangleCount} Tri',
                    color: const Color(0xFF4EC9B0),
                  ),
                  const SizedBox(width: 4),
                  _ObjStatChip(
                    label: hasUvs ? 'UV ✓' : 'No UV',
                    color: hasUvs
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 8),
                ],
                _ModeChip(
                  key: const Key('obj_mode_shaded'),
                  label: widget.isArabic ? 'مظلل' : 'Shaded',
                  selected: _renderMode == 0,
                  onTap: () => setState(() => _renderMode = 0),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  key: const Key('obj_mode_wire'),
                  label: widget.isArabic ? 'شبكي' : 'Wire',
                  selected: _renderMode == 1,
                  onTap: () => setState(() => _renderMode = 1),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  key: const Key('obj_mode_uv'),
                  label: 'UV',
                  selected: _renderMode == 2,
                  onTap: () => setState(() => _renderMode = 2),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip:
                      widget.isArabic ? 'إعادة ضبط الكاميرا' : 'Reset Camera',
                  onPressed: () => setState(() {
                    _yaw = 0.62;
                    _pitch = 0.34;
                    _zoom = 1.0;
                  }),
                  icon: Icon(Icons.center_focus_strong_rounded,
                      size: 16, color: muted),
                  visualDensity: VisualDensity.compact,
                ),
                if (widget.onEditRaw != null)
                  TextButton.icon(
                    key: const Key('obj_edit_raw_btn'),
                    onPressed: widget.onEditRaw,
                    icon: const Icon(Icons.code_rounded, size: 14),
                    label: Text(
                      widget.isArabic ? 'تحرير النص' : 'Edit Source',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _parseError != null || model == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        _parseError ?? 'Empty .obj mesh',
                        style: const TextStyle(color: Color(0xFFEF4444)),
                      ),
                    ),
                  )
                : Stack(
                    children: [
                      GestureDetector(
                        key: const Key('obj_orbit_canvas'),
                        onPanUpdate: (d) {
                          setState(() {
                            _yaw += d.delta.dx * 0.012;
                            _pitch = (_pitch + d.delta.dy * 0.012)
                                .clamp(-1.45, 1.45);
                          });
                        },
                        child: SizedBox.expand(
                          child: CustomPaint(
                            painter: _ObjMeshPainter(
                              model: model,
                              yaw: _yaw,
                              pitch: _pitch,
                              zoom: _zoom,
                              renderMode: _renderMode,
                              isDark: widget.isDark,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: barBg.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: border),
                          ),
                          child: Text(
                            widget.isArabic
                                ? 'اسحب لتدوير المجسم • زاوية ${(57.3 * _yaw).round()}°'
                                : 'Drag to orbit • Yaw ${(57.3 * _yaw).round()}°',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: muted,
                              fontFamily: 'JetBrainsMono',
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: barBg.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => setState(() =>
                                    _zoom = (_zoom - 0.15).clamp(0.4, 2.5)),
                                child: Icon(Icons.remove_rounded,
                                    size: 16, color: fg),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  '${(_zoom * 100).round()}%',
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 10.5,
                                    color: fg,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() =>
                                    _zoom = (_zoom + 0.15).clamp(0.4, 2.5)),
                                child: Icon(Icons.add_rounded,
                                    size: 16, color: fg),
                              ),
                            ],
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
}

class _ObjStatChip extends StatelessWidget {
  const _ObjStatChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF007ACC) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected
                ? const Color(0xFF007ACC)
                : const Color(0xFF64748B).withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}

class _ObjMeshPainter extends CustomPainter {
  const _ObjMeshPainter({
    required this.model,
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.renderMode,
    required this.isDark,
  });

  final QudsModel3DData model;
  final double yaw;
  final double pitch;
  final double zoom;
  final int renderMode;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle perspective ground grid
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06)
      ..strokeWidth = 1.0;
    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final verts = model.vertices;
    final indices = model.indices;
    if (verts.isEmpty || indices.isEmpty) return;

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final scale = math.min(size.width, size.height) * 0.34 * zoom;

    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    final vCount = model.vertexCount;
    final px = List<double>.filled(vCount, 0);
    final py = List<double>.filled(vCount, 0);
    final pz = List<double>.filled(vCount, 0);

    for (var i = 0; i < vCount; i++) {
      final vx = verts[i * 3];
      final vy = verts[i * 3 + 1];
      final vz = verts[i * 3 + 2];

      final rx = vx * cosY - vz * sinY;
      final rz1 = vx * sinY + vz * cosY;
      final ry = vy * cosP - rz1 * sinP;
      final rz = vy * sinP + rz1 * cosP;

      final persp = 3.2 / math.max(0.6, 3.2 - rz);
      px[i] = cx + rx * scale * persp;
      py[i] = cy - ry * scale * persp;
      pz[i] = rz;
    }

    final triCount = model.triangleCount;
    final tris = <(int, double)>[];
    for (var t = 0; t < triCount; t++) {
      final a = indices[t * 3];
      final b = indices[t * 3 + 1];
      final c = indices[t * 3 + 2];
      if (a >= vCount || b >= vCount || c >= vCount) continue;
      final depth = (pz[a] + pz[b] + pz[c]) / 3.0;
      tris.add((t, depth));
    }
    tris.sort((x, y) => x.$2.compareTo(y.$2));

    final wirePaint = Paint()
      ..color = renderMode == 1
          ? const Color(0xFF38BDF8)
          : const Color(0xFF0F172A).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = renderMode == 1 ? 1.15 : 0.7;

    final uvs = model.uvs;
    for (final (t, _) in tris) {
      final a = indices[t * 3];
      final b = indices[t * 3 + 1];
      final c = indices[t * 3 + 2];

      final path = Path()
        ..moveTo(px[a], py[a])
        ..lineTo(px[b], py[b])
        ..lineTo(px[c], py[c])
        ..close();

      if (renderMode != 1) {
        final ux = px[b] - px[a];
        final uy = py[b] - py[a];
        final vx = px[c] - px[a];
        final vy = py[c] - py[a];
        final cross = (ux * vy - uy * vx);
        final shade = (0.38 + 0.56 * (cross.abs() / (cross.abs() + 1800.0)))
            .clamp(0.25, 0.98);
        Color fillColor;
        if (renderMode == 2 && uvs != null && a * 2 + 1 < uvs.length) {
          final u = uvs[a * 2].abs() % 1.0;
          final v = uvs[a * 2 + 1].abs() % 1.0;
          final checker = (((u * 8).floor() + (v * 8).floor()) % 2) == 0;
          fillColor = checker
              ? Color.fromRGBO(
                  (56 * shade + 80).round().clamp(0, 255),
                  (189 * shade + 40).round().clamp(0, 255),
                  248,
                  0.92,
                )
              : Color.fromRGBO(
                  (244 * shade).round().clamp(0, 255),
                  (114 * shade).round().clamp(0, 255),
                  (182 * shade).round().clamp(0, 255),
                  0.92,
                );
        } else {
          fillColor = Color.fromRGBO(
            (46 * shade + 24).round().clamp(0, 255),
            (156 * shade + 36).round().clamp(0, 255),
            (225 * shade + 30).round().clamp(0, 255),
            0.9,
          );
        }
        canvas.drawPath(path, Paint()..color = fillColor);
      }
      canvas.drawPath(path, wirePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ObjMeshPainter old) =>
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.zoom != zoom ||
      old.renderMode != renderMode ||
      old.model != model;
}

/// Interactive Image Asset Inspector (`.png`/`.jpg`/`.webp`/`.gif`) (Point 13).
class QudsImageAssetInspectorWidget extends StatefulWidget {
  const QudsImageAssetInspectorWidget({
    super.key,
    required this.filePath,
    required this.diskPath,
    required this.isDark,
    required this.isArabic,
  });

  final String filePath;
  final String diskPath;
  final bool isDark;
  final bool isArabic;

  @override
  State<QudsImageAssetInspectorWidget> createState() =>
      _QudsImageAssetInspectorWidgetState();
}

class _QudsImageAssetInspectorWidgetState
    extends State<QudsImageAssetInspectorWidget> {
  double _zoom = 1.0;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF8FAFC);
    final barBg =
        widget.isDark ? const Color(0xFF252526) : const Color(0xFFEFF3F8);
    final border =
        widget.isDark ? const Color(0xFF2B2B2B) : const Color(0xFFE2E8F0);
    final fg =
        widget.isDark ? const Color(0xFFCCCCCC) : const Color(0xFF0F172A);
    final file = File(widget.diskPath);
    final exists = file.existsSync();
    final kb = exists ? (file.lengthSync() / 1024.0).toStringAsFixed(1) : '0';

    return Container(
      key: const Key('ide_image_asset_inspector'),
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: barBg,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.image_outlined,
                    size: 16, color: Color(0xFFF472B6)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${widget.filePath} ($kb KB)',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700, color: fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      setState(() => _zoom = (_zoom - 0.25).clamp(0.25, 3.0)),
                  icon: Icon(Icons.zoom_out_rounded, size: 16, color: fg),
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  '${(_zoom * 100).round()}%',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono', fontSize: 11, color: fg),
                ),
                IconButton(
                  onPressed: () =>
                      setState(() => _zoom = (_zoom + 0.25).clamp(0.25, 3.0)),
                  icon: Icon(Icons.zoom_in_rounded, size: 16, color: fg),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Expanded(
            child: exists
                ? Center(
                    child: InteractiveViewer(
                      minScale: 0.25,
                      maxScale: 4.0,
                      child: Transform.scale(
                        scale: _zoom,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: widget.isDark
                                ? const Color(0xFF2D2D2D)
                                : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: border),
                          ),
                          child: Image.file(
                            file,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Text(
                              widget.isArabic
                                  ? 'تعذر فك ترميز الصورة'
                                  : 'Unable to decode image',
                              style: const TextStyle(color: Color(0xFFEF4444)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      widget.isArabic
                          ? 'ملف الصورة غير موجود على القرص بعد'
                          : 'Image file not found on disk',
                      style: TextStyle(color: fg.withValues(alpha: 0.7)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Authentic VS Code Git Diff Viewer (Unified & Side-by-Side) (Point 11).
class QudsDiffViewerWidget extends StatefulWidget {
  const QudsDiffViewerWidget({
    super.key,
    required this.filePath,
    required this.originalText,
    required this.modifiedText,
    required this.isDark,
    required this.isArabic,
    required this.onRevert,
    required this.onClose,
  });

  final String filePath;
  final String originalText;
  final String modifiedText;
  final bool isDark;
  final bool isArabic;
  final VoidCallback onRevert;
  final VoidCallback onClose;

  @override
  State<QudsDiffViewerWidget> createState() => _QudsDiffViewerWidgetState();
}

class _QudsDiffViewerWidgetState extends State<QudsDiffViewerWidget> {
  bool _sideBySide = false;

  @override
  Widget build(BuildContext context) {
    final diffLines = computeLineDiff(widget.originalText, widget.modifiedText);
    var added = 0;
    var removed = 0;
    for (final d in diffLines) {
      if (d.kind == 'added') added++;
      if (d.kind == 'removed') removed++;
    }

    final bg =
        widget.isDark ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF);
    final barBg =
        widget.isDark ? const Color(0xFF252526) : const Color(0xFFF3F3F3);
    final border =
        widget.isDark ? const Color(0xFF2B2B2B) : const Color(0xFFE2E8F0);
    final fg =
        widget.isDark ? const Color(0xFFD4D4D4) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF8C8C8C) : const Color(0xFF64748B);

    return Container(
      key: const Key('ide_diff_viewer'),
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: barBg,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.difference_outlined,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${widget.filePath} (${widget.isArabic ? 'مقارنة التعديلات' : 'Working Tree Diff'})',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700, color: fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '+$added',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF22C55E),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '-$removed',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFEF4444),
                  ),
                ),
                const SizedBox(width: 10),
                _ModeChip(
                  key: const Key('diff_toggle_mode_btn'),
                  label: _sideBySide
                      ? (widget.isArabic ? 'موحد' : 'Inline')
                      : (widget.isArabic ? 'جنباً إلى جنب' : 'Side-by-Side'),
                  selected: _sideBySide,
                  onTap: () => setState(() => _sideBySide = !_sideBySide),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  key: const Key('diff_revert_btn'),
                  onPressed: widget.onRevert,
                  icon: const Icon(Icons.undo_rounded,
                      size: 14, color: Color(0xFFF59E0B)),
                  label: Text(
                    widget.isArabic ? 'تراجع' : 'Revert',
                    style: const TextStyle(
                        fontSize: 11.5, color: Color(0xFFF59E0B)),
                  ),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
                IconButton(
                  key: const Key('diff_close_btn'),
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: _sideBySide
                  ? _buildSideBySide(diffLines, fg, muted, border)
                  : ListView.builder(
                      itemCount: diffLines.length,
                      itemBuilder: (context, i) {
                        final line = diffLines[i];
                        final isAdd = line.kind == 'added';
                        final isRem = line.kind == 'removed';
                        final rowBg = isAdd
                            ? const Color(0xFF22C55E)
                                .withValues(alpha: widget.isDark ? 0.16 : 0.14)
                            : isRem
                                ? const Color(0xFFEF4444).withValues(
                                    alpha: widget.isDark ? 0.18 : 0.14)
                                : Colors.transparent;
                        final prefix = isAdd ? '+' : (isRem ? '-' : ' ');
                        final prefixCol = isAdd
                            ? const Color(0xFF22C55E)
                            : isRem
                                ? const Color(0xFFEF4444)
                                : muted;
                        return Container(
                          color: rowBg,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  line.oldLine?.toString() ?? '',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    color: muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 32,
                                child: Text(
                                  line.newLine?.toString() ?? '',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11,
                                    color: muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 14,
                                child: Text(
                                  prefix,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: prefixCol,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  line.text,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 12,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideBySide(
    List<QudsDiffLine> diffLines,
    Color fg,
    Color muted,
    Color border,
  ) {
    final leftRows = <QudsDiffLine?>[];
    final rightRows = <QudsDiffLine?>[];
    for (final d in diffLines) {
      if (d.kind == 'context') {
        leftRows.add(d);
        rightRows.add(d);
      } else if (d.kind == 'removed') {
        leftRows.add(d);
        rightRows.add(null);
      } else {
        leftRows.add(null);
        rightRows.add(d);
      }
    }
    return ListView.builder(
      itemCount: leftRows.length,
      itemBuilder: (context, i) {
        final l = leftRows[i];
        final r = rightRows[i];
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  color: l?.kind == 'removed'
                      ? const Color(0xFFEF4444)
                          .withValues(alpha: widget.isDark ? 0.18 : 0.14)
                      : Colors.transparent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          l?.oldLine?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10.5,
                              color: muted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l?.text ?? '',
                          style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: fg),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(width: 1, color: border),
              Expanded(
                child: Container(
                  color: r?.kind == 'added'
                      ? const Color(0xFF22C55E)
                          .withValues(alpha: widget.isDark ? 0.16 : 0.14)
                      : Colors.transparent,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          r?.newLine?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10.5,
                              color: muted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r?.text ?? '',
                          style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: fg),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
