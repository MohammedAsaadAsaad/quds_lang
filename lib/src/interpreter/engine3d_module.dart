/// Built-in `quds:engine3d` Real-Time 3D Game Engine module for the embedded
/// Quds interpreter (100% pure Dart, zero `dart:io` dependencies, 60fps-ready).
///
/// Works natively alongside `quds:physics` (`scene.syncPhysics(world, ...)`)
/// and `quds:audio` so rich 3D games can be written cleanly in interpreted Quds.
library;

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'outputs.dart';
import 'physics_module.dart';
import 'values.dart';

/// Builds the `quds:engine3d` [QudsHostModule].
QudsHostModule buildQudsEngine3DModule({
  int? maxOutputs,
  Map<String, Object?>? persistentState,
  Map<String, QudsInteractiveInput>? sharedInteractiveRegistry,
}) {
  var outputCounter = 0;
  final simState = persistentState ?? <String, Object?>{};
  final interactiveRegistry =
      sharedInteractiveRegistry ?? <String, QudsInteractiveInput>{};
  QudsAnimationSpec? activeAnimation;

  void checkOutputQuota(SourceSpan span) {
    outputCounter++;
    if (maxOutputs != null && outputCounter > maxOutputs) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.outputLimit,
        'Exceeded maximum rich output limit ($maxOutputs).',
        span,
      );
    }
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
      final x = raw.isNotEmpty ? _num3d(raw[0], span) : dx;
      final y = raw.length > 1 ? _num3d(raw[1], span) : dy;
      final z = raw.length > 2 ? _num3d(raw[2], span) : dz;
      return (x, y, z);
    }
    if (raw is Map) {
      final x = raw['x'] != null ? _num3d(raw['x'], span) : dx;
      final y = raw['y'] != null ? _num3d(raw['y'], span) : dy;
      final z = raw['z'] != null ? _num3d(raw['z'], span) : dz;
      return (x, y, z);
    }
    if (raw is QudsNamespace) {
      final x = raw.members['x'] != null ? _num3d(raw.members['x'], span) : dx;
      final y = raw.members['y'] != null ? _num3d(raw.members['y'], span) : dy;
      final z = raw.members['z'] != null ? _num3d(raw.members['z'], span) : dz;
      return (x, y, z);
    }
    throw QudsRuntimeException(
      'Expected a 3D vector [x, y, z], number, or map in quds:engine3d.',
      span,
    );
  }

  final builder = QudsHostModule.builder(
    'quds:engine3d',
    description:
        'Real-time 3D game engine with perspective & follow cameras, procedural 3D meshes, dynamic lighting, particles, HUD overlays, touch steering, and 1-line quds:physics synchronization.',
  );

  // Real-time normalized touch/pointer state: x, y in [-1, 1] for 3D canvas
  builder.function(
    'pointer',
    (pos, named, ctx) {
      final raw = ctx.interactiveInputs['__quds_pointer'];
      var x = 0.0;
      var y = 0.0;
      var down = false;
      var tapX = 0.0;
      var tapY = 0.0;
      var taps = 0;
      var vx = 0.0;
      var vy = 0.0;
      var active = false;
      if (raw is Map) {
        if (raw['x'] is num) x = (raw['x'] as num).toDouble();
        if (raw['y'] is num) y = (raw['y'] as num).toDouble();
        if (raw['down'] is bool) down = raw['down'] as bool;
        if (raw['tapX'] is num) tapX = (raw['tapX'] as num).toDouble();
        if (raw['tapY'] is num) tapY = (raw['tapY'] as num).toDouble();
        if (raw['taps'] is num) taps = (raw['taps'] as num).toInt();
        if (raw['vx'] is num) vx = (raw['vx'] as num).toDouble();
        if (raw['vy'] is num) vy = (raw['vy'] as num).toDouble();
        if (raw['active'] is bool) active = raw['active'] as bool;
      }
      return QudsNamespace('PointerState', {
        'x': x,
        'y': y,
        'down': down,
        'tapX': tapX,
        'tapY': tapY,
        'taps': taps,
        'vx': vx,
        'vy': vy,
        'active': active,
      });
    },
    signature:
        'pointer() -> PointerState {x, y, down, tapX, tapY, taps, vx, vy, active}',
    documentation:
        'Reads real-time normalized touch/mouse coordinates in [-1, 1] on the 3D viewport.',
  );

  // Frame-stepped 60fps clock (compatible with QudsSession.stepFrame)
  builder.function(
    'animate',
    (pos, named, ctx) {
      final fps = ((named['fps'] ?? (pos.isNotEmpty ? pos[0] : 60)) as num)
          .toInt()
          .clamp(1, 120);
      final duration = named['duration'] != null
          ? _num3d(named['duration'], ctx.span)
          : null;
      final loop = (named['loop'] as bool?) ?? true;
      final autoPlay = (named['autoPlay'] as bool?) ?? true;
      var t =
          (ctx.interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ?? 0.0;
      final dt =
          (ctx.interactiveInputs['__quds_anim_dt'] as num?)?.toDouble() ??
              (1.0 / fps);
      final frame =
          (ctx.interactiveInputs['__quds_anim_frame'] as num?)?.toInt() ?? 0;
      final playing =
          (ctx.interactiveInputs['__quds_anim_playing'] as bool?) ?? autoPlay;
      if (duration != null && duration > 0) {
        t = loop ? (t % duration) : t.clamp(0.0, duration);
      }
      final progress = (duration != null && duration > 0)
          ? (t / duration).clamp(0.0, 1.0)
          : 0.0;
      activeAnimation = QudsAnimationSpec(
        fps: fps,
        duration: duration,
        loop: loop,
        autoPlay: autoPlay,
        playing: playing,
        time: t,
        dt: dt,
        frame: frame,
      );
      return QudsNamespace('AnimationClock', {
        't': t,
        'time': t,
        'dt': dt,
        'frame': frame,
        'fps': fps,
        'duration': duration ?? 0.0,
        'progress': progress,
        'playing': playing,
      });
    },
    signature:
        'animate(fps: int = 60, duration: double?, loop: bool = true, autoPlay: bool = true) -> AnimationClock',
    documentation:
        'Enables frame-stepped real-time 3D game simulation and returns {t, dt, frame, fps, progress, playing}.',
  );

  // Persistent state across 60fps frames (shared with viz.state and phys.world)
  builder.function(
    'state',
    (pos, named, ctx) {
      final key = '${pos[0]}';
      final initial = pos.length > 1 ? pos[1] : named['initial'];
      if (!simState.containsKey(key)) {
        simState[key] = initial;
      }
      return simState[key];
    },
    signature: 'state(key: String, initial: Object?) -> Object?',
    documentation:
        'Reads persistent 3D game state preserved across animation frames.',
  );

  builder.function(
    'setState',
    (pos, named, ctx) {
      final key = '${pos[0]}';
      final value = pos.length > 1 ? pos[1] : named['value'];
      simState[key] = value;
      return value;
    },
    signature: 'setState(key: String, value: Object?) -> Object?',
    documentation: 'Updates persistent 3D game state for the next frame.',
  );

  // Reactive persistent state store: st = e3d.store(score: 0, stage: 1) or e3d.store({"score": 0})
  builder.function(
    'store',
    (pos, named, ctx) {
      final prefix =
          (pos.isNotEmpty && pos[0] is String) ? '${pos[0]}::' : '__store::';
      final defaults = <String, Object?>{};
      for (final arg in pos) {
        if (arg is Map) {
          for (final entry in arg.entries) {
            defaults['${entry.key}'] = entry.value;
          }
        }
      }
      for (final entry in named.entries) {
        defaults[entry.key] = entry.value;
      }

      Object? cloneDefault(Object? v) {
        if (v is List) return List<Object?>.from(v);
        if (v is Map) return Map<Object?, Object?>.from(v);
        return v;
      }

      final liveMembers = <String, Object?>{};
      for (final entry in defaults.entries) {
        final fullKey = '$prefix${entry.key}';
        if (!simState.containsKey(fullKey)) {
          simState[fullKey] = cloneDefault(entry.value);
        }
        liveMembers[entry.key] = simState[fullKey];
      }
      // Also surface any dynamically written keys from previous frames
      for (final entry in simState.entries) {
        if (entry.key.startsWith(prefix)) {
          final shortKey = entry.key.substring(prefix.length);
          liveMembers.putIfAbsent(shortKey, () => entry.value);
        }
      }

      late final QudsNamespace storeNs;
      liveMembers['reset'] = QudsNativeFunction('store.reset', (p, n, c) {
        for (final entry in defaults.entries) {
          final fresh = cloneDefault(entry.value);
          simState['$prefix${entry.key}'] = fresh;
          storeNs.members[entry.key] = fresh;
        }
        return storeNs;
      });
      liveMembers['toMap'] = QudsNativeFunction('store.toMap', (p, n, c) {
        return <String, Object?>{
          for (final k in defaults.keys) k: simState['$prefix$k'],
        };
      });

      storeNs = QudsNamespace(
        'StateStore',
        liveMembers,
        onSetMember: (member, value, span) {
          simState['$prefix$member'] = value;
          storeNs.members[member] = value;
        },
      );
      return storeNs;
    },
    signature: 'store(defaults: Map? / named fields) -> StateStore',
    documentation:
        'Creates a reactive persistent state store automatically synced across 60fps frames (st.score += 10).',
  );

  // Interactive action button (shared registry with Quds Studio controls)
  builder.function(
    'button',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final label = (named['caption'] as String?) ??
          (named['label'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      final raw = ctx.interactiveInputs[id];
      final clicks = raw is num ? raw.toInt() : 0;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'button',
        label: label,
        value: clicks,
      );
      return clicks;
    },
    signature: 'button(id: String, caption: String?) -> int',
    documentation:
        'Declares an interactive 3D game action button and returns its click count.',
  );

  // Edge-triggered button: returns true ONLY on the frame the button was clicked
  builder.function(
    'pressed',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final label = (named['caption'] as String?) ??
          (named['label'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      final raw = ctx.interactiveInputs[id];
      final clicks = raw is num ? raw.toInt() : 0;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'button',
        label: label,
        value: clicks,
      );
      final prevKey = '__quds_btn_prev_$id';
      final prev = (simState[prevKey] as num?)?.toInt() ?? 0;
      if (clicks > prev) {
        simState[prevKey] = clicks;
        return true;
      }
      if (clicks < prev) {
        simState[prevKey] = clicks;
      }
      return false;
    },
    signature: 'pressed(id: String, caption: String?) -> bool',
    documentation:
        'Declares an interactive button and returns true only on the frame it was tapped.',
  );

  // Interactive slider (shared registry with Quds Studio controls)
  builder.function(
    'slider',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final minVal =
          _num3d(named['min'] ?? (pos.length > 1 ? pos[1] : 0.0), ctx.span);
      final maxVal =
          _num3d(named['max'] ?? (pos.length > 2 ? pos[2] : 10.0), ctx.span);
      final defVal = _num3d(
          named['value'] ?? (pos.length > 3 ? pos[3] : minVal), ctx.span);
      final stepVal =
          named['step'] != null ? _num3d(named['step'], ctx.span) : null;
      final label =
          (named['caption'] as String?) ?? (named['label'] as String?) ?? id;
      var current = defVal;
      final override = ctx.interactiveInputs[id];
      if (override is num) {
        current = override.toDouble().clamp(minVal, maxVal);
      }
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'slider',
        label: label,
        value: current,
        min: minVal,
        max: maxVal,
        step: stepVal,
      );
      return current;
    },
    signature:
        'slider(id: String, min: double, max: double, value: double, caption: String?) -> double',
    documentation:
        'Declares an interactive numeric slider for 3D game parameters.',
  );

  // Main 3D Scene Builder: e3d.scene(...)
  builder.function(
    'scene',
    (pos, named, ctx) {
      final title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      final rawSky = named['sky'] ?? named['skyColors'];
      final skyColors = rawSky is List && rawSky.length >= 2
          ? [for (final c in rawSky) '$c']
          : const ['#030712', '#0B1730', '#172E56'];
      final fogColor = (named['fog'] as String?) ??
          (named['fogColor'] as String?) ??
          skyColors.last;
      final fogNear = _num3d(named['fogNear'] ?? 24.0, ctx.span);
      final fogFar = _num3d(named['fogFar'] ?? 95.0, ctx.span);
      final ambient = _num3d(named['ambient'] ?? 0.36, ctx.span);
      final sun = vec3(
        named['sun'] ?? named['sunDir'],
        ctx.span,
        dx: 0.45,
        dy: 0.85,
        dz: -0.35,
      );
      final sunColor = (named['sunColor'] as String?) ?? '#FFFBEB';
      final interactiveTouch = (named['touch'] as bool?) ?? true;

      // Allow optional fps on scene() itself if caller didn't call animate()
      if (named['fps'] is num && activeAnimation == null) {
        final fps = (named['fps'] as num).toInt().clamp(1, 120);
        final t =
            (ctx.interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ?? 0.0;
        final dt =
            (ctx.interactiveInputs['__quds_anim_dt'] as num?)?.toDouble() ??
                (1.0 / fps);
        final frame =
            (ctx.interactiveInputs['__quds_anim_frame'] as num?)?.toInt() ?? 0;
        final playing =
            (ctx.interactiveInputs['__quds_anim_playing'] as bool?) ?? true;
        activeAnimation = QudsAnimationSpec(
          fps: fps,
          playing: playing,
          time: t,
          dt: dt,
          frame: frame,
        );
      }

      var camera = const QudsCamera3D();
      var cameraShake = 0.0;
      final meshes = <QudsMesh3D>[];
      final lights = <QudsLight3D>[];
      final particles = <QudsParticle3D>[];
      final billboards = <QudsBillboard3D>[];
      final hudLabels = <QudsHudLabel3D>[];
      final hudBars = <QudsHudBar3D>[];
      final readings = <QudsTelemetryReading>[];
      var meshSeq = 0;

      late final QudsNamespace sceneObj;

      QudsMesh3D addMesh(
        String kind,
        List<Object?> p,
        Map<String, Object?> n,
        SourceSpan span, {
        double defaultSx = 1.0,
        double defaultSy = 1.0,
        double defaultSz = 1.0,
        String defaultColor = '#38BDF8',
        bool defaultCastShadow = true,
        int defaultSegments = 10,
      }) {
        final id = (n['id'] as String?) ??
            (p.isNotEmpty && p[0] is String
                ? p[0] as String
                : '${kind}_${meshSeq++}');
        final posArg = n['pos'] ??
            (p.isNotEmpty && p[0] is! String
                ? p[0]
                : (p.length > 1 ? p[1] : null));
        final p3 = vec3(posArg, span);
        final rot3 = vec3(n['rot'], span);

        double sx = defaultSx;
        double sy = defaultSy;
        double sz = defaultSz;
        if (n['size'] != null) {
          final s3 = vec3(n['size'], span,
              dx: defaultSx, dy: defaultSy, dz: defaultSz);
          sx = s3.$1;
          sy = s3.$2;
          sz = s3.$3;
        } else if (n['scale'] != null) {
          final s3 = vec3(n['scale'], span,
              dx: defaultSx, dy: defaultSy, dz: defaultSz);
          sx = s3.$1;
          sy = s3.$2;
          sz = s3.$3;
        } else if (n['radius'] != null) {
          final r = _num3d(n['radius'], span);
          if (kind == 'sphere') {
            sx = r;
            sy = r;
            sz = r;
          } else if (kind == 'cylinder' || kind == 'cone') {
            sx = r;
            sy = _num3d(n['height'] ?? defaultSy, span);
            sz = r;
          } else if (kind == 'ring') {
            sx = r;
            sy = _num3d(n['thickness'] ?? 0.24, span);
            sz = r;
          } else {
            sx = r * 2;
            sy = r * 2;
            sz = r * 2;
          }
        }
        if (kind == 'plane' &&
            n['size'] is List &&
            (n['size'] as List).length == 2) {
          final list = n['size'] as List;
          sx = _num3d(list[0], span);
          sy = 1.0;
          sz = _num3d(list[1], span);
        }

        final mesh = QudsMesh3D(
          id: id,
          kind: kind,
          x: p3.$1,
          y: p3.$2,
          z: p3.$3,
          rx: rot3.$1,
          ry: rot3.$2,
          rz: rot3.$3,
          sx: sx,
          sy: sy,
          sz: sz,
          color: (n['color'] as String?) ?? defaultColor,
          accentColor:
              (n['accent'] as String?) ?? (n['accentColor'] as String?),
          emissive: _num3d(n['emissive'] ?? 0.0, span).clamp(0.0, 1.0),
          wireframe: (n['wireframe'] as bool?) ?? false,
          glow: (n['glow'] as bool?) ?? false,
          castShadow: (n['castShadow'] as bool?) ?? defaultCastShadow,
          opacity: _num3d(n['opacity'] ?? 1.0, span).clamp(0.05, 1.0),
          gridColor: n['gridColor'] as String?,
          gridStep: _num3d(n['gridStep'] ?? 2.5, span),
          checkerColor: n['checkerColor'] as String?,
          segments: ((n['segments'] as num?)?.toInt() ?? defaultSegments)
              .clamp(5, 24),
          material: (n['material'] as String?) ?? 'auto',
          roughness: _num3d(n['roughness'] ?? 0.45, span).clamp(0.04, 1.0),
          metallic: _num3d(n['metallic'] ?? 0.0, span).clamp(0.0, 1.0),
        );
        meshes.add(mesh);
        return mesh;
      }

      sceneObj = QudsNamespace('Scene3D', <String, Object?>{
        'camera': QudsNativeFunction('scene3d.camera', (p, n, c) {
          final cp = vec3(n['pos'] ?? (p.isNotEmpty ? p[0] : null), c.span,
              dx: 0.0, dy: 5.0, dz: -12.0);
          final ct = vec3(n['target'] ?? (p.length > 1 ? p[1] : null), c.span,
              dx: 0.0, dy: 0.0, dz: 0.0);
          final cu = vec3(n['up'], c.span, dx: 0.0, dy: 1.0, dz: 0.0);
          camera = QudsCamera3D(
            x: cp.$1,
            y: cp.$2,
            z: cp.$3,
            tx: ct.$1,
            ty: ct.$2,
            tz: ct.$3,
            ux: cu.$1,
            uy: cu.$2,
            uz: cu.$3,
            fov: _num3d(n['fov'] ?? 60.0, c.span).clamp(25.0, 110.0),
            near: _num3d(n['near'] ?? 0.25, c.span).clamp(0.05, 5.0),
            far: _num3d(n['far'] ?? 180.0, c.span).clamp(20.0, 600.0),
          );
          return sceneObj;
        }),
        'followCamera': QudsNativeFunction('scene3d.followCamera', (p, n, c) {
          final tgt = vec3(n['target'] ?? (p.isNotEmpty ? p[0] : null), c.span);
          final off = vec3(n['offset'], c.span, dx: 0.0, dy: 4.5, dz: -10.5);
          final ahead = vec3(n['lookAhead'], c.span, dx: 0.0, dy: 1.0, dz: 8.0);
          camera = QudsCamera3D(
            x: tgt.$1 + off.$1,
            y: tgt.$2 + off.$2,
            z: tgt.$3 + off.$3,
            tx: tgt.$1 + ahead.$1,
            ty: tgt.$2 + ahead.$2,
            tz: tgt.$3 + ahead.$3,
            fov: _num3d(n['fov'] ?? 62.0, c.span).clamp(25.0, 110.0),
            near: _num3d(n['near'] ?? 0.25, c.span).clamp(0.05, 5.0),
            far: _num3d(n['far'] ?? 180.0, c.span).clamp(20.0, 600.0),
          );
          return sceneObj;
        }),
        'box': QudsNativeFunction('scene3d.box', (p, n, c) {
          addMesh('box', p, n, c.span, defaultColor: '#38BDF8');
          return sceneObj;
        }),
        'sphere': QudsNativeFunction('scene3d.sphere', (p, n, c) {
          addMesh('sphere', p, n, c.span,
              defaultSx: 0.6,
              defaultSy: 0.6,
              defaultSz: 0.6,
              defaultColor: '#F59E0B',
              defaultSegments: 10);
          return sceneObj;
        }),
        'cylinder': QudsNativeFunction('scene3d.cylinder', (p, n, c) {
          addMesh('cylinder', p, n, c.span,
              defaultSx: 0.5,
              defaultSy: 2.0,
              defaultSz: 0.5,
              defaultColor: '#10B981',
              defaultSegments: 10);
          return sceneObj;
        }),
        'cone': QudsNativeFunction('scene3d.cone', (p, n, c) {
          addMesh('cone', p, n, c.span,
              defaultSx: 0.6,
              defaultSy: 1.6,
              defaultSz: 0.6,
              defaultColor: '#F43F5E',
              defaultSegments: 10);
          return sceneObj;
        }),
        'pyramid': QudsNativeFunction('scene3d.pyramid', (p, n, c) {
          addMesh('pyramid', p, n, c.span,
              defaultSx: 1.4,
              defaultSy: 1.6,
              defaultSz: 1.4,
              defaultColor: '#F59E0B');
          return sceneObj;
        }),
        'plane': QudsNativeFunction('scene3d.plane', (p, n, c) {
          addMesh('plane', p, n, c.span,
              defaultSx: 60.0,
              defaultSy: 1.0,
              defaultSz: 90.0,
              defaultColor: '#0F172A',
              defaultCastShadow: false);
          return sceneObj;
        }),
        'ship': QudsNativeFunction('scene3d.ship', (p, n, c) {
          addMesh('ship', p, n, c.span,
              defaultColor: '#38BDF8', defaultCastShadow: true);
          return sceneObj;
        }),
        'car': QudsNativeFunction('scene3d.car', (p, n, c) {
          addMesh('car', p, n, c.span,
              defaultColor: '#F43F5E', defaultCastShadow: true);
          return sceneObj;
        }),
        'ring': QudsNativeFunction('scene3d.ring', (p, n, c) {
          addMesh('ring', p, n, c.span,
              defaultSx: 2.0,
              defaultSy: 0.22,
              defaultSz: 2.0,
              defaultColor: '#F59E0B',
              defaultCastShadow: false,
              defaultSegments: 14);
          return sceneObj;
        }),
        'light': QudsNativeFunction('scene3d.light', (p, n, c) {
          final lp = vec3(n['pos'] ?? (p.isNotEmpty ? p[0] : null), c.span,
              dx: 0.0, dy: 5.0, dz: 0.0);
          lights.add(QudsLight3D(
            x: lp.$1,
            y: lp.$2,
            z: lp.$3,
            color: (n['color'] as String?) ?? '#38BDF8',
            intensity: _num3d(n['intensity'] ?? 1.4, c.span),
            radius: _num3d(n['radius'] ?? 18.0, c.span),
          ));
          return sceneObj;
        }),
        'particle': QudsNativeFunction('scene3d.particle', (p, n, c) {
          final pp = vec3(n['pos'] ?? (p.isNotEmpty ? p[0] : null), c.span);
          particles.add(QudsParticle3D(
            x: pp.$1,
            y: pp.$2,
            z: pp.$3,
            size: _num3d(n['size'] ?? 0.25, c.span),
            color: (n['color'] as String?) ?? '#FDE047',
            glow: (n['glow'] as bool?) ?? true,
          ));
          return sceneObj;
        }),
        'particles': QudsNativeFunction('scene3d.particles', (p, n, c) {
          final rawPts = n['points'] ?? (p.isNotEmpty ? p[0] : null);
          final size = _num3d(n['size'] ?? 0.22, c.span);
          final color = (n['color'] as String?) ?? '#38BDF8';
          final glow = (n['glow'] as bool?) ?? true;
          if (rawPts is List) {
            for (final pt in rawPts) {
              final pp = vec3(pt, c.span);
              particles.add(QudsParticle3D(
                x: pp.$1,
                y: pp.$2,
                z: pp.$3,
                size: size,
                color: color,
                glow: glow,
              ));
            }
          }
          return sceneObj;
        }),
        'billboard': QudsNativeFunction('scene3d.billboard', (p, n, c) {
          final text = '${n['text'] ?? (p.isNotEmpty ? p[0] : '')}';
          final bp = vec3(n['pos'] ?? (p.length > 1 ? p[1] : null), c.span);
          billboards.add(QudsBillboard3D(
            x: bp.$1,
            y: bp.$2,
            z: bp.$3,
            text: text,
            color: (n['color'] as String?) ?? '#F8FAFC',
            fontSize: _num3d(n['size'] ?? 12.0, c.span),
            bg: n['bg'] as String?,
          ));
          return sceneObj;
        }),
        'hud': QudsNativeFunction('scene3d.hud', (p, n, c) {
          final text = '${n['text'] ?? (p.isNotEmpty ? p[0] : '')}';
          hudLabels.add(QudsHudLabel3D(
            text: text,
            x: _num3d(n['x'] ?? 0.5, c.span),
            y: _num3d(n['y'] ?? 0.06, c.span),
            color: (n['color'] as String?) ?? '#F8FAFC',
            fontSize: _num3d(n['size'] ?? 14.0, c.span),
            bold: (n['bold'] as bool?) ?? true,
            align: (n['align'] as String?) ?? 'center',
            bg: n['bg'] as String?,
          ));
          return sceneObj;
        }),
        'hudBar': QudsNativeFunction('scene3d.hudBar', (p, n, c) {
          final label =
              '${n['caption'] ?? n['label'] ?? (p.isNotEmpty ? p[0] : '')}';
          final val = _num3d(n['value'] ?? (p.length > 1 ? p[1] : 0.0), c.span);
          final maxVal =
              _num3d(n['max'] ?? (p.length > 2 ? p[2] : 100.0), c.span);
          hudBars.add(QudsHudBar3D(
            label: label,
            value: val,
            maxValue: maxVal <= 0 ? 100.0 : maxVal,
            x: _num3d(n['x'] ?? 0.04, c.span),
            y: _num3d(n['y'] ?? 0.04, c.span),
            width: _num3d(n['width'] ?? 0.34, c.span),
            color: (n['color'] as String?) ?? '#10B981',
          ));
          return sceneObj;
        }),
        'readout': QudsNativeFunction('scene3d.readout', (p, n, c) {
          final label =
              '${n['caption'] ?? n['label'] ?? (p.isNotEmpty ? p[0] : '')}';
          final value = '${n['value'] ?? (p.length > 1 ? p[1] : '')}';
          readings.add(QudsTelemetryReading(
            label: label,
            value: value,
            unit: n['unit'] as String?,
            color: n['color'] as String?,
          ));
          return sceneObj;
        }),
        'syncPhysics': QudsNativeFunction('scene3d.syncPhysics', (p, n, c) {
          if (p.isEmpty) {
            throw QudsRuntimeException(
              'scene.syncPhysics(world, ...) expects a quds:physics world object.',
              c.span,
            );
          }
          final first = p[0];
          final Object? rawWorld = first is QudsNamespace
              ? first.members['__quds_physics_world__']
              : (first is Map ? first['__quds_physics_world__'] : null);
          if (rawWorld is! QudsPhysicsWorld) {
            throw QudsRuntimeException(
              'scene.syncPhysics(world, ...) received an invalid physics world.',
              c.span,
            );
          }
          final styles = (n['styles'] ?? (p.length > 1 ? p[1] : null));
          final styleMap = styles is Map ? styles : const <Object?, Object?>{};
          final glowTags = <String>{
            if (n['glowTags'] is List)
              for (final t in (n['glowTags'] as List)) '$t',
          };
          final emissiveTags = <String>{
            if (n['emissiveTags'] is List)
              for (final t in (n['emissiveTags'] as List)) '$t',
          };
          final noShadowTags = <String>{
            if (n['noShadowTags'] is List)
              for (final t in (n['noShadowTags'] as List)) '$t',
          };
          final defaultEmissive =
              n['emissive'] is num ? (n['emissive'] as num).toDouble() : 0.0;

          for (final b in rawWorld.bodies.values) {
            if (!b.alive) continue;
            final tagStyle = styleMap[b.tag] is Map
                ? styleMap[b.tag] as Map
                : (styleMap[b.id] is Map ? styleMap[b.id] as Map : null);
            final kind = (tagStyle?['shape'] as String?) ??
                (b.shape == 'sphere' ? 'sphere' : 'box');
            final color = b.color ??
                (tagStyle?['color'] as String?) ??
                (b.isStatic ? '#334155' : '#38BDF8');
            final accent = tagStyle?['accent'] as String?;
            final emissive = tagStyle?['emissive'] is num
                ? (tagStyle!['emissive'] as num).toDouble()
                : (emissiveTags.contains(b.tag) || emissiveTags.contains(b.id)
                    ? 0.45
                    : defaultEmissive);
            final glow = (tagStyle?['glow'] as bool?) ??
                (glowTags.contains(b.tag) || glowTags.contains(b.id));
            final castShadow = (tagStyle?['castShadow'] as bool?) ??
                (!b.isStatic &&
                    !noShadowTags.contains(b.tag) &&
                    !noShadowTags.contains(b.id));
            final material = (tagStyle?['material'] as String?) ??
                (n['material'] as String?) ??
                (kind == 'sphere' ? 'glossy' : 'auto');
            final roughness = tagStyle?['roughness'] is num
                ? (tagStyle!['roughness'] as num).toDouble().clamp(0.04, 1.0)
                : (n['roughness'] is num
                    ? (n['roughness'] as num).toDouble().clamp(0.04, 1.0)
                    : (kind == 'sphere' ? 0.14 : 0.45));
            final metallic = tagStyle?['metallic'] is num
                ? (tagStyle!['metallic'] as num).toDouble().clamp(0.0, 1.0)
                : (n['metallic'] is num
                    ? (n['metallic'] as num).toDouble().clamp(0.0, 1.0)
                    : 0.0);

            meshes.add(QudsMesh3D(
              id: b.id,
              kind: kind,
              x: b.x,
              y: b.y,
              z: b.z,
              sx: kind == 'sphere' ? b.radius : b.w,
              sy: kind == 'sphere' ? b.radius : b.h,
              sz: kind == 'sphere' ? b.radius : b.d,
              color: color,
              accentColor: accent,
              emissive: emissive,
              glow: glow,
              castShadow: castShadow,
              material: material,
              roughness: roughness,
              metallic: metallic,
            ));
          }
          return sceneObj;
        }),
        'shake': QudsNativeFunction('scene3d.shake', (p, n, c) {
          final amt = _num3d(
            n['amount'] ?? n['intensity'] ?? (p.isNotEmpty ? p[0] : 0.35),
            c.span,
          ).clamp(0.0, 2.0);
          if (amt > cameraShake) cameraShake = amt;
          return sceneObj;
        }),
        'render': QudsNativeFunction('scene3d.render', (p, n, c) {
          checkOutputQuota(c.span);
          final out = QudsGame3DSceneOutput(
            title: title,
            skyColors: skyColors,
            fogColor: fogColor,
            fogNear: fogNear,
            fogFar: fogFar,
            ambient: ambient,
            sunX: sun.$1,
            sunY: sun.$2,
            sunZ: sun.$3,
            sunColor: sunColor,
            camera: camera,
            meshes: List<QudsMesh3D>.unmodifiable(meshes),
            lights: List<QudsLight3D>.unmodifiable(lights),
            particles: List<QudsParticle3D>.unmodifiable(particles),
            billboards: List<QudsBillboard3D>.unmodifiable(billboards),
            hudLabels: List<QudsHudLabel3D>.unmodifiable(hudLabels),
            hudBars: List<QudsHudBar3D>.unmodifiable(hudBars),
            interactiveTouch: interactiveTouch,
            interactiveInputs: List<QudsInteractiveInput>.unmodifiable(
              interactiveRegistry.values,
            ),
            readings: List<QudsTelemetryReading>.unmodifiable(readings),
            cameraShake: cameraShake,
            animation: activeAnimation,
          );
          c.emitOutput(out);
          return out.toJson();
        }),
      });
      return sceneObj;
    },
    signature:
        'scene(title: String?, sky: List?, fog: String?, fogNear: double?, fogFar: double?, ambient: double?, sun: List?, fps: int?) -> Scene3D',
    documentation:
        'Creates a real-time 3D game scene builder supporting meshes, lights, particles, HUD overlays, and physics synchronization.',
  );

  return builder.build();
}

double _num3d(Object? v, SourceSpan span) {
  if (v is num) return v.toDouble();
  throw QudsRuntimeException(
    'Expected a numeric value in quds:engine3d, got ${v.runtimeType}.',
    span,
  );
}
