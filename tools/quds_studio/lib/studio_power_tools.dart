/// Quds Studio Developer Joy & Ergonomics Power Tools:
/// 1. `QudsInlineValueBar` — Live numeric scrubber & hex color swatch bar when
///    the editor cursor lands on a number or `#RRGGBB` color literal.
/// 2. `showQudsSceneInspectorSheet` — Visual Tap-to-Inspect explorer for live
///    2D primitives & 3D meshes with 1-tap "Jump to Code".
/// 3. `showQudsStarterBlueprintsDialog` — Ultra-short (~20 line) Starter
///    Blueprints for instant new projects.
/// 4. `showQudsShareProjectDialog` — Export/Import `.qproj` project bundles
///    with Copy/Paste & a pure-Flutter visual share matrix badge.
/// 5. `QudsInteractiveQuest` + `showQudsQuestsSheet` — Hands-on 2-minute
///    interactive coding challenges with automatic live goal verification.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';

// ============================================================================
// 1. INLINE VALUE SCRUBBER & HEX COLOR PICKER
// ============================================================================

/// A numeric or `#RRGGBB` literal detected at the cursor in the code editor.
class QudsInlineToken {
  const QudsInlineToken({
    required this.start,
    required this.end,
    required this.raw,
    required this.isColor,
    this.numberValue,
    this.isFloat = false,
  });

  final int start;
  final int end;
  final String raw;
  final bool isColor;
  final double? numberValue;
  final bool isFloat;

  static final RegExp _hexRe = RegExp(r'#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?');
  static final RegExp _numRe =
      RegExp(r'(?<![A-Za-z0-9_])-?\d+(?:\.\d+)?(?![A-Za-z0-9_])');
  static final RegExp _foldBadgeRe =
      RegExp(r'  #\s*▸\s*\.\.\.\s*\(\d+\s+lines?\)\s*\[fold:\d+\]$');

  /// Inspects [text] around [cursorOffset] for a hex color or numeric literal.
  static QudsInlineToken? detectAt(String text, int cursorOffset) {
    if (text.isEmpty || cursorOffset < 0 || cursorOffset > text.length) {
      return null;
    }
    final lineStart =
        cursorOffset == 0 ? 0 : text.lastIndexOf('\n', cursorOffset - 1) + 1;
    final nextNl = text.indexOf('\n', cursorOffset);
    final lineEnd = nextNl < 0 ? text.length : nextNl;
    final fullLine = text.substring(lineStart, lineEnd);
    final badgeMatch =
        fullLine.contains('[fold:') ? _foldBadgeRe.firstMatch(fullLine) : null;
    final codeEnd = badgeMatch != null ? badgeMatch.start : fullLine.length;
    final col = cursorOffset - lineStart;
    if (col > codeEnd) return null;
    final line = fullLine.substring(0, codeEnd);

    for (final m in _hexRe.allMatches(line)) {
      if (col >= m.start && col <= m.end) {
        return QudsInlineToken(
          start: lineStart + m.start,
          end: lineStart + m.end,
          raw: m.group(0)!,
          isColor: true,
        );
      }
    }
    for (final m in _numRe.allMatches(line)) {
      if (col >= m.start && col <= m.end) {
        final raw = m.group(0)!;
        final val = double.tryParse(raw);
        if (val != null && val.isFinite) {
          return QudsInlineToken(
            start: lineStart + m.start,
            end: lineStart + m.end,
            raw: raw,
            isColor: false,
            numberValue: val,
            isFloat: raw.contains('.'),
          );
        }
      }
    }
    return null;
  }
}

/// Compact inline live-tuning bar displayed when the cursor rests on a number
/// or `#RRGGBB` color literal.
class QudsInlineValueBar extends StatelessWidget {
  const QudsInlineValueBar({
    super.key,
    required this.token,
    required this.isDark,
    required this.isArabic,
    required this.onReplaceLiteral,
  });

  final QudsInlineToken token;
  final bool isDark;
  final bool isArabic;
  final void Function(int start, int end, String replacement) onReplaceLiteral;

  static const List<String> _swatches = <String>[
    '#38BDF8',
    '#2563EB',
    '#10B981',
    '#22C55E',
    '#FACC15',
    '#F97316',
    '#EF4444',
    '#EC4899',
    '#A855F7',
    '#F8FAFC',
    '#64748B',
    '#0F172A',
  ];

  String _formatNum(double v, bool isFloat) {
    if (!isFloat) return v.round().toString();
    final s = v.toStringAsFixed(v.abs() < 10 ? 2 : 1);
    return s.endsWith('0') && !s.endsWith('.0')
        ? s.substring(0, s.length - 1)
        : s;
  }

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

    if (token.isColor) {
      Color? curColor;
      final clean = token.raw.substring(1);
      if (clean.length == 6) {
        curColor = Color(int.tryParse('FF$clean', radix: 16) ?? 0xFF38BDF8);
      } else if (clean.length == 8) {
        curColor = Color(int.tryParse(clean, radix: 16) ?? 0xFF38BDF8);
      }
      return Container(
        key: const Key('inline_color_picker_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          border: Border(bottom: BorderSide(color: border)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: curColor ?? const Color(0xFF38BDF8),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                token.raw.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(width: 10),
              for (final hex in _swatches)
                GestureDetector(
                  onTap: () => onReplaceLiteral(token.start, token.end, hex),
                  child: Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color:
                          Color(int.parse('FF${hex.substring(1)}', radix: 16)),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: token.raw.toUpperCase() == hex
                            ? const Color(0xFF38BDF8)
                            : Colors.white30,
                        width: token.raw.toUpperCase() == hex ? 2.2 : 1.0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final val = token.numberValue ?? 0.0;
    if (!val.isFinite || val.abs() > 1e12) {
      return const SizedBox.shrink();
    }
    final span = math.max(10.0, val.abs() * 2.0);
    final minV = (val - span).floorToDouble();
    final maxV = (val + span).ceilToDouble();
    if (!minV.isFinite || !maxV.isFinite || minV >= maxV) {
      return const SizedBox.shrink();
    }
    final step = token.isFloat ? (val.abs() <= 2.0 ? 0.1 : 0.5) : 1.0;

    return Container(
      key: const Key('inline_number_scrubber_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Icon(Icons.tune_rounded,
              size: 15,
              color:
                  isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
          const SizedBox(width: 6),
          Text(
            isArabic ? 'ضبط حي:' : 'Live:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => onReplaceLiteral(
                token.start, token.end, _formatNum(val - step, token.isFloat)),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.remove_circle_outline_rounded, size: 18),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: val.clamp(minV, maxV),
                min: minV,
                max: maxV,
                onChanged: (next) => onReplaceLiteral(
                  token.start,
                  token.end,
                  _formatNum(next, token.isFloat),
                ),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => onReplaceLiteral(
                token.start, token.end, _formatNum(val + step, token.isFloat)),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.add_circle_outline_rounded, size: 18),
            ),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              token.raw,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Color(0xFF38BDF8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 2. VISUAL SCENE INSPECTOR (TAP-TO-INSPECT + JUMP TO CODE)
// ============================================================================

/// Opens a visual inspector sheet for all live entities in a 2D or 3D scene
/// with 1-tap "Jump to Code" by entity ID.
Future<void> showQudsSceneInspectorSheet({
  required BuildContext context,
  required bool isArabic,
  required bool isDark,
  QudsGeometrySceneOutput? scene2d,
  QudsGame3DSceneOutput? scene3d,
  required void Function(String entityId) onJumpToCode,
}) {
  final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
  final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  final sub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

  final entries = <({
    String id,
    String kind,
    String pos,
    String extra,
    String? colorHex,
  })>[];

  if (scene3d != null) {
    for (final m in scene3d.meshes) {
      entries.add((
        id: m.id,
        kind: '3D ${m.kind}',
        pos:
            '(${m.x.toStringAsFixed(1)}, ${m.y.toStringAsFixed(1)}, ${m.z.toStringAsFixed(1)})',
        extra:
            'size: ${m.sx.toStringAsFixed(1)}×${m.sy.toStringAsFixed(1)}×${m.sz.toStringAsFixed(1)} · mat: ${m.material}${m.texture != null ? ' · 🖼️' : ''}',
        colorHex: m.color,
      ));
    }
  } else if (scene2d != null) {
    for (final p in scene2d.primitives) {
      String pos = '';
      String extra = p.kind;
      String? col;
      if (p is QudsGeoRect) {
        pos = '(${p.x.toStringAsFixed(1)}, ${p.y.toStringAsFixed(1)})';
        extra =
            '${p.width.toStringAsFixed(1)}×${p.height.toStringAsFixed(1)}${p.texture != null ? ' · 🖼️' : ''}';
        col = p.fill;
      } else if (p is QudsGeoCircle) {
        pos = '(${p.cx.toStringAsFixed(1)}, ${p.cy.toStringAsFixed(1)})';
        extra =
            'r=${p.radius.toStringAsFixed(2)}${p.texture != null ? ' · 🖼️' : ''}';
        col = p.fill;
      } else if (p is QudsGeoSprite) {
        pos = '(${p.x.toStringAsFixed(1)}, ${p.y.toStringAsFixed(1)})';
        extra =
            '🖼️ ${p.width.toStringAsFixed(1)}×${p.height.toStringAsFixed(1)}';
        col = p.tint;
      } else if (p is QudsGeoPoint) {
        pos = '(${p.x.toStringAsFixed(1)}, ${p.y.toStringAsFixed(1)})';
        col = p.color;
      } else if (p is QudsGeoLabel) {
        pos = '(${p.x.toStringAsFixed(1)}, ${p.y.toStringAsFixed(1)})';
        extra = '"${p.text}"';
        col = p.color;
      }
      entries.add((
        id: p.id,
        kind: '2D ${p.kind}',
        pos: pos,
        extra: extra,
        colorHex: col,
      ));
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: bg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      maxChildSize: 0.85,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.radar_rounded, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isArabic
                        ? '🔍 مفتش كائنات المشهد (${entries.length} عنصر)'
                        : '🔍 Live Scene Inspector (${entries.length} entities)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        isArabic
                            ? 'شغّل مشهداً 2D أو 3D أولاً لفحص عناصره.'
                            : 'Run a 2D or 3D scene first to inspect its entities.',
                        style: TextStyle(color: sub, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final e = entries[i];
                        Color? dot;
                        if (e.colorHex != null &&
                            e.colorHex!.startsWith('#') &&
                            e.colorHex!.length >= 7) {
                          dot = Color(int.tryParse(
                                  'FF${e.colorHex!.substring(1, 7)}',
                                  radix: 16) ??
                              0xFF38BDF8);
                        }
                        return ListTile(
                          dense: true,
                          leading: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: dot ?? const Color(0xFF38BDF8),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white54),
                            ),
                          ),
                          title: Text(
                            '${e.id}  [${e.kind}]',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                          subtitle: Text(
                            '${e.pos}  ·  ${e.extra}',
                            style: TextStyle(fontSize: 11, color: sub),
                          ),
                          trailing: TextButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              onJumpToCode(e.id);
                            },
                            icon:
                                const Icon(Icons.my_location_rounded, size: 15),
                            label: Text(
                              isArabic ? 'للكود' : 'Code',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ============================================================================
// 3. 20-LINE STARTER BLUEPRINTS
// ============================================================================

/// A concise ~20-line ready-to-run Quds starter blueprint.
class QudsStarterBlueprint {
  const QudsStarterBlueprint({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.descAr,
    required this.descEn,
    required this.icon,
    required this.color,
    required this.buildWorkspace,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String descAr;
  final String descEn;
  final IconData icon;
  final Color color;
  final QudsWorkspace Function() buildWorkspace;
}

List<QudsStarterBlueprint> buildQudsStarterBlueprints() => [
      QudsStarterBlueprint(
        id: 'bp_tilemap_2d',
        titleAr: '🕹️ لعبة منصات 2D بـ Tilemap و D-Pad',
        titleEn: '🕹️ 2D Tilemap & D-Pad Platformer (~25 lines)',
        descAr: 'خريطة نصية + يد تحكم حقيقية + انفجار نجوم g.burst + خامات صور',
        descEn:
            'ASCII tilemap + real Gamepad D-Pad + g.burst particles + sprites',
        icon: Icons.sports_esports_rounded,
        color: const Color(0xFF10B981),
        buildWorkspace: () {
          final ws = QudsWorkspace(name: 'Tilemap Starter 2D');
          ws.writeAssetBytes('assets/crate.bmp',
              generateQudsProceduralTextureBmp('crate', size: 32));
          ws.writeAssetBytes('assets/grass.bmp',
              generateQudsProceduralTextureBmp('grass', size: 32));
          ws.writeAssetBytes('assets/hero.bmp',
              generateQudsProceduralTextureBmp('hero', size: 32));
          ws.writeFile('main.quds', r'''
# 🕹️ قالب انطلاق 2D — خريطة نصية + يد تحكم + انفجار نجوم في 26 سطراً!
use quds:game as game

g = game.create("TileStarter", mode: "2d", preset: "sky", gravity: [0.0, -18.0, 0.0], bounds: [-6.5, 6.5, -4.5, 4.5])
st = game.store(score: 0, coins: [])
pad = g.dpad()

@game.once
init():
  leg = map:
    "=": "assets/grass.bmp"
    "B": "assets/crate.bmp"
  tm = g.tilemap("""
    .........C..
    ....====....
    .P...B....C.
    ============
  """, tileSize: 1.0, legend: leg)
  st.coins = tm.coins
  g.world.sphere("hero", [tm.spawn[0], tm.spawn[1] + 0.2, 0.0], r: 0.42, mass: 1.0, color: "#38BDF8")

@game.on("jump", caption: "⬆️ قفز")
onJump():
  h = g.world.body("hero")
  if h != null:
    g.world.setVel("hero", [h.vx, 9.5, 0.0])
    g.burst([h.x, h.y - 0.3], color: "#E0F2FE", count: 8)
    g.sfx("jump")

h = g.world.body("hero")
if h != null and pad.active:
  g.world.setVel("hero", [pad.x * 6.5, h.vy, 0.0])
g.world.step(g.clk.dt)
g.attach()
if h != null:
  g.sprite("hero_img", [h.x, h.y], 1.1, 1.1, image: "assets/hero.bmp")
g.overlay(title: "🕹️ النقاط: {st.score}", hint: "استخدم لوحة الاتجاهات وزر القفز A!")
g.render()
''');
          return ws;
        },
      ),
      QudsStarterBlueprint(
        id: 'bp_world_3d',
        titleAr: '🧊 عالم 3D بخامات صور حقيقية',
        titleEn: '🧊 Textured 3D World Starter (~22 lines)',
        descAr: 'أرضية عشب + صناديق خشبية + بطل 3D + انفجار جسيمات',
        descEn: 'Grass ground + crate textures + 3D hero + burst particles',
        icon: Icons.view_in_ar_rounded,
        color: const Color(0xFF38BDF8),
        buildWorkspace: () {
          final ws = QudsWorkspace(name: 'Textured 3D Starter');
          ws.writeAssetBytes('assets/grass.bmp',
              generateQudsProceduralTextureBmp('grass', size: 64));
          ws.writeAssetBytes('assets/crate.bmp',
              generateQudsProceduralTextureBmp('crate', size: 64));
          ws.writeFile('main.quds', r'''
# 🧊 قالب انطلاق 3D — عالم بخامات صور حقيقية في 22 سطراً!
use quds:game as game

g = game.create("World3D", mode: "3d", preset: "outdoor")
st = game.store(x: 0.0, z: 0.0, score: 0)
pad = g.dpad()

@game.on("burst", caption: "✨ انفجار نجوم")
onBurst():
  g.burst([st.x, 1.5, st.z], color: "#FACC15", count: 16)
  g.sfx("coin")
  st.score += 10

st.x = (st.x + pad.x * 6.0 * g.clk.dt).clamp(-8.0, 8.0)
st.z = (st.z + pad.y * 6.0 * g.clk.dt).clamp(-8.0, 8.0)

g.plane("ground", [0.0, 0.0, 0.0], 28.0, 28.0, texture: "assets/grass.bmp", uvScale: 8.0)
g.box("crate1", [3.0, 1.0, 2.0], [2.0, 2.0, 2.0], texture: "assets/crate.bmp")
g.box("crate2", [-3.0, 1.0, 3.5], [2.0, 2.0, 2.0], texture: "assets/crate.bmp")
g.hero("player", pos: [st.x, 0.0, st.z], color: "#EF4444", accent: "#2563EB")
g.followCamera([st.x, 0.8, st.z], dist: 9.0, height: 5.0)
g.overlay(title: "🧊 عالم 3D  |  النقاط: {st.score}", hint: "حرّك البطل بلوحة الاتجاهات واضغط A!")
g.render()
''');
          return ws;
        },
      ),
      QudsStarterBlueprint(
        id: 'bp_physics_lab',
        titleAr: '⚙️ مختبر فيزياء تفاعلي 2D',
        titleEn: '⚙️ 2D Physics Sandbox (~20 lines)',
        descAr: 'كرات وصناديق متصادمة بجاذبية قابلة للتعديل الحي',
        descEn: 'Colliding spheres & crates with live-tunable gravity',
        icon: Icons.science_rounded,
        color: const Color(0xFFF59E0B),
        buildWorkspace: () {
          final ws = QudsWorkspace(name: 'Physics Sandbox');
          ws.writeFile('main.quds', r'''
# ⚙️ مختبر فيزياء سريع — عدّل الجاذبية أو اضغط إضافة كرة!
use quds:viz as viz
use quds:physics as phys

clk = viz.animate(fps: 60)
w = phys.world("lab", gravity: [0.0, -14.0, 0.0], bounds: [-6.0, 6.0, -4.0, 4.0, -1.0, 1.0])
st = viz.store(n: 0)

@viz.once
init():
  w.box("floor", [0.0, -3.5, 0.0], [10.0, 0.7, 1.0], fixed: true, color: "#334155")
  w.sphere("b0", [0.0, 2.5, 0.0], r: 0.55, restitution: 0.85, color: "#38BDF8")

@viz.on("add", caption: "➕ كرة جديدة")
onAdd():
  st.n += 1
  w.sphere("b_{st.n}", [((st.n % 5) - 2) * 1.1, 3.0, 0.0], r: 0.45, restitution: 0.82, color: "#FACC15")

w.step(clk.dt)
sc = viz.scene(preset: "night", bounds: [-6.5, 6.5, -4.5, 4.5])
sc.attach(w)
sc.overlay(title: "⚙️ مختبر الفيزياء | الأجسام: {st.n + 1}")
sc.render()
''');
          return ws;
        },
      ),
      QudsStarterBlueprint(
        id: 'bp_quick_app',
        titleAr: '📱 تطبيق تفاعلي ذكي',
        titleEn: '📱 Interactive Smart App (~20 lines)',
        descAr: 'واجهة بطاقات وأزرار وحساب فوري بـ quds:viz',
        descEn: 'Cards, live state, and buttons in ~20 lines',
        icon: Icons.smartphone_rounded,
        color: const Color(0xFF8B5CF6),
        buildWorkspace: () {
          final ws = QudsWorkspace(name: 'Quick App');
          ws.writeFile('main.quds', r'''
# 📱 تطبيق تفاعلي سريع في Quds
use quds:viz as viz

st = viz.store(count: 0, step: 1)

@viz.on("inc", caption: "➕ زيادة")
onInc():
  st.count += st.step

@viz.on("dec", caption: "➖ إنقاص")
onDec():
  st.count -= st.step

@viz.on("reset", caption: "🔄 تصفير")
onReset():
  st.count = 0

sc = viz.scene(preset: "paper", bounds: [-5.0, 5.0, -3.5, 3.5])
sc.rect("card", [0.0, 0.0], 6.4, 3.6, radius: 0.4, fill: "#FFFFFF", stroke: "#38BDF8", strokeWidth: 2.5)
sc.label("num", [0.0, 0.4], "{st.count}", color: "#0F172A", fontSize: 32.0, bold: true, align: "center")
sc.label("sub", [0.0, -0.8], "عدّاد تفاعلي مبني بـ Quds", color: "#64748B", fontSize: 12.0, align: "center")
sc.render()
''');
          return ws;
        },
      ),
      QudsStarterBlueprint(
        id: 'bp_quds_web',
        titleAr: '🌐 صفحة ويب تفاعلية (Quds Web)',
        titleEn: '🌐 Quds Web Starter (~18 lines)',
        descAr: 'خادم ويب بـ @web.get وصفحة HTML تفاعلية',
        descEn: 'Declarative @web.get route returning live HTML',
        icon: Icons.public_rounded,
        color: const Color(0xFFEC4899),
        buildWorkspace: () {
          final ws = QudsWorkspace(name: 'Quick Web Page');
          ws.writeFile('routes.quds', r'''
# 🌐 صفحة ويب سريعة بـ quds:web
use quds:web as web

@web.get("/")
home(req: Object):
  return web.html("""
    <div style="font-family:sans-serif;text-align:center;padding:32px;background:#0f172a;color:#e2e8f0;min-height:100vh">
      <h1 style="color:#38bdf8">مرحباً من Quds Web! 🚀</h1>
      <p>صفحة ويب كاملة مكتوبة في أسطر قليلة بلغة Quds.</p>
    </div>
  """)
''');
          ws.writeFile('main.quds', r'''
# 🌐 نقطة تشغيل مشروع Quds Web (يبدأ الخادم المحلي تلقائياً من routes.quds)
print("🚀 Quds Web Starter ready — open routes.quds to edit `/`!")
''');
          return ws;
        },
      ),
    ];

/// Displays the 20-Line Starter Blueprints chooser and returns the created
/// [QudsWorkspace] if the user picks one.
Future<QudsWorkspace?> showQudsStarterBlueprintsDialog({
  required BuildContext context,
  required bool isArabic,
  required bool isDark,
}) {
  final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
  final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  final sub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  final blueprints = buildQudsStarterBlueprints();

  return showDialog<QudsWorkspace>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Color(0xFFFACC15)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isArabic
                          ? '⚡ قوالب انطلاق سريعة (~20 سطراً)'
                          : '⚡ 20-Line Starter Blueprints',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: blueprints.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final bp = blueprints[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(ctx).pop(bp.buildWorkspace()),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color:
                              bp.color.withValues(alpha: isDark ? 0.14 : 0.08),
                          border: Border.all(
                            color: bp.color.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: bp.color.withValues(alpha: 0.2),
                              child: Icon(bp.icon, color: bp.color, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isArabic ? bp.titleAr : bp.titleEn,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: fg,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isArabic ? bp.descAr : bp.descEn,
                                    style:
                                        TextStyle(fontSize: 11.5, color: sub),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded,
                                size: 14, color: sub),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ============================================================================
// 4. SHARE .qproj & VISUAL QR MATRIX DIALOG
// ============================================================================

/// Opens a Share / Import `.qproj` bundle dialog with a deterministic visual
/// QR-style badge and 1-tap Copy / Paste import.
Future<QudsWorkspace?> showQudsShareProjectDialog({
  required BuildContext context,
  required QudsWorkspace workspace,
  required bool isArabic,
  required bool isDark,
}) {
  final bundleJson = jsonEncode(workspace.toJson());
  final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
  final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  final sub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  final importCtrl = TextEditingController();
  String? errorMsg;

  return showDialog<QudsWorkspace>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => DefaultTabController(
        length: 2,
        child: Dialog(
          backgroundColor: bg,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 580),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.qr_code_2_rounded,
                          color: Color(0xFF38BDF8)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isArabic
                              ? '📤 مشاركة واستيراد المشروع (.qproj)'
                              : '📤 Share & Import Project (.qproj)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  TabBar(
                    tabs: [
                      Tab(text: isArabic ? '📤 تصدير ومشاركة' : '📤 Export'),
                      Tab(text: isArabic ? '📥 استيراد حزمة' : '📥 Import'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Export Tab
                        SingleChildScrollView(
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                      color: const Color(0xFF38BDF8), width: 2),
                                ),
                                child: CustomPaint(
                                  size: const Size(132, 132),
                                  painter: _VisualShareMatrixPainter(
                                    seedText:
                                        '${workspace.name}:${bundleJson.length}:${bundleJson.hashCode}',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '${workspace.name} · ${workspace.files.length} files · ${workspace.binaryAssets.length} assets · ${(bundleJson.length / 1024).toStringAsFixed(1)} KB',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: sub,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: bundleJson));
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(isArabic
                                            ? '✅ تم نسخ حزمة .qproj إلى الحافظة! أرسلها لأي صديق.'
                                            : '✅ Copied .qproj bundle to clipboard!'),
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.copy_all_rounded,
                                    size: 18),
                                label: Text(isArabic
                                    ? 'نسخ حزمة المشروع (.qproj)'
                                    : 'Copy .qproj Bundle'),
                              ),
                            ],
                          ),
                        ),
                        // Import Tab
                        SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                isArabic
                                    ? 'الصق نص حزمة `.qproj` التي استلمتها لفتح المشروع واللعب أو التعديل عليه فوراً:'
                                    : 'Paste a received `.qproj` JSON bundle to open and run it immediately:',
                                style: TextStyle(fontSize: 12, color: sub),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: importCtrl,
                                maxLines: 6,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11,
                                  color: fg,
                                ),
                                decoration: InputDecoration(
                                  hintText: '{"version":2,"name":"..."}',
                                  border: const OutlineInputBorder(),
                                  errorText: errorMsg,
                                ),
                              ),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: () {
                                  try {
                                    final parsed = jsonDecode(importCtrl.text);
                                    if (parsed is! Map<String, dynamic>) {
                                      throw const FormatException(
                                          'Not JSON map');
                                    }
                                    final ws = QudsWorkspace.fromJson(parsed);
                                    Navigator.of(ctx).pop(ws);
                                  } catch (_) {
                                    setModalState(() {
                                      errorMsg = isArabic
                                          ? 'صيغة ملف .qproj غير صالحة.'
                                          : 'Invalid .qproj JSON payload.';
                                    });
                                  }
                                },
                                icon: const Icon(Icons.download_done_rounded,
                                    size: 18),
                                label: Text(isArabic
                                    ? 'فتح المشروع الآن'
                                    : 'Load Project Now'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _VisualShareMatrixPainter extends CustomPainter {
  const _VisualShareMatrixPainter({required this.seedText});
  final String seedText;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 21;
    final cell = size.width / n;
    final dark = Paint()..color = const Color(0xFF0F172A);
    final accent = Paint()..color = const Color(0xFF0284C7);

    void drawFinder(int r0, int c0) {
      for (var r = 0; r < 7; r++) {
        for (var c = 0; c < 7; c++) {
          final outer = r == 0 || r == 6 || c == 0 || c == 6;
          final inner = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          if (outer || inner) {
            canvas.drawRect(
              Rect.fromLTWH((c0 + c) * cell, (r0 + r) * cell, cell, cell),
              inner ? accent : dark,
            );
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, n - 7);
    drawFinder(n - 7, 0);

    var h = 2166136261;
    for (final cu in seedText.codeUnits) {
      h ^= cu;
      h = (h * 16777619) & 0x7FFFFFFF;
    }

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final inFinder =
            (r < 8 && c < 8) || (r < 8 && c >= n - 8) || (r >= n - 8 && c < 8);
        if (inFinder) continue;
        h = (h * 1103515245 + 12345) & 0x7FFFFFFF;
        if ((h >> 16) % 2 == 0) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell, cell),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VisualShareMatrixPainter oldDelegate) =>
      oldDelegate.seedText != seedText;
}

// ============================================================================
// 5. 2-MINUTE INTERACTIVE QUESTS (LIVE GOAL VERIFICATION)
// ============================================================================

/// A hands-on 2-minute interactive coding challenge inside Quds Studio.
class QudsInteractiveQuest {
  const QudsInteractiveQuest({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.goalAr,
    required this.goalEn,
    required this.hintAr,
    required this.hintEn,
    required this.starterWorkspace,
    required this.verify,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final String goalAr;
  final String goalEn;
  final String hintAr;
  final String hintEn;
  final QudsWorkspace Function() starterWorkspace;
  final bool Function(String source, QudsRunResult result) verify;
}

List<QudsInteractiveQuest> buildQudsInteractiveQuests() => [
      QudsInteractiveQuest(
        id: 'quest_gravity',
        titleAr: '🚀 تحدّي الجاذبية القمرية',
        titleEn: '🚀 Moon Gravity Challenge',
        goalAr:
            'الجاذبية الحالية (-22.0) ثقيلة جداً! خفّفها لأقل من -8.0 وشغّل لتقفز الكرة نحو النجمة.',
        goalEn:
            'Gravity (-22.0) is too heavy! Lower it above -8.0 (e.g. -5.0) and run.',
        hintAr:
            'المس الرقم -22.0 في السطر 5 واستخدم شريط الضبط الحي لتغييره إلى -5.0!',
        hintEn: 'Tap `-22.0` on line 5 and drag the Inline Scrubber to `-5.0`!',
        starterWorkspace: () {
          final ws = QudsWorkspace(name: 'Quest: Moon Gravity');
          ws.writeFile('main.quds', r'''
# 🚀 المهمة: خفّف الجاذبية من -22.0 إلى -5.0 لتصل الكرة إلى النجمة!
use quds:viz as viz
use quds:physics as phys

clk = viz.animate(fps: 60)
w = phys.world("q_grav", gravity: [0.0, -22.0, 0.0], bounds: [-5.0, 5.0, -3.5, 4.0, -1.0, 1.0])

@viz.once
init():
  w.sphere("ball", [0.0, -2.5, 0.0], r: 0.48, vel: [0.0, 8.5, 0.0], restitution: 0.85, color: "#38BDF8")

w.step(clk.dt)
sc = viz.scene(preset: "space", bounds: [-5.5, 5.5, -4.0, 4.5])
sc.circle("star", [0.0, 2.8], 0.45, fill: "#FACC15", glow: true)
sc.attach(w)
sc.overlay(title: "🚀 خفّف الجاذبية في الكود لتصل للنجمة!")
sc.render()
''');
          return ws;
        },
        verify: (src, res) {
          if (!res.succeeded) return false;
          final m = RegExp(r'gravity:\s*\[\s*[^,]+,\s*(-?\d+(?:\.\d+)?)')
              .firstMatch(src);
          if (m == null) return false;
          final g = double.tryParse(m.group(1)!) ?? -22.0;
          return g > -8.5;
        },
      ),
      QudsInteractiveQuest(
        id: 'quest_burst',
        titleAr: '✨ أضف انفجار نجوم بسطر واحد',
        titleEn: '✨ Add Particle Burst in 1 Line',
        goalAr:
            'أضف السطر `g.burst([0.0, 0.0], color: "#FACC15", count: 16)` داخل `onBoom()` وشغّل!',
        goalEn:
            'Add `g.burst([0.0, 0.0], color: "#FACC15", count: 16)` inside `onBoom()` and run!',
        hintAr: 'استخدم `g.burst(...)` داخل دالة `onBoom()`.',
        hintEn: 'Call `g.burst(...)` inside `onBoom()`.',
        starterWorkspace: () {
          final ws = QudsWorkspace(name: 'Quest: Particle Burst');
          ws.writeFile('main.quds', r'''
# ✨ المهمة: أضف g.burst([0.0, 0.0], color: "#FACC15") داخل onBoom()!
use quds:game as game

g = game.create("BurstLab", mode: "2d", preset: "night", bounds: [-5.0, 5.0, -3.5, 3.5])

@game.on("boom", caption: "💥 انفجار!")
onBoom():
  g.sfx("explosion")
  # أضف سطر g.burst هنا!

g.circle("core", [0.0, 0.0], 0.65, fill: "#38BDF8", glow: true)
g.overlay(title: "✨ أضف g.burst ثم اضغط زر A!")
g.render()
''');
          return ws;
        },
        verify: (src, res) => res.succeeded && src.contains('g.burst('),
      ),
      QudsInteractiveQuest(
        id: 'quest_tilemap',
        titleAr: '🗺️ صمّم خريطة بـ g.tilemap',
        titleEn: '🗺️ Add Coins to ASCII Tilemap',
        goalAr:
            'أضف على الأقل 3 عملات `C` داخل نص الخريطة في `g.tilemap` وشغّل!',
        goalEn: 'Place at least 3 `C` coins inside the `g.tilemap` ASCII grid!',
        hintAr: 'اكتب حرف C في أماكن فارغة داخل علامات """ ... """.',
        hintEn: 'Type additional `C` characters inside the triple-quoted map.',
        starterWorkspace: () {
          final ws = QudsWorkspace(name: 'Quest: Tilemap Designer');
          ws.writeFile('main.quds', r'''
# 🗺️ المهمة: أضف 3 عملات (حرف C) داخل خريطة المرحلة!
use quds:game as game

g = game.create("MapQuest", mode: "2d", preset: "sky", bounds: [-6.0, 6.0, -4.0, 4.0])
st = game.store(coins: 0)

@game.once
build():
  tm = g.tilemap("""
    ............
    ...====.....
    .P......C...
    ============
  """, tileSize: 1.0)
  st.coins = tm.coins.length

g.attach()
g.overlay(title: "🗺️ عدد العملات في خريطتك: {st.coins} / 3")
g.render()
''');
          return ws;
        },
        verify: (src, res) {
          if (!res.succeeded) return false;
          final hud =
              res.lastGeometryScene?.hudLabels.map((h) => h.text).join(' ') ??
                  '';
          final m = RegExp(r':\s*(\d+)\s*/\s*3').firstMatch(hud);
          return m != null && (int.tryParse(m.group(1)!) ?? 0) >= 3;
        },
      ),
      QudsInteractiveQuest(
        id: 'quest_fix_var',
        titleAr: '🔧 أصلِح خطأ المتغير بلمسة واحدة',
        titleEn: '🔧 Fix E202 Immutable Binding',
        goalAr:
            'السطر `score = 0` ثابت ثم يتغير إلى `score += 10`. استخدم زر الإصلاح التلقائي أو أضف `var`!',
        goalEn:
            '`score = 0` is immutable before `score += 10`. Tap Auto-Fix or add `var`!',
        hintAr: 'حوّل `score = 0` إلى `var score = 0`.',
        hintEn: 'Change `score = 0` to `var score = 0`.',
        starterWorkspace: () {
          final ws = QudsWorkspace(name: 'Quest: Fix E202');
          ws.writeFile('main.quds', r'''
# 🔧 المهمة: أصلِح المتغير score (أضف var أو اضغط ⚡ إصلاح تلقائي)!
score = 0
score += 10
score += 25
print("النتيجة النهائية: {score}")
''');
          return ws;
        },
        verify: (src, res) => res.succeeded && res.stdout.contains('35'),
      ),
    ];

/// Displays the 2-Minute Interactive Quests sheet so the user can pick a quest.
Future<QudsInteractiveQuest?> showQudsQuestsSheet({
  required BuildContext context,
  required bool isArabic,
  required bool isDark,
  required Set<String> completedQuestIds,
}) {
  final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
  final fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  final sub = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  final quests = buildQudsInteractiveQuests();

  return showModalBottomSheet<QudsInteractiveQuest>(
    context: context,
    backgroundColor: bg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded, color: Color(0xFFFACC15)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isArabic
                      ? '🏆 تحديات تفاعلية سريعة (${completedQuestIds.length}/${quests.length})'
                      : '🏆 2-Minute Interactive Quests (${completedQuestIds.length}/${quests.length})',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final q in quests) ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(ctx).pop(q),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: completedQuestIds.contains(q.id)
                      ? const Color(0xFF10B981).withValues(alpha: 0.14)
                      : (isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF1F5F9)),
                  border: Border.all(
                    color: completedQuestIds.contains(q.id)
                        ? const Color(0xFF10B981)
                        : const Color(0xFF334155).withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      completedQuestIds.contains(q.id)
                          ? Icons.check_circle_rounded
                          : Icons.play_circle_outline_rounded,
                      color: completedQuestIds.contains(q.id)
                          ? const Color(0xFF10B981)
                          : const Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isArabic ? q.titleAr : q.titleEn,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: fg,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isArabic ? q.goalAr : q.goalEn,
                            style: TextStyle(fontSize: 11.5, color: sub),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    ),
  );
}
