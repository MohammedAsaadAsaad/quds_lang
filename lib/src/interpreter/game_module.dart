/// Built-in `quds:game` Independent Game Engine & Prefab Package for the
/// embedded Quds interpreter (100% pure Dart, zero `dart:io` dependencies).
///
/// Sits cleanly alongside general-purpose `quds:viz` (2D) and `quds:engine3d`
/// (3D) so game-specific prefabs (`car`, `ship`, `hero`, `tree`, `coin`),
/// unified 2D/3D game builders (`game.create`), audio triggers (`game.sfx`),
/// and texture helpers (`game.makeTexture`) stay cleanly modular and out of the
/// core graphics primitives.
library;

import 'dart:math' as math;

import '../source.dart';
import 'assets_module.dart';
import 'engine3d_module.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'outputs.dart';
import 'physics_module.dart';
import 'values.dart';
import 'viz_module.dart';
import 'workspace.dart';

/// Builds the independent `quds:game` [QudsHostModule].
QudsHostModule buildQudsGameModule({
  int? maxPrimitives,
  int? maxOutputs,
  Map<String, Object?>? persistentState,
  Map<String, QudsInteractiveInput>? sharedInteractiveRegistry,
  QudsWorkspace? Function()? getWorkspace,
  bool Function()? allowMutation,
}) {
  final simState = persistentState ?? <String, Object?>{};
  final interactiveRegistry =
      sharedInteractiveRegistry ?? <String, QudsInteractiveInput>{};

  // Delegate cleanly to the core general-purpose modules sharing the same
  // persistent state, interactive registry, and project workspace.
  final vizMod = buildQudsVizModule(
    maxPrimitives: maxPrimitives,
    maxOutputs: maxOutputs,
    persistentState: simState,
    sharedInteractiveRegistry: interactiveRegistry,
    getWorkspace: getWorkspace,
  );
  final e3dMod = buildQudsEngine3DModule(
    maxOutputs: maxOutputs,
    persistentState: simState,
    sharedInteractiveRegistry: interactiveRegistry,
    getWorkspace: getWorkspace,
  );
  final physMod = buildQudsPhysicsModule(
    persistentState: simState,
  );

  double numVal(Object? v, SourceSpan span, [double fallback = 0.0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    throw QudsRuntimeException(
      'Expected numeric value in quds:game, got ${v.runtimeType}.',
      span,
    );
  }

  (double, double, double) vec3(
    Object? raw,
    SourceSpan span, {
    double dx = 0.0,
    double dy = 0.0,
    double dz = 0.0,
  }) {
    if (raw == null) return (dx, dy, dz);
    if (raw is num) {
      final v = raw.toDouble();
      return (v, v, v);
    }
    if (raw is List) {
      final x = raw.isNotEmpty ? numVal(raw[0], span, dx) : dx;
      final y = raw.length > 1 ? numVal(raw[1], span, dy) : dy;
      final z = raw.length > 2 ? numVal(raw[2], span, dz) : dz;
      return (x, y, z);
    }
    if (raw is Map) {
      return (
        numVal(raw['x'], span, dx),
        numVal(raw['y'], span, dy),
        numVal(raw['z'], span, dz),
      );
    }
    if (raw is QudsNamespace) {
      return (
        numVal(raw.members['x'], span, dx),
        numVal(raw.members['y'], span, dy),
        numVal(raw.members['z'], span, dz),
      );
    }
    return (dx, dy, dz);
  }

  List<double> transformLocal3D(
    (double, double, double) parentPos,
    (double, double, double) parentRot,
    (double, double, double) parentScale,
    double lx,
    double ly,
    double lz,
  ) {
    var x = lx * parentScale.$1;
    var y = ly * parentScale.$2;
    var z = lz * parentScale.$3;
    if (parentRot.$3 != 0.0) {
      final c = math.cos(parentRot.$3), s = math.sin(parentRot.$3);
      final nx = x * c - y * s;
      final ny = x * s + y * c;
      x = nx;
      y = ny;
    }
    if (parentRot.$1 != 0.0) {
      final c = math.cos(parentRot.$1), s = math.sin(parentRot.$1);
      final ny = y * c - z * s;
      final nz = y * s + z * c;
      y = ny;
      z = nz;
    }
    if (parentRot.$2 != 0.0) {
      final c = math.cos(parentRot.$2), s = math.sin(parentRot.$2);
      final nx = x * c + z * s;
      final nz = -x * s + z * c;
      x = nx;
      z = nz;
    }
    return [parentPos.$1 + x, parentPos.$2 + y, parentPos.$3 + z];
  }

  Future<void> emitPrefab3D(
    QudsNamespace sceneNs,
    String kind,
    String id,
    Map<String, Object?> n,
    QudsCallContext ctx,
  ) async {
    final p = vec3(n['pos'], ctx.span);
    final r = vec3(n['rot'], ctx.span);
    final sc =
        vec3(n['scale'] ?? n['size'], ctx.span, dx: 1.0, dy: 1.0, dz: 1.0);
    final color = (n['color'] as String?) ??
        switch (kind) {
          'car' => '#EF4444',
          'ship' => '#38BDF8',
          'hero' => '#EF4444',
          'tree' => '#16A34A',
          'coin' => '#FACC15',
          _ => '#38BDF8',
        };
    final accent = (n['accent'] as String?) ??
        (n['accentColor'] as String?) ??
        switch (kind) {
          'car' => '#0F172A',
          'ship' => '#F43F5E',
          'hero' => '#2563EB',
          'tree' => '#78350F',
          'coin' => '#D97706',
          _ => '#F8FAFC',
        };
    final emissive = numVal(n['emissive'], ctx.span, 0.0);
    final glow = (n['glow'] as bool?) ?? false;
    final texture = (n['texture'] as String?) ?? (n['image'] as String?);
    final castShadow = (n['castShadow'] as bool?) ?? (kind != 'coin');

    Future<void> part(
      String prim,
      String suffix,
      double lx,
      double ly,
      double lz,
      List<double> localSize, {
      required String col,
      String mat = 'glossy',
      double em = 0.0,
      bool gl = false,
      bool sh = false,
      List<double>? rotAdd,
      double? radius,
      double? height,
      String? tex,
    }) async {
      final fn = sceneNs.members[prim] as QudsCallable?;
      if (fn == null) return;
      final wp = transformLocal3D(p, r, sc, lx, ly, lz);
      final wRot = [
        r.$1 + (rotAdd != null ? rotAdd[0] : 0.0),
        r.$2 + (rotAdd != null ? rotAdd[1] : 0.0),
        r.$3 + (rotAdd != null ? rotAdd[2] : 0.0),
      ];
      final args = <String, Object?>{
        'pos': wp,
        'rot': wRot,
        'color': col,
        'material': mat,
        'emissive': em,
        'glow': gl,
        'castShadow': sh,
        if (tex != null) 'texture': tex,
      };
      if (radius != null) {
        args['radius'] = radius * ((sc.$1 + sc.$3) * 0.5);
        if (height != null) args['height'] = height * sc.$2;
      } else {
        args['size'] = [
          localSize[0] * sc.$1,
          localSize[1] * sc.$2,
          localSize[2] * sc.$3,
        ];
      }
      await ctx.invokeCallable(fn, ['${id}_$suffix'], args, ctx.span);
    }

    switch (kind) {
      case 'car':
        await part('box', 'chassis', 0.0, 0.42, 0.0, [1.75, 0.48, 3.3],
            col: color,
            mat: 'glossy',
            em: emissive,
            gl: glow,
            sh: castShadow,
            tex: texture);
        await part('box', 'cabin', 0.0, 0.86, -0.18, [1.34, 0.44, 1.55],
            col: '#0EA5E9', mat: 'glass', em: 0.12);
        await part('box', 'spoiler', 0.0, 0.84, -1.45, [1.68, 0.12, 0.28],
            col: accent, mat: 'metal');
        await part('box', 'hl_l', -0.58, 0.45, 1.66, [0.36, 0.14, 0.08],
            col: '#FEF08A', mat: 'neon', em: 0.85);
        await part('box', 'hl_r', 0.58, 0.45, 1.66, [0.36, 0.14, 0.08],
            col: '#FEF08A', mat: 'neon', em: 0.85);
        await part('box', 'tl_l', -0.58, 0.48, -1.66, [0.40, 0.14, 0.08],
            col: '#EF4444', mat: 'neon', em: 0.85);
        await part('box', 'tl_r', 0.58, 0.48, -1.66, [0.40, 0.14, 0.08],
            col: '#EF4444', mat: 'neon', em: 0.85);
        for (final w in const [
          ('wl_fl', -0.92, 0.30, 1.02),
          ('wl_fr', 0.92, 0.30, 1.02),
          ('wl_rl', -0.92, 0.30, -1.02),
          ('wl_rr', 0.92, 0.30, -1.02),
        ]) {
          await part('cylinder', w.$1, w.$2, w.$3, w.$4, [0.30, 0.24, 0.30],
              col: '#0F172A',
              mat: 'matte',
              rotAdd: [0.0, 0.0, math.pi * 0.5],
              radius: 0.30,
              height: 0.24);
        }

      case 'ship':
        await part('box', 'hull', 0.0, 0.0, 0.1, [0.85, 0.38, 2.35],
            col: color,
            mat: 'metal',
            em: emissive,
            gl: glow,
            sh: castShadow,
            tex: texture);
        await part('pyramid', 'nose', 0.0, 0.0, 1.65, [0.80, 0.95, 0.80],
            col: accent, mat: 'metal', rotAdd: [math.pi * 0.5, 0.0, 0.0]);
        await part('box', 'cockpit', 0.0, 0.26, 0.35, [0.54, 0.28, 0.88],
            col: '#38BDF8', mat: 'glass', em: 0.35);
        await part('box', 'wing_l', -1.25, -0.05, -0.25, [1.75, 0.10, 0.92],
            col: color, mat: 'metal');
        await part('box', 'wing_r', 1.25, -0.05, -0.25, [1.75, 0.10, 0.92],
            col: color, mat: 'metal');
        await part('cylinder', 'eng_l', -0.34, 0.0, -1.25, [0.18, 0.35, 0.18],
            col: '#38BDF8',
            mat: 'neon',
            em: 0.9,
            rotAdd: [math.pi * 0.5, 0.0, 0.0],
            radius: 0.18,
            height: 0.35);
        await part('cylinder', 'eng_r', 0.34, 0.0, -1.25, [0.18, 0.35, 0.18],
            col: '#38BDF8',
            mat: 'neon',
            em: 0.9,
            rotAdd: [math.pi * 0.5, 0.0, 0.0],
            radius: 0.18,
            height: 0.35);

      case 'hero':
        await part('box', 'boot_l', -0.20, 0.16, 0.04, [0.28, 0.32, 0.42],
            col: '#78350F', mat: 'matte', sh: castShadow);
        await part('box', 'boot_r', 0.20, 0.16, 0.04, [0.28, 0.32, 0.42],
            col: '#78350F', mat: 'matte');
        await part('box', 'torso', 0.0, 0.72, 0.0, [0.68, 0.78, 0.44],
            col: accent, mat: 'glossy', em: emissive, gl: glow, tex: texture);
        await part('box', 'arm_l', -0.46, 0.76, 0.0, [0.22, 0.58, 0.24],
            col: color, mat: 'glossy');
        await part('box', 'arm_r', 0.46, 0.76, 0.0, [0.22, 0.58, 0.24],
            col: color, mat: 'glossy');
        await part('sphere', 'head', 0.0, 1.36, 0.0, [0.34, 0.34, 0.34],
            col: '#FDE68A', mat: 'glossy', radius: 0.34);
        await part('box', 'cap', 0.0, 1.62, 0.05, [0.74, 0.24, 0.78],
            col: color, mat: 'glossy');
        await part('box', 'visor', 0.0, 1.54, 0.36, [0.66, 0.10, 0.34],
            col: color, mat: 'glossy');

      case 'tree':
        await part('cylinder', 'trunk', 0.0, 0.85, 0.0, [0.26, 1.7, 0.26],
            col: accent,
            mat: 'wood',
            sh: castShadow,
            radius: 0.26,
            height: 1.7);
        await part('cone', 'foliage1', 0.0, 2.05, 0.0, [1.25, 1.65, 1.25],
            col: color, mat: 'grass', radius: 1.25, height: 1.65, tex: texture);
        await part('cone', 'foliage2', 0.0, 3.05, 0.0, [0.92, 1.45, 0.92],
            col: '#22C55E', mat: 'grass', radius: 0.92, height: 1.45);

      case 'coin':
        await part('cylinder', 'disc', 0.0, 0.0, 0.0, [0.46, 0.14, 0.46],
            col: color,
            mat: 'metal',
            em: 0.38,
            gl: true,
            rotAdd: [math.pi * 0.5, 0.0, 0.0],
            radius: 0.46,
            height: 0.14,
            tex: texture);

      default:
        await part('box', 'body', 0.0, 0.5, 0.0, [1.0, 1.0, 1.0],
            col: color,
            mat: 'glossy',
            em: emissive,
            gl: glow,
            sh: castShadow,
            tex: texture);
    }
  }

  Future<void> emitPrefab2D(
    QudsNamespace sceneNs,
    String kind,
    String id,
    Map<String, Object?> n,
    QudsCallContext ctx,
  ) async {
    final p = vec3(n['pos'], ctx.span);
    final sc =
        vec3(n['scale'] ?? n['size'], ctx.span, dx: 1.0, dy: 1.0, dz: 1.0);
    final x = p.$1;
    final y = p.$2;
    final sx = sc.$1;
    final sy = sc.$2;
    final color = (n['color'] as String?) ??
        switch (kind) {
          'car' => '#EF4444',
          'ship' => '#38BDF8',
          'hero' => '#EF4444',
          'tree' => '#16A34A',
          'coin' => '#FACC15',
          _ => '#38BDF8',
        };
    final accent =
        (n['accent'] as String?) ?? (n['accentColor'] as String?) ?? '#0F172A';
    final tex = (n['texture'] as String?) ?? (n['image'] as String?);

    // If an explicit image texture is supplied on a 2D prefab, render it as a crisp sprite!
    if (tex != null &&
        tex.isNotEmpty &&
        sceneNs.members['sprite'] is QudsCallable) {
      await ctx.invokeCallable(
        sceneNs.members['sprite'] as QudsCallable,
        [
          id,
          [x, y],
          1.6 * sx,
          1.6 * sy
        ],
        {
          'image': tex,
          'rot': numVal(n['rot'], ctx.span, 0.0),
          'flipX': (n['flipX'] as bool?) ?? false,
        },
        ctx.span,
      );
      return;
    }

    final rectFn = sceneNs.members['rect'] as QudsCallable?;
    final circFn = sceneNs.members['circle'] as QudsCallable?;
    final polyFn = sceneNs.members['polygon'] as QudsCallable?;
    if (rectFn == null || circFn == null) return;

    switch (kind) {
      case 'car':
        await ctx.invokeCallable(
            rectFn,
            [
              '${id}_body',
              [x, y + 0.12 * sy],
              2.2 * sx,
              0.62 * sy
            ],
            {
              'fill': color,
              'stroke': '#0F172A',
              'radius': 0.14 * sy,
              'shadow': true
            },
            ctx.span);
        await ctx.invokeCallable(
            rectFn,
            [
              '${id}_cab',
              [x - 0.12 * sx, y + 0.56 * sy],
              1.15 * sx,
              0.44 * sy
            ],
            {'fill': '#38BDF8', 'stroke': '#0F172A', 'radius': 0.12 * sy},
            ctx.span);
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_wl',
              [x - 0.68 * sx, y - 0.26 * sy],
              0.32 * sy
            ],
            {'fill': '#0F172A', 'stroke': '#94A3B8', 'strokeWidth': 2.0},
            ctx.span);
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_wr',
              [x + 0.68 * sx, y - 0.26 * sy],
              0.32 * sy
            ],
            {'fill': '#0F172A', 'stroke': '#94A3B8', 'strokeWidth': 2.0},
            ctx.span);
      case 'hero':
        await ctx.invokeCallable(
            rectFn,
            [
              '${id}_body',
              [x, y],
              0.72 * sx,
              0.90 * sy
            ],
            {
              'fill': accent,
              'stroke': '#0F172A',
              'radius': 0.14 * sy,
              'shadow': true
            },
            ctx.span);
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_head',
              [x, y + 0.66 * sy],
              0.34 * sy
            ],
            {'fill': '#FDE68A', 'stroke': '#0F172A'},
            ctx.span);
        await ctx.invokeCallable(
            rectFn,
            [
              '${id}_cap',
              [x + 0.06 * sx, y + 0.92 * sy],
              0.78 * sx,
              0.20 * sy
            ],
            {'fill': color, 'stroke': '#0F172A', 'radius': 0.08 * sy},
            ctx.span);
      case 'tree':
        await ctx.invokeCallable(
            rectFn,
            [
              '${id}_trunk',
              [x, y - 0.30 * sy],
              0.32 * sx,
              0.95 * sy
            ],
            {'fill': '#78350F', 'stroke': '#451A03'},
            ctx.span);
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_top1',
              [x, y + 0.42 * sy],
              0.68 * sy
            ],
            {'fill': color, 'stroke': '#14532D', 'shadow': true},
            ctx.span);
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_top2',
              [x, y + 0.92 * sy],
              0.46 * sy
            ],
            {'fill': '#22C55E', 'stroke': '#15803D'},
            ctx.span);
      case 'coin':
        await ctx.invokeCallable(
            circFn,
            [
              '${id}_coin',
              [x, y],
              0.38 * sy
            ],
            {'fill': color, 'stroke': accent, 'strokeWidth': 2.2, 'glow': true},
            ctx.span);
      case 'ship':
        if (polyFn != null) {
          await ctx.invokeCallable(
            polyFn,
            [
              '${id}_ship',
              [
                [x + 1.0 * sx, y],
                [x - 0.75 * sx, y + 0.65 * sy],
                [x - 0.45 * sx, y],
                [x - 0.75 * sx, y - 0.65 * sy],
              ],
            ],
            {'fill': color, 'stroke': accent, 'glow': true},
            ctx.span,
          );
        }
      default:
        await ctx.invokeCallable(
            rectFn,
            [
              id,
              [x, y],
              1.0 * sx,
              1.0 * sy
            ],
            {'fill': color, 'stroke': accent, 'radius': 0.12 * sy},
            ctx.span);
    }
  }

  Future<Object?> dispatchPrefab(
    String kind,
    List<Object?> pos,
    Map<String, Object?> named,
    QudsCallContext ctx,
  ) async {
    if (pos.isEmpty) {
      throw QudsRuntimeException(
        'game.$kind(scene, id, ...) requires a 2D/3D scene or GameHandle as first argument.',
        ctx.span,
      );
    }
    var target = pos[0];
    if (target is QudsNamespace && target.members['scene'] is QudsNamespace) {
      target = target.members['scene'];
    }
    if (target is! QudsNamespace) {
      throw QudsRuntimeException(
        'game.$kind expected a Scene3D, QudsScene, or GameHandle.',
        ctx.span,
      );
    }
    final id = (named['id'] as String?) ??
        (pos.length > 1 && pos[1] is String
            ? pos[1] as String
            : '${kind}_${DateTime.now().microsecondsSinceEpoch}');
    final merged = Map<String, Object?>.from(named);
    if (!merged.containsKey('pos') && pos.length > 2) {
      merged['pos'] = pos[2];
    } else if (!merged.containsKey('pos') &&
        pos.length > 1 &&
        pos[1] is! String) {
      merged['pos'] = pos[1];
    }

    if (target.name == 'Scene3D' ||
        target.members.containsKey('followCamera')) {
      await emitPrefab3D(target, kind, id, merged, ctx);
    } else {
      await emitPrefab2D(target, kind, id, merged, ctx);
    }
    return pos[0];
  }

  final builder = QudsHostModule.builder(
    'quds:game',
    description:
        'Modular 2D & 3D game engine package unifying scenes, rigid-body physics, audio SFX, real image textures, input controllers, lifecycle decorators, and composable game prefabs (car, ship, hero, tree, coin) without bloating core language primitives.',
  );

  // Forward core state, input, animation, and decorators from engine3d/viz cleanly
  for (final fnName in const [
    'store',
    'pointer',
    'animate',
    'pressed',
    'setState'
  ]) {
    final targetFn = vizMod.exports[fnName] as QudsCallable;
    builder.function(
      fnName,
      (pos, named, ctx) => ctx.invokeCallable(targetFn, pos, named, ctx.span),
      signature: '$fnName(...)',
      documentation:
          'Game engine helper forwarding to persistent runtime `$fnName`.',
    );
  }

  // Mode-aware controllers: default to 2D or 3D depending on mode: "3d"|"2d"
  builder.function(
    'aimControl',
    (pos, named, ctx) {
      final mode = ((named['mode'] as String?) ?? '3d').toLowerCase();
      final fn = (mode == '2d'
          ? vizMod.exports['aimControl']
          : e3dMod.exports['aimControl']) as QudsCallable;
      return ctx.invokeCallable(fn, pos, named, ctx.span);
    },
    signature:
        'aimControl(id: String?, ptr: PointerState?, mode: String = "3d", ...)',
    documentation:
        'Reusable persistent drag-to-aim controller for 2D or 3D games.',
  );

  builder.function(
    'moveControl',
    (pos, named, ctx) {
      final mode = ((named['mode'] as String?) ?? '3d').toLowerCase();
      final fn = (mode == '2d'
          ? vizMod.exports['moveControl']
          : e3dMod.exports['moveControl']) as QudsCallable;
      return ctx.invokeCallable(fn, pos, named, ctx.span);
    },
    signature:
        'moveControl(id: String?, ptr: PointerState?, mode: String = "3d", ...)',
    documentation:
        'Reusable smoothed touch steering controller for 2D or 3D games.',
  );

  // Helper: read current frame dt from persistent clock state
  double currentDt() {
    final raw = simState['__quds_dt'];
    if (raw is num && raw > 0 && raw < 0.25) return raw.toDouble();
    return 1.0 / 60.0;
  }

  Map<String, Object?> savesBucket() {
    final existing = simState['__quds_game_saves__'];
    if (existing is Map<String, Object?>) return existing;
    final created = <String, Object?>{};
    simState['__quds_game_saves__'] = created;
    return created;
  }

  List<Map<String, Object?>> particleBucket(String id) {
    final key = '__quds_game_particles__$id';
    final existing = simState[key];
    if (existing is List<Map<String, Object?>>) return existing;
    final created = <Map<String, Object?>>[];
    simState[key] = created;
    return created;
  }

  void spawnBurst(
    String bucketId,
    List<Object?> posArgs,
    Map<String, Object?> named,
    SourceSpan span,
  ) {
    final p =
        vec3(named['pos'] ?? (posArgs.isNotEmpty ? posArgs[0] : null), span);
    final color = (named['color'] as String?) ?? '#FACC15';
    final count = (numVal(named['count'], span, 14).round()).clamp(1, 48);
    final speed = numVal(named['speed'], span, 5.2).abs();
    final size = numVal(named['size'], span, 0.16).clamp(0.03, 2.5);
    final life = numVal(named['life'], span, 0.55).clamp(0.08, 4.0);
    final gravity = numVal(named['gravity'], span, -9.0);
    final list = particleBucket(bucketId);
    final seedBase =
        ((simState['__quds_frame'] as num?)?.toInt() ?? 0) * 37 + list.length;
    for (var i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2.0 + ((seedBase + i * 13) % 7) * 0.11;
      final spd = speed * (0.55 + ((seedBase + i * 29) % 10) * 0.08);
      final vz = (((seedBase + i * 17) % 11) - 5) * 0.14 * speed;
      list.add(<String, Object?>{
        'x': p.$1,
        'y': p.$2,
        'z': p.$3,
        'vx': math.cos(a) * spd,
        'vy': math.sin(a) * spd + speed * 0.25,
        'vz': vz,
        'life': life,
        'maxLife': life,
        'size': size,
        'color': color,
        'g': gravity,
      });
    }
    while (list.length > 160) {
      list.removeAt(0);
    }
  }

  double evalEase(String ease, double t) {
    final u = t.clamp(0.0, 1.0);
    return switch (ease.toLowerCase()) {
      'easein' || 'in' => u * u,
      'easeout' || 'out' => 1.0 - (1.0 - u) * (1.0 - u),
      'easeinout' ||
      'inout' =>
        u < 0.5 ? 2.0 * u * u : 1.0 - math.pow(-2.0 * u + 2.0, 2) / 2.0,
      'bounce' => () {
          if (u < 1 / 2.75) return 7.5625 * u * u;
          if (u < 2 / 2.75) {
            final x = u - 1.5 / 2.75;
            return 7.5625 * x * x + 0.75;
          }
          if (u < 2.5 / 2.75) {
            final x = u - 2.25 / 2.75;
            return 7.5625 * x * x + 0.9375;
          }
          final x = u - 2.625 / 2.75;
          return 7.5625 * x * x + 0.984375;
        }(),
      _ => u,
    };
  }

  double computeTween(
    String id,
    double from,
    double to,
    double duration,
    String ease,
    bool loop,
    bool pingPong,
  ) {
    final key = '__quds_game_tween__$id';
    final elapsed = ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
    simState[key] = elapsed;
    final dur = duration <= 0.001 ? 0.001 : duration;
    double norm;
    if (pingPong) {
      final cycle = elapsed / dur;
      final seg = cycle.floor();
      final frac = cycle - seg;
      norm = (seg % 2 == 0) ? frac : (1.0 - frac);
    } else if (loop) {
      norm = (elapsed % dur) / dur;
    } else {
      norm = (elapsed / dur).clamp(0.0, 1.0);
    }
    return from + (to - from) * evalEase(ease, norm);
  }

  QudsNamespace readDpad(String id, QudsCallContext ctx) {
    final upId = '${id}_up';
    final dnId = '${id}_down';
    final ltId = '${id}_left';
    final rtId = '${id}_right';

    bool readBtnEdgeOrHold(String btnId, String label) {
      final patched = ctx.interactiveInputs[btnId];
      final cur = interactiveRegistry[btnId];
      final val = patched is num
          ? patched.toInt()
          : (cur?.value is num ? (cur!.value as num).toInt() : 0);
      interactiveRegistry[btnId] = QudsInteractiveInput(
        id: btnId,
        kind: 'button',
        label: label,
        value: val,
      );
      final prevKey = '__quds_dpad_prev__$btnId';
      final prev = (simState[prevKey] as num?)?.toInt() ?? 0;
      simState[prevKey] = val;
      return val > prev;
    }

    var up = readBtnEdgeOrHold(upId, '⬆️');
    var down = readBtnEdgeOrHold(dnId, '⬇️');
    var left = readBtnEdgeOrHold(ltId, '⬅️');
    var right = readBtnEdgeOrHold(rtId, '➡️');

    var dx = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0);
    var dy = (up ? 1.0 : 0.0) - (down ? 1.0 : 0.0);

    // Also accept continuous analog/D-Pad stick state pushed by the Studio Gamepad
    final rawStick = ctx.interactiveInputs['__quds_dpad'] ??
        interactiveRegistry['__quds_dpad']?.value;
    if (rawStick is Map) {
      final sx = (rawStick['x'] as num?)?.toDouble() ?? 0.0;
      final sy = (rawStick['y'] as num?)?.toDouble() ?? 0.0;
      if (sx.abs() > 0.15) {
        dx = sx.clamp(-1.0, 1.0);
        if (dx < -0.25) left = true;
        if (dx > 0.25) right = true;
      }
      if (sy.abs() > 0.15) {
        dy = sy.clamp(-1.0, 1.0);
        if (dy > 0.25) up = true;
        if (dy < -0.25) down = true;
      }
    }

    return QudsNamespace('DPadState', <String, Object?>{
      'x': dx,
      'y': dy,
      'up': up,
      'down': down,
      'left': left,
      'right': right,
      'active': dx.abs() > 0.05 || dy.abs() > 0.05,
    });
  }

  // Lifecycle & input decorators: @game.on, @game.once, @game.loop, @game.state
  for (final decName in const ['on', 'once', 'loop', 'state']) {
    final targetDec = vizMod.exports[decName] as QudsCallable;
    builder.decorator(
      decName,
      (pos, named, ctx) => ctx.invokeCallable(targetDec, pos, named, ctx.span),
      signature: '@game.$decName(...)',
      documentation: 'Native game lifecycle/input decorator `@game.$decName`.',
      isSync: decName == 'on',
    );
  }

  // @game.every(seconds) decorator OR direct game.every(id, seconds, fn)
  builder.decorator(
    'every',
    (pos, named, ctx) async {
      // Decorator factory form: @game.every(1.5)
      if (pos.length == 1 && pos[0] is num) {
        final interval = numVal(pos[0], ctx.span, 1.0).clamp(0.016, 3600.0);
        final customId = named['id'] as String?;
        return QudsNativeFunction('game.every.wrapper', (wp, wn, wc) async {
          if (wp.isEmpty || wp[0] is! QudsCallable) {
            return wp.isNotEmpty ? wp[0] : null;
          }
          final fn = wp[0] as QudsCallable;
          final tid =
              customId ?? 'dec_${fn.name}_${interval.toStringAsFixed(3)}';
          final key = '__quds_game_every__$tid';
          final acc =
              ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
          if (acc >= interval) {
            simState[key] = acc - interval;
            await wc.invokeCallable(fn, const [], const {}, wc.span);
          } else {
            simState[key] = acc;
          }
          return fn;
        });
      }
      // Direct call form: game.every("spawn", 1.5, spawnFn)
      final id = pos.isNotEmpty ? '${pos[0]}' : '${named['id'] ?? 'timer'}';
      final interval = numVal(
              pos.length > 1 ? pos[1] : named['seconds'] ?? named['every'],
              ctx.span,
              1.0)
          .clamp(0.016, 3600.0);
      final fn = (pos.length > 2 ? pos[2] : named['fn']) as QudsCallable?;
      final key = '__quds_game_every__$id';
      final acc = ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
      if (acc >= interval) {
        simState[key] = acc - interval;
        if (fn != null) {
          await ctx.invokeCallable(fn, const [], const {}, ctx.span);
        }
        return true;
      }
      simState[key] = acc;
      return false;
    },
    signature:
        '@game.every(seconds: double) / every(id: String, seconds: double, fn: Function?) -> bool',
    documentation:
        'Runs a function or returns true periodically every `seconds` without manual timer boilerplate.',
  );

  builder.function(
    'after',
    (pos, named, ctx) async {
      final id = pos.isNotEmpty ? '${pos[0]}' : '${named['id'] ?? 'after'}';
      final delay = numVal(
              pos.length > 1 ? pos[1] : named['seconds'] ?? named['delay'],
              ctx.span,
              1.0)
          .clamp(0.0, 3600.0);
      final fn = (pos.length > 2 ? pos[2] : named['fn']) as QudsCallable?;
      final doneKey = '__quds_game_after_done__$id';
      if (simState[doneKey] == true) return false;
      final key = '__quds_game_after__$id';
      final acc = ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
      simState[key] = acc;
      if (acc >= delay) {
        simState[doneKey] = true;
        if (fn != null) {
          await ctx.invokeCallable(fn, const [], const {}, ctx.span);
        }
        return true;
      }
      return false;
    },
    signature: 'after(id: String, seconds: double, fn: Function?) -> bool',
    documentation:
        'Fires a one-shot delayed action after `seconds` have elapsed.',
  );

  builder.function(
    'tween',
    (pos, named, ctx) {
      final id = pos.isNotEmpty ? '${pos[0]}' : '${named['id'] ?? 'tw'}';
      final from =
          numVal(pos.length > 1 ? pos[1] : named['from'], ctx.span, 0.0);
      final to = numVal(pos.length > 2 ? pos[2] : named['to'], ctx.span, 1.0);
      final dur = numVal(
          pos.length > 3 ? pos[3] : named['duration'] ?? named['dur'],
          ctx.span,
          1.0);
      final ease = (named['ease'] as String?) ?? 'easeOut';
      final loop = (named['loop'] as bool?) ?? false;
      final pingPong = (named['pingPong'] as bool?) ?? false;
      return computeTween(id, from, to, dur, ease, loop, pingPong);
    },
    signature:
        'tween(id: String, from: double, to: double, duration: double = 1.0, ease: String = "easeOut", loop: bool = false, pingPong: bool = false) -> double',
    documentation:
        'Returns a smoothly eased value transitioning between `from` and `to`.',
  );

  builder.function(
    'save',
    (pos, named, ctx) {
      if (pos.isEmpty) return false;
      final key = '${pos[0]}';
      final value = pos.length > 1 ? pos[1] : named['value'];
      savesBucket()[key] = value;
      return true;
    },
    signature: 'save(key: String, value: Object?) -> bool',
    documentation:
        'Persists a game value (such as high score or unlocked stage) across runs.',
  );

  builder.function(
    'load',
    (pos, named, ctx) {
      if (pos.isEmpty) return named['default'];
      final key = '${pos[0]}';
      final fallback = pos.length > 1 ? pos[1] : named['default'];
      final bucket = savesBucket();
      return bucket.containsKey(key) ? bucket[key] : fallback;
    },
    signature: 'load(key: String, defaultValue: Object? = null) -> Object?',
    documentation:
        'Loads a previously saved game value, or returns `defaultValue`.',
  );

  builder.function(
    'dpad',
    (pos, named, ctx) {
      final id =
          (pos.isNotEmpty ? '${pos[0]}' : named['id'] as String?) ?? 'dpad';
      return readDpad(id, ctx);
    },
    signature: 'dpad(id: String = "dpad") -> DPadState',
    documentation:
        'Reads directional input (`x`, `y`, `up`, `down`, `left`, `right`, `active`) and activates the on-screen Gamepad D-Pad in Quds Studio.',
  );

  // Built-in audio SFX shortcut (no separate quds:audio import required)
  builder.function(
    'sfx',
    (pos, named, ctx) {
      final name =
          pos.isNotEmpty ? '${pos[0]}' : (named['name'] as String?) ?? 'pop';
      final vol = numVal(named['volume'], ctx.span, 0.7).clamp(0.0, 1.0);
      final pitch = numVal(named['pitch'], ctx.span, 1.0).clamp(0.25, 4.0);
      ctx.emitOutput(QudsAudioOutput(
        action: 'sfx',
        name: name,
        volume: vol,
        pitch: pitch,
      ));
      return true;
    },
    signature:
        'sfx(name: String, volume: double = 0.7, pitch: double = 1.0) -> bool',
    documentation: 'Plays a named procedural game sound effect.',
  );

  // Built-in texture generation shortcuts (saves real .bmp assets into workspace)
  builder.function(
    'makeTexture',
    (pos, named, ctx) {
      if (allowMutation != null && !allowMutation()) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.featureDisabled,
          'Writing workspace assets is disabled by the active execution policy.',
          ctx.span,
        );
      }
      final ws = getWorkspace?.call();
      if (ws == null) {
        throw QudsRuntimeException(
          'No QudsWorkspace is attached to save textures.',
          ctx.span,
        );
      }
      final path = '${pos[0]}';
      final style = (pos.length > 1
              ? '${pos[1]}'
              : (named['style'] as String? ?? 'crate'))
          .toLowerCase();
      final size = (numVal(named['size'], ctx.span, 64).round()).clamp(16, 128);
      final bmp = generateQudsProceduralTextureBmp(
        style,
        size: size,
        color: named['color'] as String?,
        accent: named['accent'] as String?,
      );
      ws.writeAssetBytes(path, bmp);
      return QudsWorkspace.normalizePath(path);
    },
    signature:
        'makeTexture(path: String, style: String = "crate", size: int = 64, color: String?, accent: String?) -> String',
    documentation:
        'Generates a real 24-bit BMP texture image and saves it into workspace assets for immediate use with texture:/image:.',
  );

  // Composable game prefabs (strictly inside quds:game, built from standard primitives!)
  for (final kind in const ['car', 'ship', 'hero', 'tree', 'coin']) {
    builder.function(
      kind,
      (pos, named, ctx) => dispatchPrefab(kind, pos, named, ctx),
      signature:
          '$kind(scene, id: String, pos: List?, rot: List?, scale: Object?, color: String?, accent: String?, texture: String?)',
      documentation:
          'Renders a composable $kind prefab onto a 2D or 3D scene using standard graphics primitives.',
    );
  }

  builder.function(
    'prefab',
    (pos, named, ctx) {
      if (pos.length < 2) {
        throw QudsRuntimeException(
          'game.prefab(scene, kind, id, ...) requires scene and kind.',
          ctx.span,
        );
      }
      final sceneArg = pos[0];
      final kind = '${pos[1]}'.toLowerCase();
      final rest = <Object?>[sceneArg, ...pos.sublist(2)];
      return dispatchPrefab(kind, rest, named, ctx);
    },
    signature: 'prefab(scene, kind: String, id: String?, ...)',
    documentation:
        'Renders a named composable game prefab ("car", "ship", "hero", "tree", "coin") onto a 2D or 3D scene.',
  );

  // Unified 2D/3D game handle: g = game.create("Title", mode: "3d"|"2d", preset: ..., gravity: ..., bounds: ..., fps: 60)
  builder.function(
    'create',
    (pos, named, ctx) async {
      final title = (named['title'] as String?) ??
          (pos.isNotEmpty && pos[0] is String ? pos[0] as String : 'Quds Game');
      final mode = ((named['mode'] as String?) ?? '3d').toLowerCase();
      final is3D = mode != '2d';
      final fps = (numVal(named['fps'], ctx.span, 60).round()).clamp(1, 120);

      final animFn = (is3D
          ? e3dMod.exports['animate']
          : vizMod.exports['animate']) as QudsCallable;
      final ptrFn = (is3D
          ? e3dMod.exports['pointer']
          : vizMod.exports['pointer']) as QudsCallable;
      final sceneFn = (is3D ? e3dMod.exports['scene'] : vizMod.exports['scene'])
          as QudsCallable;
      final worldFn = physMod.exports['world'] as QudsCallable;

      final clk =
          await ctx.invokeCallable(animFn, const [], {'fps': fps}, ctx.span);
      final ptr = await ctx.invokeCallable(ptrFn, const [], const {}, ctx.span);

      final worldId =
          (named['worldId'] as String?) ?? 'game_${title.hashCode.abs()}';
      final worldNamed = <String, Object?>{
        if (named['gravity'] != null) 'gravity': named['gravity'],
        if (named['damping'] != null) 'damping': named['damping'],
        if (named['substeps'] != null) 'substeps': named['substeps'],
        if (named['worldBounds'] != null) 'bounds': named['worldBounds'],
      };
      final world = await ctx.invokeCallable(
          worldFn, [worldId], worldNamed, ctx.span) as QudsNamespace;

      final sceneNamed = <String, Object?>{
        'title': title,
        'fps': fps,
        if (named['preset'] != null) 'preset': named['preset'],
        if (named['bounds'] != null && !is3D) 'bounds': named['bounds'],
        if (named['grid'] != null && !is3D) 'grid': named['grid'],
        if (named['axes'] != null && !is3D) 'axes': named['axes'],
        if (named['bg'] != null && !is3D) 'bg': named['bg'],
        if (named['sky'] != null && is3D) 'sky': named['sky'],
        if (named['fog'] != null && is3D) 'fog': named['fog'],
        if (named['sun'] != null && is3D) 'sun': named['sun'],
        if (named['ambient'] != null && is3D) 'ambient': named['ambient'],
      };
      final scene = await ctx.invokeCallable(
          sceneFn, const [], sceneNamed, ctx.span) as QudsNamespace;

      late final QudsNamespace gameHandle;
      final members = <String, Object?>{
        'title': title,
        'mode': is3D ? '3d' : '2d',
        'world': world,
        'scene': scene,
        'clk': clk,
        'ptr': ptr,
        'sfx': QudsNativeFunction('game.sfx', (p, n, c) {
          final name =
              p.isNotEmpty ? '${p[0]}' : (n['name'] as String?) ?? 'pop';
          c.emitOutput(QudsAudioOutput(
            action: 'sfx',
            name: name,
            volume: numVal(n['volume'], c.span, 0.7).clamp(0.0, 1.0),
            pitch: numVal(n['pitch'], c.span, 1.0).clamp(0.25, 4.0),
          ));
          return gameHandle;
        }),
        'burst': QudsNativeFunction('game.burst', (p, n, c) {
          spawnBurst(worldId, p, n, c.span);
          return gameHandle;
        }),
        'save': QudsNativeFunction('game.save', (p, n, c) {
          if (p.isEmpty) return false;
          savesBucket()['${p[0]}'] = p.length > 1 ? p[1] : n['value'];
          return true;
        }),
        'load': QudsNativeFunction('game.load', (p, n, c) {
          if (p.isEmpty) return n['default'];
          final k = '${p[0]}';
          final bucket = savesBucket();
          return bucket.containsKey(k)
              ? bucket[k]
              : (p.length > 1 ? p[1] : n['default']);
        }),
        'dpad': QudsNativeFunction('game.dpad', (p, n, c) {
          final did = (p.isNotEmpty ? '${p[0]}' : n['id'] as String?) ?? 'dpad';
          return readDpad(did, c);
        }),
        'every': QudsNativeFunction('game.every', (p, n, c) async {
          final id = p.isNotEmpty ? '${p[0]}' : '${n['id'] ?? 'timer'}';
          final interval = numVal(
                  p.length > 1 ? p[1] : n['seconds'] ?? n['every'], c.span, 1.0)
              .clamp(0.016, 3600.0);
          final fn = (p.length > 2 ? p[2] : n['fn']) as QudsCallable?;
          final key = '__quds_game_every__${worldId}_$id';
          final acc =
              ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
          if (acc >= interval) {
            simState[key] = acc - interval;
            if (fn != null) {
              await c.invokeCallable(fn, const [], const {}, c.span);
            }
            return true;
          }
          simState[key] = acc;
          return false;
        }),
        'after': QudsNativeFunction('game.after', (p, n, c) async {
          final id = p.isNotEmpty ? '${p[0]}' : '${n['id'] ?? 'after'}';
          final delay = numVal(
                  p.length > 1 ? p[1] : n['seconds'] ?? n['delay'], c.span, 1.0)
              .clamp(0.0, 3600.0);
          final fn = (p.length > 2 ? p[2] : n['fn']) as QudsCallable?;
          final doneKey = '__quds_game_after_done__${worldId}_$id';
          if (simState[doneKey] == true) return false;
          final key = '__quds_game_after__${worldId}_$id';
          final acc =
              ((simState[key] as num?)?.toDouble() ?? 0.0) + currentDt();
          simState[key] = acc;
          if (acc >= delay) {
            simState[doneKey] = true;
            if (fn != null) {
              await c.invokeCallable(fn, const [], const {}, c.span);
            }
            return true;
          }
          return false;
        }),
        'tween': QudsNativeFunction('game.tween', (p, n, c) {
          final id = p.isNotEmpty ? '${p[0]}' : '${n['id'] ?? 'tw'}';
          final from = numVal(p.length > 1 ? p[1] : n['from'], c.span, 0.0);
          final to = numVal(p.length > 2 ? p[2] : n['to'], c.span, 1.0);
          final dur = numVal(
              p.length > 3 ? p[3] : n['duration'] ?? n['dur'], c.span, 1.0);
          final ease = (n['ease'] as String?) ?? 'easeOut';
          final loop = (n['loop'] as bool?) ?? false;
          final pingPong = (n['pingPong'] as bool?) ?? false;
          return computeTween(
              '${worldId}_$id', from, to, dur, ease, loop, pingPong);
        }),
        'tilemap': QudsNativeFunction('game.tilemap', (p, n, c) async {
          final rawMap = p.isNotEmpty
              ? '${p[0]}'
              : (n['map'] as String? ?? n['ascii'] as String? ?? '');
          final ts =
              numVal(n['tileSize'] ?? n['size'], c.span, 1.0).clamp(0.2, 20.0);
          final depth = numVal(n['depth'], c.span, ts).clamp(0.2, 20.0);
          final topDown = (n['topDown'] as bool?) ?? false;
          final layer = (n['layer'] as String?) ?? 'tm';
          final addPhysics = (n['physics'] as bool?) ?? true;
          final legend = n['legend'] is Map ? (n['legend'] as Map) : const {};

          final rawLines = rawMap.replaceAll('\r\n', '\n').split('\n');
          while (rawLines.isNotEmpty && rawLines.first.trim().isEmpty) {
            rawLines.removeAt(0);
          }
          while (rawLines.isNotEmpty && rawLines.last.trim().isEmpty) {
            rawLines.removeLast();
          }
          var minIndent = 9999;
          for (final l in rawLines) {
            if (l.trim().isEmpty) continue;
            final ind = l.length - l.trimLeft().length;
            if (ind < minIndent) minIndent = ind;
          }
          if (minIndent == 9999) minIndent = 0;
          final lines = [
            for (final l in rawLines)
              l.length >= minIndent ? l.substring(minIndent) : l.trimLeft(),
          ];
          final rows = lines.length;
          var cols = 0;
          for (final l in lines) {
            if (l.length > cols) cols = l.length;
          }
          final defaultOx = -cols * ts * 0.5 + ts * 0.5;
          final defaultOy =
              is3D && topDown ? 0.5 * ts : -rows * ts * 0.5 + ts * 0.5;
          final origin =
              vec3(n['origin'], c.span, dx: defaultOx, dy: defaultOy, dz: 0.0);

          final spawns = <List<double>>[];
          final coins = <List<double>>[];
          final enemies = <List<double>>[];
          final goals = <List<double>>[];
          final byChar = <String, List<List<double>>>{};
          var tileCount = 0;

          final boxFn = world.members['box'] as QudsCallable?;

          for (var r = 0; r < rows; r++) {
            final line = lines[r];
            for (var col = 0; col < line.length; col++) {
              final ch = line[col];
              if (ch == '.' || ch == ' ') continue;
              final wx = origin.$1 + col * ts;
              final wy = (is3D && topDown)
                  ? origin.$2
                  : origin.$2 + (rows - 1 - r) * ts;
              final wz = (is3D && topDown)
                  ? origin.$3 + (r - rows * 0.5 + 0.5) * ts
                  : origin.$3;
              final pt = is3D ? [wx, wy, wz] : [wx, wy];
              byChar.putIfAbsent(ch, () => <List<double>>[]).add(pt);

              final custom = legend[ch];
              String kind;
              String? color;
              String? texture;
              bool isFixed = true;
              double mass = 1.4;
              String tag = 'tile';

              if (custom is Map) {
                kind = '${custom['kind'] ?? 'wall'}'.toLowerCase();
                color = custom['color'] as String?;
                texture = (custom['texture'] as String?) ??
                    (custom['image'] as String?);
                isFixed = (custom['fixed'] as bool?) ??
                    (kind != 'crate' && kind != 'box');
                mass = numVal(custom['mass'], c.span, 1.4);
                tag = '${custom['tag'] ?? kind}';
              } else if (custom is String) {
                if (custom.contains('/') || custom.contains('.')) {
                  kind = 'wall';
                  texture = custom;
                } else if (custom.startsWith('#')) {
                  kind = 'wall';
                  color = custom;
                } else {
                  kind = custom.toLowerCase();
                }
              } else {
                kind = switch (ch) {
                  '#' || '=' => 'wall',
                  'B' => 'crate',
                  'P' => 'spawn',
                  'C' => 'coin',
                  'E' => 'enemy',
                  'G' => 'goal',
                  _ => 'wall',
                };
                if (kind == 'crate') isFixed = false;
              }

              switch (kind) {
                case 'spawn':
                  spawns.add(pt);
                case 'coin':
                  coins.add(pt);
                case 'enemy':
                  enemies.add(pt);
                case 'goal':
                  goals.add(pt);
                default:
                  tileCount++;
                  final bid = '${layer}_${r}_$col';
                  final fill = color ??
                      (kind == 'crate'
                          ? '#D97706'
                          : (ch == '=' ? '#16A34A' : '#475569'));
                  if (addPhysics && boxFn != null) {
                    await c.invokeCallable(
                      boxFn,
                      [
                        bid,
                        [wx, wy, wz],
                        [ts, ts, depth],
                      ],
                      <String, Object?>{
                        'fixed': isFixed,
                        if (!isFixed) 'mass': mass,
                        'tag': tag,
                        'color': fill,
                        if (texture != null) 'texture': texture,
                        'replace': true,
                      },
                      c.span,
                    );
                  } else if (is3D && scene.members['box'] is QudsCallable) {
                    await c.invokeCallable(
                      scene.members['box'] as QudsCallable,
                      [bid],
                      <String, Object?>{
                        'pos': [wx, wy, wz],
                        'size': [ts, ts, depth],
                        'color': fill,
                        if (texture != null) 'texture': texture,
                      },
                      c.span,
                    );
                  } else if (!is3D && scene.members['rect'] is QudsCallable) {
                    await c.invokeCallable(
                      scene.members['rect'] as QudsCallable,
                      [
                        bid,
                        [wx, wy],
                        ts,
                        ts,
                      ],
                      <String, Object?>{
                        'fill': fill,
                        if (texture != null) 'texture': texture,
                        'radius': ts * 0.08,
                      },
                      c.span,
                    );
                  }
              }
            }
          }

          return QudsNamespace('TilemapResult', <String, Object?>{
            'spawn': spawns.isNotEmpty
                ? spawns.first
                : (is3D
                    ? [origin.$1, origin.$2, origin.$3]
                    : [origin.$1, origin.$2]),
            'spawns': spawns,
            'coins': coins,
            'enemies': enemies,
            'goals': goals,
            'rows': rows,
            'cols': cols,
            'width': cols * ts,
            'height': rows * ts,
            'count': tileCount,
            'positions': QudsNativeFunction('tilemap.positions', (pp, nn, cc) {
              if (pp.isEmpty) return <Object?>[];
              return byChar['${pp[0]}'] ?? <Object?>[];
            }),
          });
        }),
        'attach': QudsNativeFunction('game.attach', (p, n, c) async {
          final attachFn = scene.members['attach'] as QudsCallable;
          final args = p.isEmpty ? <Object?>[world] : p;
          await c.invokeCallable(attachFn, args, n, c.span);
          return gameHandle;
        }),
        'prefab': QudsNativeFunction('game.prefab', (p, n, c) async {
          if (p.isEmpty) return gameHandle;
          final kind = '${p[0]}'.toLowerCase();
          await dispatchPrefab(kind, [scene, ...p.sublist(1)], n, c);
          return gameHandle;
        }),
        'render': QudsNativeFunction('game.render', (p, n, c) async {
          // Automatically step & draw any active burst particles before finalizing render!
          final particles = particleBucket(worldId);
          if (particles.isNotEmpty) {
            final dt = currentDt();
            final alive = <Map<String, Object?>>[];
            final drawFn = (is3D
                ? scene.members['sphere']
                : scene.members['circle']) as QudsCallable?;
            for (var i = 0; i < particles.length; i++) {
              final pt = particles[i];
              final life = (pt['life'] as double) - dt;
              if (life <= 0) continue;
              final g = pt['g'] as double;
              final vx = pt['vx'] as double;
              final vy = (pt['vy'] as double) + g * dt;
              final vz = pt['vz'] as double;
              final nx = (pt['x'] as double) + vx * dt;
              final ny = (pt['y'] as double) + vy * dt;
              final nz = (pt['z'] as double) + vz * dt;
              pt['life'] = life;
              pt['vy'] = vy;
              pt['x'] = nx;
              pt['y'] = ny;
              pt['z'] = nz;
              alive.add(pt);
              if (drawFn != null) {
                final frac =
                    (life / (pt['maxLife'] as double)).clamp(0.15, 1.0);
                final r = (pt['size'] as double) * frac;
                if (is3D) {
                  await c.invokeCallable(
                    drawFn,
                    ['__gp_$i'],
                    <String, Object?>{
                      'pos': [nx, ny, nz],
                      'radius': r,
                      'color': pt['color'],
                      'material': 'neon',
                      'emissive': 0.85,
                      'glow': true,
                      'castShadow': false,
                    },
                    c.span,
                  );
                } else {
                  await c.invokeCallable(
                    drawFn,
                    [
                      '__gp_$i',
                      [nx, ny],
                      r,
                    ],
                    <String, Object?>{
                      'fill': pt['color'],
                      'glow': true,
                    },
                    c.span,
                  );
                }
              }
            }
            particles
              ..clear()
              ..addAll(alive);
          }
          final renderFn = scene.members['render'] as QudsCallable;
          return c.invokeCallable(renderFn, p, n, c.span);
        }),
      };

      // Expose composable prefabs directly on the game handle
      for (final pk in const ['car', 'ship', 'hero', 'tree', 'coin']) {
        members[pk] = QudsNativeFunction('game.$pk', (p, n, c) async {
          await dispatchPrefab(pk, [scene, ...p], n, c);
          return gameHandle;
        });
      }

      // Forward all scene drawing/overlay/camera/render methods cleanly
      for (final entry in scene.members.entries) {
        if (members.containsKey(entry.key)) continue;
        if (entry.value is QudsCallable) {
          final fn = entry.value as QudsCallable;
          members[entry.key] =
              QudsNativeFunction('game.${entry.key}', (p, n, c) async {
            final res = await c.invokeCallable(fn, p, n, c.span);
            if (entry.key == 'render') return res;
            return identical(res, scene) ? gameHandle : res;
          });
        }
      }

      gameHandle = QudsNamespace('QudsGame(${is3D ? "3D" : "2D"})', members);
      return gameHandle;
    },
    signature:
        'create(title: String, mode: String = "3d", preset: String?, gravity: List?, bounds: List?, fps: int = 60) -> QudsGame',
    documentation:
        'Creates a unified 2D or 3D game handle with auto-wired physics world, scene, animation clock, pointer, audio SFX, tilemaps, burst particles, timers, saves, D-Pad, and prefabs.',
  );

  return builder.build();
}
