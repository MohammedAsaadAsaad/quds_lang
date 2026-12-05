/// Built-in `quds:viz` scientific visualization & interactive geometry module
/// for the embedded Quds interpreter (zero `dart:io` imports).
///
/// Connects seamlessly with `quds:math::vector` (`Vec2`), `quds:math::geometry`
/// (`polygonCentroid`, `triangulatePolygon`), numeric lists, and interactive
/// host controls (draggable points, sliders, toggles).
library;

import 'dart:math' as math;

import '../source.dart';
import 'assets_module.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'outputs.dart';
import 'physics_module.dart';
import 'values.dart';
import 'workspace.dart';

/// Builds the `quds:viz` [QudsHostModule] honoring [maxPrimitives] and
/// [maxOutputs] from the active [QudsExecutionPolicy].
QudsHostModule buildQudsVizModule({
  int? maxPrimitives,
  int? maxOutputs,
  Map<String, Object?>? persistentState,
  Map<String, QudsInteractiveInput>? sharedInteractiveRegistry,
  QudsWorkspace? Function()? getWorkspace,
}) {
  var outputCounter = 0;
  final simState = persistentState ?? <String, Object?>{};
  final textureCache = <String, (int, String)>{};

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

  final interactiveRegistry =
      sharedInteractiveRegistry ?? <String, QudsInteractiveInput>{};
  QudsAnimationSpec? activeAnimation;
  var pointerRequested = false;

  final builder = QudsHostModule.builder(
    'quds:viz',
    description:
        'Scientific plotting, 3D surfaces, vector fields, graphs, time-based animations, live finger/pointer touch input, color gradients, live telemetry readouts, micro-app controls, tables, matrices, LaTeX, and interactive 2D geometry scenes.',
  );

  // Real-time finger / touch / mouse pointer state in world coordinates:
  // p = viz.pointer() -> {x, y, down, tapX, tapY, taps, vx, vy, active}
  builder.function(
    'pointer',
    (pos, named, ctx) {
      pointerRequested = true;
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
        'Reads real-time finger touch / cursor coordinates in scene world units and automatically enables direct touch input on the canvas.',
  );

  // Interactive draggable point handle: viz.point("A", 0.0, 0.0, draggable: true)
  builder.function(
    'point',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      var x = _toDouble(pos[1], ctx.span);
      var y = _toDouble(pos[2], ctx.span);
      final draggable = (named['draggable'] as bool?) ?? false;
      final label = (named['label'] as String?) ?? id;
      final color = (named['color'] as String?) ?? '#2563EB';

      final override = ctx.interactiveInputs[id];
      if (override is Map) {
        if (override['x'] is num) x = (override['x'] as num).toDouble();
        if (override['y'] is num) y = (override['y'] as num).toDouble();
      } else if (override is List && override.length >= 2) {
        x = (override[0] as num).toDouble();
        y = (override[1] as num).toDouble();
      }

      if (draggable) {
        interactiveRegistry[id] = QudsInteractiveInput(
          id: id,
          kind: 'draggablePoint',
          label: label,
          value: {'x': x, 'y': y},
        );
      }

      return QudsNamespace('GeoHandle($id)', {
        'id': id,
        'x': x,
        'y': y,
        'draggable': draggable,
        'label': label,
        'color': color,
      });
    },
    signature:
        'point(id: String, x: double, y: double, draggable: bool = false, label: String?, color: String?)',
    documentation:
        'Declares a 2D point (optionally draggable in interactive geometry scenes).',
  );

  // Interactive numeric slider: viz.slider("radius", min: 1.0, max: 10.0, value: 3.0)
  builder.function(
    'slider',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final minVal =
          _toDouble(named['min'] ?? (pos.length > 1 ? pos[1] : 0.0), ctx.span);
      final maxVal =
          _toDouble(named['max'] ?? (pos.length > 2 ? pos[2] : 10.0), ctx.span);
      final defaultVal = _toDouble(
          named['value'] ?? (pos.length > 3 ? pos[3] : minVal), ctx.span);
      final stepVal =
          named['step'] != null ? _toDouble(named['step'], ctx.span) : null;
      final label = (named['label'] as String?) ?? id;

      var current = defaultVal;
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
        'slider(id: String, min: double = 0.0, max: double = 10.0, value: double = 0.0, step: double?) -> double',
    documentation: 'Declares an interactive numeric slider parameter.',
  );

  // Interactive boolean toggle: viz.toggle("showMesh", value: true)
  builder.function(
    'toggle',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final defaultVal = (named['value'] as bool?) ??
          (pos.length > 1 ? pos[1] as bool : false);
      final label = (named['label'] as String?) ?? id;
      final override = ctx.interactiveInputs[id];
      final current = override is bool ? override : defaultVal;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'toggle',
        label: label,
        value: current,
      );
      return current;
    },
    signature:
        'toggle(id: String, value: bool = false, label: String?) -> bool',
    documentation: 'Declares an interactive boolean toggle control.',
  );

  // Micro-App Form Controls: input, number, select, color, button
  builder.function(
    'input',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final defaultVal =
          (named['value'] ?? (pos.length > 1 ? pos[1] : '')).toString();
      final label = (named['label'] as String?) ?? id;
      final override = ctx.interactiveInputs[id];
      final current = override != null ? '$override' : defaultVal;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'textInput',
        label: label,
        value: current,
      );
      return current;
    },
    signature:
        'input(id: String, value: String = "", label: String?) -> String',
    documentation: 'Declares an interactive text input control for micro-apps.',
  );

  builder.function(
    'number',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final defaultVal = _toDouble(
          named['value'] ?? (pos.length > 1 ? pos[1] : 0.0), ctx.span);
      final minVal =
          named['min'] != null ? _toDouble(named['min'], ctx.span) : null;
      final maxVal =
          named['max'] != null ? _toDouble(named['max'], ctx.span) : null;
      final stepVal =
          named['step'] != null ? _toDouble(named['step'], ctx.span) : null;
      final label = (named['label'] as String?) ?? id;
      final override = ctx.interactiveInputs[id];
      var current = override is num
          ? override.toDouble()
          : (override is String
              ? (double.tryParse(override) ?? defaultVal)
              : defaultVal);
      if (minVal != null && current < minVal) current = minVal;
      if (maxVal != null && current > maxVal) current = maxVal;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'numberInput',
        label: label,
        value: current,
        min: minVal,
        max: maxVal,
        step: stepVal,
      );
      return current;
    },
    signature:
        'number(id: String, value: double = 0.0, min: double?, max: double?, step: double?, label: String?) -> double',
    documentation: 'Declares an interactive numeric field control.',
  );

  builder.function(
    'select',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final rawOptions = (named['options'] ??
          (pos.length > 1 ? pos[1] : const [])) as Iterable;
      final options = [for (final o in rawOptions) '$o'];
      final defaultVal = named['value'] != null
          ? '${named['value']}'
          : (pos.length > 2
              ? '${pos[2]}'
              : (options.isNotEmpty ? options.first : ''));
      final label = (named['label'] as String?) ?? id;
      final override = ctx.interactiveInputs[id];
      final current = (override != null && options.contains('$override'))
          ? '$override'
          : defaultVal;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'select',
        label: label,
        value: current,
        options: options,
      );
      return current;
    },
    signature:
        'select(id: String, options: List<String>, value: String?, label: String?) -> String',
    documentation:
        'Declares an interactive dropdown / choice selector control.',
  );

  builder.function(
    'color',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final defaultVal = (named['value'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : '#2563EB');
      final label = (named['label'] as String?) ?? id;
      final override = ctx.interactiveInputs[id];
      final current = override is String ? override : defaultVal;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'color',
        label: label,
        value: current,
      );
      return current;
    },
    signature:
        'color(id: String, value: String = "#2563EB", label: String?) -> String',
    documentation: 'Declares an interactive hex color picker control.',
  );

  builder.function(
    'button',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final label = (named['label'] as String?) ??
          (named['caption'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      final override = ctx.interactiveInputs[id];
      final clicks = override is num ? override.toInt() : 0;
      interactiveRegistry[id] = QudsInteractiveInput(
        id: id,
        kind: 'button',
        label: label,
        value: clicks,
      );
      return clicks;
    },
    signature: 'button(id: String, label: String?) -> int',
    documentation:
        'Declares an interactive action button returning its tap count.',
  );

  // Edge-triggered action button: returns true ONLY on the frame it was clicked
  builder.function(
    'pressed',
    (pos, named, ctx) {
      final id = '${pos[0]}';
      final label = (named['label'] as String?) ??
          (named['caption'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      final override = ctx.interactiveInputs[id];
      final clicks = override is num ? override.toInt() : 0;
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
    signature: 'pressed(id: String, label: String?) -> bool',
    documentation:
        'Declares an interactive button and returns true only on the frame it was tapped.',
  );

  // Frame-stepped animation loop: viz.animate(fps: 60, duration: 10.0, loop: true, autoPlay: true)
  builder.function(
    'animate',
    (pos, named, ctx) {
      final fps = ((named['fps'] ?? (pos.isNotEmpty ? pos[0] : 60)) as num)
          .toInt()
          .clamp(1, 120);
      final duration = named['duration'] != null
          ? _toDouble(named['duration'], ctx.span)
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
        'Enables frame-stepped real-time simulation/animation and returns {t, dt, frame, fps, duration, progress, playing}.',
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
    documentation:
        'Updates persistent simulation state preserved into the next animation frame.',
  );

  Object? cloneDefault(Object? v) {
    if (v is List) return List<Object?>.from(v);
    if (v is Map) return Map<Object?, Object?>.from(v);
    return v;
  }

  QudsNamespace createStore(String prefix, Map<String, Object?> defaults) {
    final initKey = '${prefix}__quds_init_once__';
    final liveMembers = <String, Object?>{};
    for (final entry in defaults.entries) {
      final fullKey = '$prefix${entry.key}';
      if (!simState.containsKey(fullKey)) {
        simState[fullKey] = cloneDefault(entry.value);
      }
      liveMembers[entry.key] = simState[fullKey];
    }
    for (final entry in simState.entries) {
      if (entry.key.startsWith(prefix) && entry.key != initKey) {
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
      if (n['reinit'] == true) {
        simState.remove(initKey);
      }
      return storeNs;
    });
    liveMembers['initOnce'] =
        QudsNativeFunction('store.initOnce', (p, n, c) async {
      if (simState[initKey] == true) return false;
      simState[initKey] = true;
      final fn =
          (p.isNotEmpty && p[0] is QudsCallable) ? p[0] as QudsCallable : null;
      if (fn != null) {
        await c.invokeCallable(fn, const [], const {}, c.span);
      }
      return true;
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
  }

  // Reactive persistent state store: st = viz.store(score: 0, stage: 1) or viz.store({"score": 0})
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
      return createStore(prefix, defaults);
    },
    signature: 'store(defaults: Map? / named fields) -> StateStore',
    documentation:
        'Creates a reactive persistent state store automatically synced across 60fps frames (st.score += 10, st.initOnce(fn), st.reset()).',
  );

  // Reusable persistent 2D drag-to-aim & slingshot controller
  builder.function(
    'aimControl',
    (pos, named, ctx) {
      pointerRequested = true;
      String id = 'default';
      Object? rawPtr;
      if (pos.isNotEmpty && pos[0] is String) {
        id = pos[0] as String;
        if (pos.length > 1) rawPtr = pos[1];
      } else if (pos.isNotEmpty) {
        rawPtr = pos[0];
      }
      rawPtr ??= named['ptr'] ?? named['pointer'];
      final active = (named['active'] as bool?) ?? true;
      final origin = named['origin'] != null
          ? _extractPoint(named['origin'], ctx.span)
          : (0.0, 0.0);
      final slingshot = (named['slingshot'] as bool?) ?? true;
      final minPower = _toDouble(named['minPower'] ?? 2.0, ctx.span);
      final maxPower = _toDouble(named['maxPower'] ?? 28.0, ctx.span);
      final powerScale = _toDouble(named['powerScale'] ?? 3.6, ctx.span);
      final minPull = _toDouble(named['minPull'] ?? 0.35, ctx.span);
      final defAngle = _toDouble(named['defaultAngle'] ?? 0.65, ctx.span);
      final defPower = _toDouble(named['defaultPower'] ?? 14.0, ctx.span)
          .clamp(minPower, maxPower);

      double readPtrNum(String k) {
        if (rawPtr is QudsNamespace && rawPtr.members[k] is num) {
          return (rawPtr.members[k] as num).toDouble();
        }
        if (rawPtr is Map && rawPtr[k] is num) {
          return (rawPtr[k] as num).toDouble();
        }
        final raw = ctx.interactiveInputs['__quds_pointer'];
        if (raw is Map && raw[k] is num) return (raw[k] as num).toDouble();
        return 0.0;
      }

      bool readPtrDown() {
        if (rawPtr is QudsNamespace && rawPtr.members['down'] is bool) {
          return rawPtr.members['down'] as bool;
        }
        if (rawPtr is Map && rawPtr['down'] is bool) {
          return rawPtr['down'] as bool;
        }
        final raw = ctx.interactiveInputs['__quds_pointer'];
        if (raw is Map && raw['down'] is bool) return raw['down'] as bool;
        return false;
      }

      final key = '__quds_viz_aim_$id';
      final data = (simState[key] as Map<String, Object?>?) ??
          <String, Object?>{
            'angle': defAngle,
            'power': defPower,
            'wasDown': false,
            'startX': origin.$1,
            'startY': origin.$2,
            'lastX': origin.$1,
            'lastY': origin.$2,
            'pullDist': 0.0,
          };
      simState[key] = data;

      var angle = (data['angle'] as num).toDouble();
      var power = (data['power'] as num).toDouble();
      var wasDown = data['wasDown'] as bool;
      var startX = (data['startX'] as num).toDouble();
      var startY = (data['startY'] as num).toDouble();
      var lastX = (data['lastX'] as num).toDouble();
      var lastY = (data['lastY'] as num).toDouble();
      var pullDist = (data['pullDist'] as num).toDouble();
      var fired = false;

      if (active) {
        final down = readPtrDown();
        final px = readPtrNum('x');
        final py = readPtrNum('y');
        if (down) {
          if (!wasDown) {
            startX = named['origin'] != null ? origin.$1 : px;
            startY = named['origin'] != null ? origin.$2 : py;
          }
          final dx = slingshot ? (startX - px) : (px - startX);
          final dy = slingshot ? (startY - py) : (py - startY);
          pullDist = math.sqrt(dx * dx + dy * dy);
          if (pullDist > 0.08) {
            angle = math.atan2(dy, dx);
            power = (pullDist * powerScale).clamp(minPower, maxPower);
          }
          wasDown = true;
          lastX = px;
          lastY = py;
        } else if (wasDown) {
          wasDown = false;
          if (pullDist >= minPull) {
            fired = true;
          }
          pullDist = 0.0;
        }
      } else {
        wasDown = false;
        pullDist = 0.0;
      }

      data['angle'] = angle;
      data['power'] = power;
      data['wasDown'] = wasDown;
      data['startX'] = startX;
      data['startY'] = startY;
      data['lastX'] = lastX;
      data['lastY'] = lastY;
      data['pullDist'] = pullDist;

      final dirX = math.cos(angle);
      final dirY = math.sin(angle);
      late final QudsNamespace aimNs;
      void syncFields() {
        final a = (data['angle'] as num).toDouble();
        final pw = (data['power'] as num).toDouble();
        aimNs.members['angle'] = a;
        aimNs.members['power'] = pw;
        aimNs.members['dirX'] = math.cos(a);
        aimNs.members['dirY'] = math.sin(a);
        aimNs.members['vx'] = math.cos(a) * pw;
        aimNs.members['vy'] = math.sin(a) * pw;
      }

      aimNs = QudsNamespace(
        'AimControl2D($id)',
        <String, Object?>{
          'angle': angle,
          'power': power,
          'dirX': dirX,
          'dirY': dirY,
          'vx': dirX * power,
          'vy': dirY * power,
          'pullDist': pullDist,
          'pulling': wasDown,
          'fired': fired,
          'vector': QudsNativeFunction('aim.vector', (p, n, c) {
            final spd = _toDouble(
              n['speed'] ?? (p.isNotEmpty ? p[0] : data['power']),
              c.span,
            );
            final a = (data['angle'] as num).toDouble();
            return <double>[math.cos(a) * spd, math.sin(a) * spd];
          }),
          'reset': QudsNativeFunction('aim.reset', (p, n, c) {
            data['angle'] = defAngle;
            data['power'] = defPower;
            data['wasDown'] = false;
            data['pullDist'] = 0.0;
            syncFields();
            return aimNs;
          }),
        },
        onSetMember: (m, v, span) {
          if (m == 'angle') {
            data['angle'] = _toDouble(v, span);
            syncFields();
          } else if (m == 'power') {
            data['power'] = _toDouble(v, span).clamp(minPower, maxPower);
            syncFields();
          }
        },
      );
      return aimNs;
    },
    signature:
        'aimControl(id: String?, ptr: PointerState?, origin: List?, slingshot: bool = true, minPower: double = 2.0, maxPower: double = 28.0, powerScale: double = 3.6) -> AimControl2D',
    documentation:
        'Persistent 2D slingshot/drag-to-aim controller returning {angle, power, dirX, dirY, vx, vy, pulling, fired, vector(speed), reset()}.',
  );

  // Reusable smoothed 2D touch movement controller
  builder.function(
    'moveControl',
    (pos, named, ctx) {
      pointerRequested = true;
      String id = 'default';
      Object? rawPtr;
      if (pos.isNotEmpty && pos[0] is String) {
        id = pos[0] as String;
        if (pos.length > 1) rawPtr = pos[1];
      } else if (pos.isNotEmpty) {
        rawPtr = pos[0];
      }
      rawPtr ??= named['ptr'] ?? named['pointer'];
      final active = (named['active'] as bool?) ?? true;
      final minX = _toDouble(
        named['minX'] ??
            (named['clampX'] != null
                ? -_toDouble(named['clampX'], ctx.span).abs()
                : -100.0),
        ctx.span,
      );
      final maxX = _toDouble(
        named['maxX'] ??
            (named['clampX'] != null
                ? _toDouble(named['clampX'], ctx.span).abs()
                : 100.0),
        ctx.span,
      );
      final minY = _toDouble(
        named['minY'] ??
            (named['clampY'] != null
                ? -_toDouble(named['clampY'], ctx.span).abs()
                : -100.0),
        ctx.span,
      );
      final maxY = _toDouble(
        named['maxY'] ??
            (named['clampY'] != null
                ? _toDouble(named['clampY'], ctx.span).abs()
                : 100.0),
        ctx.span,
      );
      final smooth = _toDouble(named['smooth'] ?? 12.0, ctx.span);
      final initX = _toDouble(named['x'] ?? 0.0, ctx.span).clamp(minX, maxX);
      final initY = _toDouble(named['y'] ?? 0.0, ctx.span).clamp(minY, maxY);
      final dt = _toDouble(
        named['dt'] ?? activeAnimation?.dt ?? 0.0167,
        ctx.span,
      );

      double readPtrNum(String k) {
        if (rawPtr is QudsNamespace && rawPtr.members[k] is num) {
          return (rawPtr.members[k] as num).toDouble();
        }
        if (rawPtr is Map && rawPtr[k] is num) {
          return (rawPtr[k] as num).toDouble();
        }
        final raw = ctx.interactiveInputs['__quds_pointer'];
        if (raw is Map && raw[k] is num) return (raw[k] as num).toDouble();
        return 0.0;
      }

      bool readPtrBool(String k) {
        if (rawPtr is QudsNamespace && rawPtr.members[k] is bool) {
          return rawPtr.members[k] as bool;
        }
        if (rawPtr is Map && rawPtr[k] is bool) {
          return rawPtr[k] as bool;
        }
        final raw = ctx.interactiveInputs['__quds_pointer'];
        if (raw is Map && raw[k] is bool) return raw[k] as bool;
        return false;
      }

      final key = '__quds_viz_move_$id';
      final data = (simState[key] as Map<String, Object?>?) ??
          <String, Object?>{'x': initX, 'y': initY};
      simState[key] = data;

      var x = (data['x'] as num).toDouble();
      var y = (data['y'] as num).toDouble();
      final px = readPtrNum('x');
      final py = readPtrNum('y');
      final ptrActive = readPtrBool('active');
      final ptrDown = readPtrBool('down');

      if (active && (ptrDown || ptrActive)) {
        final targetX = px.clamp(minX, maxX);
        final targetY = py.clamp(minY, maxY);
        final alpha = (dt * smooth).clamp(0.05, 1.0);
        x += (targetX - x) * alpha;
        y += (targetY - y) * alpha;
      }
      x = x.clamp(minX, maxX);
      y = y.clamp(minY, maxY);
      data['x'] = x;
      data['y'] = y;

      late final QudsNamespace mvNs;
      mvNs = QudsNamespace('MoveControl2D($id)', <String, Object?>{
        'x': x,
        'y': y,
        'rawX': px,
        'rawY': py,
        'down': ptrDown,
        'active': ptrActive,
        'reset': QudsNativeFunction('move.reset', (p, n, c) {
          data['x'] = initX;
          data['y'] = initY;
          mvNs.members['x'] = initX;
          mvNs.members['y'] = initY;
          return mvNs;
        }),
      });
      return mvNs;
    },
    signature:
        'moveControl(id: String?, ptr: PointerState?, minX: double?, maxX: double?, minY: double?, maxY: double?, smooth: double = 12.0) -> MoveControl2D',
    documentation:
        'Persistent smoothed 2D touch movement controller returning {x, y, rawX, rawY, down, active, reset()}.',
  );

  // =========================================================================
  // Native Runtime Decorators: @viz.on, @viz.once, @viz.loop, @viz.state
  // =========================================================================

  builder.decorator(
    'on',
    (pos, named, ctx) {
      final id =
          pos.isNotEmpty ? '${pos[0]}' : (named['id'] as String?) ?? 'action';
      final label = (named['caption'] as String?) ??
          (named['label'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      return QudsNativeFunction(
        'viz.on($id)',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@viz.on("$id") must decorate a function.',
              innerCtx.span,
            );
          }
          final fn = innerPos[0] as QudsCallable;
          final raw = innerCtx.interactiveInputs[id];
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
            await innerCtx.invokeCallable(
                fn, const [], const {}, innerCtx.span);
          } else if (clicks < prev) {
            simState[prevKey] = clicks;
          }
          return fn;
        },
        isDecorator: true,
      );
    },
    signature: '@viz.on(id: String, caption: String?)',
    documentation:
        'Registers an interactive action button and automatically invokes the decorated function on tap frames.',
    isSync: true,
  );

  builder.decorator(
    'once',
    (pos, named, ctx) {
      Future<Object?> applyOnce(
          QudsCallable fn, String? explicitKey, QudsCallContext c) async {
        final key = '__quds_once_${explicitKey ?? fn.name}';
        if (simState[key] != true) {
          simState[key] = true;
          await c.invokeCallable(fn, const [], const {}, c.span);
        }
        return fn;
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return applyOnce(pos[0] as QudsCallable, null, ctx);
      }
      final keyName =
          (named['key'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      return QudsNativeFunction(
        'viz.once',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@viz.once must decorate a function.',
              innerCtx.span,
            );
          }
          return applyOnce(innerPos[0] as QudsCallable, keyName, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature: '@viz.once([key: String])',
    documentation:
        'Automatically executes the decorated setup function once on the first frame.',
  );

  builder.decorator(
    'loop',
    (pos, named, ctx) {
      Future<Object?> applyLoop(
          QudsCallable fn, int fps, QudsCallContext c) async {
        final t =
            (c.interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ?? 0.0;
        final dt =
            (c.interactiveInputs['__quds_anim_dt'] as num?)?.toDouble() ??
                (1.0 / fps);
        final frame =
            (c.interactiveInputs['__quds_anim_frame'] as num?)?.toInt() ?? 0;
        final playing =
            (c.interactiveInputs['__quds_anim_playing'] as bool?) ?? true;
        activeAnimation = QudsAnimationSpec(
          fps: fps,
          playing: playing,
          time: t,
          dt: dt,
          frame: frame,
        );
        final argCount = fn is QudsUserFunction ? fn.parameters.length : 1;
        if (argCount == 0) {
          await c.invokeCallable(fn, const [], const {}, c.span);
        } else if (argCount == 1) {
          final pName =
              fn is QudsUserFunction ? fn.parameters.first.name : 'dt';
          if (pName == 'clk' || pName == 'clock') {
            final clkNs = QudsNamespace('AnimationClock', {
              't': t,
              'time': t,
              'dt': dt,
              'frame': frame,
              'fps': fps,
              'playing': playing,
            });
            await c.invokeCallable(fn, [clkNs], const {}, c.span);
          } else {
            await c.invokeCallable(fn, [dt], const {}, c.span);
          }
        } else {
          await c.invokeCallable(fn, [dt, t], const {}, c.span);
        }
        return fn;
      }

      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return applyLoop(pos[0] as QudsCallable, 60, ctx);
      }
      final fps = ((named['fps'] ?? (pos.isNotEmpty ? pos[0] : 60)) as num)
          .toInt()
          .clamp(1, 120);
      return QudsNativeFunction(
        'viz.loop($fps)',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@viz.loop must decorate a function.',
              innerCtx.span,
            );
          }
          return applyLoop(innerPos[0] as QudsCallable, fps, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature: '@viz.loop(fps: int = 60)',
    documentation:
        'Enables the real-time animation clock and runs the decorated update function every frame.',
  );

  // Dual-mode persistent state: legacy viz.state("key", initial) OR @viz.state decorator!
  builder.decorator(
    'state',
    (pos, named, ctx) {
      Future<Object?> applyState(
          QudsCallable fn, String? explicitPrefix, QudsCallContext c) async {
        final prefix = '${explicitPrefix ?? fn.name}::';
        final raw = await c.invokeCallable(fn, const [], const {}, c.span);
        final defaults = <String, Object?>{};
        if (raw is Map) {
          for (final e in raw.entries) {
            defaults['${e.key}'] = e.value;
          }
        }
        return createStore(prefix, defaults);
      }

      if (pos.isNotEmpty &&
          pos[0] is String &&
          (pos.length >= 2 || named.containsKey('initial'))) {
        final key = '${pos[0]}';
        final initial = pos.length > 1 ? pos[1] : named['initial'];
        if (!simState.containsKey(key)) {
          simState[key] = initial;
        }
        return simState[key];
      }
      if (pos.length == 1 && pos[0] is QudsCallable && named.isEmpty) {
        return applyState(pos[0] as QudsCallable, null, ctx);
      }
      final pfx =
          (named['name'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      return QudsNativeFunction(
        'viz.state',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@viz.state must decorate a blueprint function returning a map of default fields.',
              innerCtx.span,
            );
          }
          return applyState(innerPos[0] as QudsCallable, pfx, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature:
        'state(key: String, initial: Object?) | @viz.state([name: String])',
    documentation:
        'Reads persistent simulation state across animation frames, or decorates a state-blueprint function into a live StateStore.',
  );

  builder.function(
    'time',
    (pos, named, ctx) =>
        (ctx.interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ?? 0.0,
    signature: 'time() -> double',
    documentation: 'Returns the current animation clock time in seconds.',
  );

  builder.function(
    'dt',
    (pos, named, ctx) =>
        (ctx.interactiveInputs['__quds_anim_dt'] as num?)?.toDouble() ??
        (1.0 / 60.0),
    signature: 'dt() -> double',
    documentation: 'Returns the current animation delta time in seconds.',
  );

  builder.function(
    'frame',
    (pos, named, ctx) =>
        (ctx.interactiveInputs['__quds_anim_frame'] as num?)?.toInt() ?? 0,
    signature: 'frame() -> int',
    documentation: 'Returns the current 0-based animation frame index.',
  );

  // General-purpose Color & Gradient helpers for animated curves & visualizations
  builder.function(
    'hsl',
    (pos, named, ctx) {
      final h = _toDouble(pos[0], ctx.span);
      final s = pos.length > 1
          ? _toDouble(pos[1], ctx.span)
          : (named['s'] != null ? _toDouble(named['s'], ctx.span) : 0.9);
      final l = pos.length > 2
          ? _toDouble(pos[2], ctx.span)
          : (named['l'] != null ? _toDouble(named['l'], ctx.span) : 0.55);
      return _hslToHex(h, s, l);
    },
    signature: 'hsl(h: double, s: double = 0.9, l: double = 0.55) -> String',
    documentation:
        'Converts HSL color (hue in degrees 0..360, saturation 0..1, lightness 0..1) to a #RRGGBB hex string.',
  );

  builder.function(
    'rgb',
    (pos, named, ctx) {
      final r = _toDouble(pos[0], ctx.span).round().clamp(0, 255);
      final g = _toDouble(pos[1], ctx.span).round().clamp(0, 255);
      final b = _toDouble(pos[2], ctx.span).round().clamp(0, 255);
      return '#${r.toRadixString(16).padLeft(2, '0').toUpperCase()}'
          '${g.toRadixString(16).padLeft(2, '0').toUpperCase()}'
          '${b.toRadixString(16).padLeft(2, '0').toUpperCase()}';
    },
    signature: 'rgb(r: int, g: int, b: int) -> String',
    documentation: 'Converts 0..255 RGB channels to a #RRGGBB hex string.',
  );

  builder.function(
    'lerpColor',
    (pos, named, ctx) {
      final c1 = '${pos[0]}';
      final c2 = '${pos[1]}';
      final t = _toDouble(pos[2], ctx.span);
      return qudsLerpHexColor(c1, c2, t);
    },
    signature: 'lerpColor(c1: String, c2: String, t: double) -> String',
    documentation:
        'Smoothly interpolates between two hex colors at t in [0.0, 1.0].',
  );

  builder.function(
    'gradient',
    (pos, named, ctx) {
      final colors = [for (final c in (pos[0] as Iterable)) '$c'];
      final t = _toDouble(pos[1], ctx.span);
      return qudsSampleGradientHex(colors, t);
    },
    signature: 'gradient(colors: List<String>, t: double) -> String',
    documentation:
        'Samples a multi-stop hex color gradient at t in [0.0, 1.0].',
  );

  builder.function(
    'palette',
    (pos, named, ctx) {
      final name = (pos.isNotEmpty ? '${pos[0]}' : 'rainbow').toLowerCase();
      return List<String>.from(
          _namedPalettes[name] ?? _namedPalettes['rainbow']!);
    },
    signature: 'palette(name: String = "rainbow") -> List<String>',
    documentation:
        'Returns a curated multi-stop gradient palette ("rainbow", "butterfly", "sunset", "ocean", "aurora", "neon", "fire", "viridis", "plasma").',
  );

  // Interactive 2D geometry scene builder: viz.scene(title: ..., grid: true, bounds: [minX, maxX, minY, maxY])
  builder.function(
    'scene',
    (pos, named, ctx) {
      final title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      var showGrid = (named['grid'] as bool?) ?? true;
      var showAxes = (named['axes'] as bool?) ?? true;
      final interactive = (named['interactive'] as bool?) ?? true;
      final explicitTouch = named['touch'] as bool?;
      String? backgroundColor =
          (named['bg'] as String?) ?? (named['background'] as String?);
      var backgroundGradient = <String>[
        if (named['bgGradient'] is Iterable)
          for (final c in (named['bgGradient'] as Iterable)) '$c',
      ];

      void applyPreset(String presetName) {
        switch (presetName.trim().toLowerCase()) {
          case 'daylight':
          case 'meadow':
            backgroundGradient = const ['#0EA5E9', '#38BDF8', '#BAE6FD'];
            backgroundColor = '#0EA5E9';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'canyon':
          case 'sunset':
            backgroundGradient = const ['#1E1B4B', '#9D174D', '#F59E0B'];
            backgroundColor = '#1E1B4B';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'space':
          case 'cyber':
          case 'neon':
            backgroundGradient = const ['#020617', '#0F172A', '#1E1B4B'];
            backgroundColor = '#020617';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'arcade':
          case 'dark':
            backgroundGradient = const ['#0B1120', '#0F172A', '#1E293B'];
            backgroundColor = '#0B1120';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'court':
            backgroundGradient = const ['#0F172A', '#1E293B', '#334155'];
            backgroundColor = '#0F172A';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'table':
          case 'felt':
            backgroundGradient = const ['#064E3B', '#065F46', '#047857'];
            backgroundColor = '#064E3B';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
          case 'ocean':
            backgroundGradient = const ['#082F49', '#0C4A6E', '#0369A1'];
            backgroundColor = '#082F49';
            if (!named.containsKey('grid')) showGrid = false;
            if (!named.containsKey('axes')) showAxes = false;
        }
      }

      if (named['preset'] is String) {
        applyPreset(named['preset'] as String);
      }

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

      QudsGeoBounds? fixedBounds;
      if (named['bounds'] is Iterable) {
        final b = [
          for (final v in (named['bounds'] as Iterable)) _toDouble(v, ctx.span)
        ];
        if (b.length >= 4) {
          fixedBounds = QudsGeoBounds(
            minX: b[0],
            maxX: b[1],
            minY: b[2],
            maxY: b[3],
          );
        }
      } else if (named['xMin'] != null &&
          named['xMax'] != null &&
          named['yMin'] != null &&
          named['yMax'] != null) {
        fixedBounds = QudsGeoBounds(
          minX: _toDouble(named['xMin'], ctx.span),
          maxX: _toDouble(named['xMax'], ctx.span),
          minY: _toDouble(named['yMin'], ctx.span),
          maxY: _toDouble(named['yMax'], ctx.span),
        );
      }

      final primitives = <QudsGeoPrimitive>[];
      final readings = <QudsTelemetryReading>[];
      final hudLabels = <QudsHudLabel3D>[];
      final hudBars = <QudsHudBar3D>[];
      final textures = <String, String>{};

      void addPrim(QudsGeoPrimitive prim, SourceSpan span) {
        if (maxPrimitives != null && primitives.length >= maxPrimitives) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.primitiveLimit,
            'Geometry scene exceeded maximum primitive limit ($maxPrimitives).',
            span,
          );
        }
        primitives.add(prim);
      }

      late QudsNamespace sceneObj;
      sceneObj = QudsNamespace('QudsScene', {
        'point': QudsNativeFunction('scene.point', (p, n, c) {
          final id = '${p[0]}';
          final double x;
          final double y;
          var draggable = (n['draggable'] as bool?) ?? false;
          var label = n['label'] as String?;
          var color = (n['color'] as String?) ?? '#2563EB';
          if (p.length == 2) {
            final pt = _extractPoint(p[1], c.span);
            x = pt.$1;
            y = pt.$2;
            if (p[1] is QudsNamespace) {
              final ns = p[1] as QudsNamespace;
              draggable = (n['draggable'] as bool?) ??
                  (ns.members['draggable'] as bool? ?? false);
              label ??= ns.members['label'] as String?;
              color = (n['color'] as String?) ??
                  (ns.members['color'] as String? ?? color);
            }
          } else {
            x = _toDouble(p[1], c.span);
            y = _toDouble(p[2], c.span);
          }
          addPrim(
            QudsGeoPoint(
              id: id,
              x: x,
              y: y,
              label: label ?? (draggable ? id : null),
              color: color,
              radius: (n['radius'] as num?)?.toDouble() ?? 5.0,
              draggable: draggable,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'segment': QudsNativeFunction('scene.segment', (p, n, c) {
          final id = '${p[0]}';
          final a = _extractPoint(p[1], c.span);
          final b = _extractPoint(p[2], c.span);
          addPrim(
            QudsGeoSegment(
              id: id,
              x1: a.$1,
              y1: a.$2,
              x2: b.$1,
              y2: b.$2,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#64748B',
              dashed: (n['dashed'] as bool?) ?? false,
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 2.0,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'line': QudsNativeFunction('scene.line', (p, n, c) {
          final id = '${p[0]}';
          final a = _extractPoint(p[1], c.span);
          final b = _extractPoint(p[2], c.span);
          addPrim(
            QudsGeoLine(
              id: id,
              x1: a.$1,
              y1: a.$2,
              x2: b.$1,
              y2: b.$2,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#94A3B8',
              dashed: (n['dashed'] as bool?) ?? false,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'circle': QudsNativeFunction('scene.circle', (p, n, c) {
          final id = '${p[0]}';
          final center = _extractPoint(p[1], c.span);
          final r = _toDouble(p[2], c.span);
          final rawGrad = n['fillGradient'] ?? n['gradient'];
          final fillGradient = rawGrad is Iterable
              ? [for (final col in rawGrad) '$col']
              : const <String>[];
          final tex = resolveQudsTextureAsset(
            (n['texture'] as String?) ?? (n['image'] as String?),
            getWorkspace?.call(),
            textures,
            textureCache,
          );
          addPrim(
            QudsGeoCircle(
              id: id,
              cx: center.$1,
              cy: center.$2,
              radius: r,
              label: n['label'] as String?,
              stroke: (n['stroke'] as String?) ?? '#2563EB',
              fill: n['fill'] as String?,
              fillGradient: fillGradient,
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 1.8,
              glow: (n['glow'] as bool?) ?? false,
              shadow:
                  (n['dropShadow'] as bool?) ?? (n['shadow'] as bool?) ?? false,
              dashed: (n['dashed'] as bool?) ?? false,
              texture: tex,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'rect': QudsNativeFunction('scene.rect', (p, n, c) {
          final id = '${p[0]}';
          double x, y, w, h;
          if (p.length >= 5) {
            x = _toDouble(p[1], c.span);
            y = _toDouble(p[2], c.span);
            w = _toDouble(p[3], c.span);
            h = _toDouble(p[4], c.span);
          } else {
            final pt = _extractPoint(p[1], c.span);
            x = pt.$1;
            y = pt.$2;
            w = _toDouble(p[2], c.span);
            h = _toDouble(p[3], c.span);
          }
          final rawGrad = n['fillGradient'] ?? n['gradient'];
          final fillGradient = rawGrad is Iterable
              ? [for (final col in rawGrad) '$col']
              : const <String>[];
          final tex = resolveQudsTextureAsset(
            (n['texture'] as String?) ?? (n['image'] as String?),
            getWorkspace?.call(),
            textures,
            textureCache,
          );
          addPrim(
            QudsGeoRect(
              id: id,
              x: x,
              y: y,
              width: w,
              height: h,
              radius: (n['radius'] as num?)?.toDouble() ?? 0.0,
              label: n['label'] as String?,
              stroke: (n['stroke'] as String?) ?? '#38BDF8',
              fill: n['fill'] as String?,
              fillGradient: fillGradient,
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 1.8,
              glow: (n['glow'] as bool?) ?? false,
              shadow:
                  (n['dropShadow'] as bool?) ?? (n['shadow'] as bool?) ?? false,
              texture: tex,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'sprite': QudsNativeFunction('scene.sprite', (p, n, c) {
          final id = '${p[0]}';
          double x, y, w, h;
          if (p.length >= 5 && p[1] is num) {
            x = _toDouble(p[1], c.span);
            y = _toDouble(p[2], c.span);
            w = _toDouble(p[3], c.span);
            h = _toDouble(p[4], c.span);
          } else {
            final pt = _extractPoint(n['pos'] ?? p[1], c.span);
            x = pt.$1;
            y = pt.$2;
            if (n['size'] is List && (n['size'] as List).length >= 2) {
              final s = n['size'] as List;
              w = _toDouble(s[0], c.span);
              h = _toDouble(s[1], c.span);
            } else {
              w = _toDouble(
                  n['w'] ?? n['width'] ?? (p.length > 2 ? p[2] : 1.0), c.span);
              h = _toDouble(
                  n['h'] ?? n['height'] ?? (p.length > 3 ? p[3] : w), c.span);
            }
          }
          final rawImg = (n['image'] as String?) ??
              (n['texture'] as String?) ??
              (n['src'] as String?) ??
              (p.length > 4 && p[4] is String ? p[4] as String : '');
          final resolved = resolveQudsTextureAsset(
                rawImg,
                getWorkspace?.call(),
                textures,
                textureCache,
              ) ??
              rawImg;
          addPrim(
            QudsGeoSprite(
              id: id,
              x: x,
              y: y,
              width: w,
              height: h,
              image: resolved,
              rotation: _toDouble(n['rot'] ?? n['rotation'] ?? 0.0, c.span),
              opacity: _toDouble(n['opacity'] ?? 1.0, c.span).clamp(0.0, 1.0),
              flipX: (n['flipX'] as bool?) ?? false,
              flipY: (n['flipY'] as bool?) ?? false,
              radius: (n['radius'] as num?)?.toDouble() ?? 0.0,
              tint: n['tint'] as String?,
              label: n['label'] as String?,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'arc': QudsNativeFunction('scene.arc', (p, n, c) {
          final id = '${p[0]}';
          final center = _extractPoint(p[1], c.span);
          final r = _toDouble(p[2], c.span);
          final start = _toDouble(p[3], c.span);
          final end = _toDouble(p[4], c.span);
          addPrim(
            QudsGeoArc(
              id: id,
              cx: center.$1,
              cy: center.$2,
              radius: r,
              startAngle: start,
              endAngle: end,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#10B981',
            ),
            c.span,
          );
          return sceneObj;
        }),
        'polygon': QudsNativeFunction('scene.polygon', (p, n, c) {
          final id = '${p[0]}';
          final rawPts = p[1] as Iterable;
          final pts = [for (final item in rawPts) _extractPoint(item, c.span)];
          final rawGrad = n['fillGradient'] ?? n['gradient'];
          final fillGradient = rawGrad is Iterable
              ? [for (final col in rawGrad) '$col']
              : const <String>[];
          addPrim(
            QudsGeoPolygon(
              id: id,
              points: pts,
              label: n['label'] as String?,
              stroke: (n['stroke'] as String?) ?? '#2563EB',
              fill: n['fill'] as String?,
              fillGradient: fillGradient,
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 1.9,
              glow: (n['glow'] as bool?) ?? false,
              shadow:
                  (n['dropShadow'] as bool?) ?? (n['shadow'] as bool?) ?? false,
              closed: (n['closed'] as bool?) ?? true,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'mesh': QudsNativeFunction('scene.mesh', (p, n, c) {
          final prefix = '${p[0]}';
          final triangles = p[1] as Iterable;
          final rawVerts = n['vertices'] ?? (p.length > 2 ? p[2] : null);
          final vertices = rawVerts is Iterable
              ? [for (final v in rawVerts) _extractPoint(v, c.span)]
              : null;
          var idx = 0;
          for (final tri in triangles) {
            final pts = [
              for (final pt in (tri as Iterable))
                if (pt is int &&
                    vertices != null &&
                    pt >= 0 &&
                    pt < vertices.length)
                  vertices[pt]
                else
                  _extractPoint(pt, c.span),
            ];
            addPrim(
              QudsGeoPolygon(
                id: '${prefix}_$idx',
                points: pts,
                stroke: (n['stroke'] as String?) ?? '#38BDF8',
                fill: (n['fill'] as String?) ?? '#38BDF822',
              ),
              c.span,
            );
            idx++;
          }
          return sceneObj;
        }),
        'vector': QudsNativeFunction('scene.vector', (p, n, c) {
          final id = '${p[0]}';
          final a = _extractPoint(p[1], c.span);
          final b = _extractPoint(p[2], c.span);
          addPrim(
            QudsGeoVector(
              id: id,
              x1: a.$1,
              y1: a.$2,
              x2: b.$1,
              y2: b.$2,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#F59E0B',
            ),
            c.span,
          );
          return sceneObj;
        }),
        'angle': QudsNativeFunction('scene.angle', (p, n, c) {
          final id = '${p[0]}';
          final a = _extractPoint(p[1], c.span);
          final v = _extractPoint(p[2], c.span);
          final b = _extractPoint(p[3], c.span);
          final ux = a.$1 - v.$1;
          final uy = a.$2 - v.$2;
          final wx = b.$1 - v.$1;
          final wy = b.$2 - v.$2;
          final mag =
              math.sqrt(ux * ux + uy * uy) * math.sqrt(wx * wx + wy * wy);
          var degrees = 0.0;
          if (mag > 1e-12) {
            final cosTheta = ((ux * wx + uy * wy) / mag).clamp(-1.0, 1.0);
            degrees = math.acos(cosTheta) * 180.0 / math.pi;
          }
          addPrim(
            QudsGeoAngle(
              id: id,
              ax: a.$1,
              ay: a.$2,
              vx: v.$1,
              vy: v.$2,
              bx: b.$1,
              by: b.$2,
              degrees: degrees,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#10B981',
              showDegrees: (n['showDegrees'] as bool?) ?? true,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'curve': QudsNativeFunction('scene.curve', (p, n, c) {
          final id = '${p[0]}';
          final rawPts = p[1] as Iterable;
          final pts = [for (final item in rawPts) _extractPoint(item, c.span)];
          final rawGrad = n['gradient'] ?? n['gradientColors'];
          final gradient = rawGrad is String
              ? List<String>.from(
                  _namedPalettes[rawGrad.toLowerCase()] ?? const <String>[])
              : (rawGrad is Iterable
                  ? [for (final col in rawGrad) '$col']
                  : const <String>[]);
          final rawColors = n['colors'] ?? n['pointColors'];
          final pointColors = rawColors is Iterable
              ? [for (final col in rawColors) '$col']
              : const <String>[];
          addPrim(
            QudsGeoCurve(
              id: id,
              points: pts,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#8B5CF6',
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 2.2,
              gradientColors: gradient,
              pointColors: pointColors,
              progress:
                  ((n['progress'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
              glow: (n['glow'] as bool?) ?? false,
              showHead: (n['showHead'] as bool?) ?? false,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'trail': QudsNativeFunction('scene.trail', (p, n, c) {
          final id = '${p[0]}';
          final rawPts = p[1] as Iterable;
          final pts = [for (final item in rawPts) _extractPoint(item, c.span)];
          final rawGrad = n['gradient'] ?? n['gradientColors'];
          final gradient = rawGrad is String
              ? List<String>.from(
                  _namedPalettes[rawGrad.toLowerCase()] ?? const <String>[])
              : (rawGrad is Iterable
                  ? [for (final col in rawGrad) '$col']
                  : const <String>[]);
          final rawColors = n['colors'] ?? n['pointColors'];
          final pointColors = rawColors is Iterable
              ? [for (final col in rawColors) '$col']
              : const <String>[];
          addPrim(
            QudsGeoCurve(
              id: id,
              points: pts,
              label: n['label'] as String?,
              color: (n['color'] as String?) ?? '#38BDF8',
              strokeWidth: (n['strokeWidth'] as num?)?.toDouble() ?? 2.0,
              gradientColors: gradient,
              pointColors: pointColors,
              progress:
                  ((n['progress'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
              glow: (n['glow'] as bool?) ?? true,
              showHead: (n['showHead'] as bool?) ?? false,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'readout': QudsNativeFunction('scene.readout', (p, n, c) {
          final label = '${p[0]}';
          final rawVal = p.length > 1 ? p[1] : n['value'];
          final value = rawVal is double
              ? rawVal.toStringAsFixed((n['decimals'] as num?)?.toInt() ?? 2)
              : '$rawVal';
          readings.add(
            QudsTelemetryReading(
              label: label,
              value: value,
              unit: n['unit'] as String?,
              color: n['color'] as String?,
            ),
          );
          return sceneObj;
        }),
        'metrics': QudsNativeFunction('scene.metrics', (p, n, c) {
          final raw = p[0];
          if (raw is Map) {
            for (final entry in raw.entries) {
              final v = entry.value;
              readings.add(
                QudsTelemetryReading(
                  label: '${entry.key}',
                  value: v is double ? v.toStringAsFixed(2) : '$v',
                ),
              );
            }
          }
          return sceneObj;
        }),
        'intersect': QudsNativeFunction('scene.intersect', (p, n, c) {
          final a1 = _extractPoint(p[0], c.span);
          final a2 = _extractPoint(p[1], c.span);
          final b1 = _extractPoint(p[2], c.span);
          final b2 = _extractPoint(p[3], c.span);
          final denom = (a1.$1 - a2.$1) * (b1.$2 - b2.$2) -
              (a1.$2 - a2.$2) * (b1.$1 - b2.$1);
          if (denom.abs() < 1e-12) return null;
          final detA = a1.$1 * a2.$2 - a1.$2 * a2.$1;
          final detB = b1.$1 * b2.$2 - b1.$2 * b2.$1;
          final ix = (detA * (b1.$1 - b2.$1) - (a1.$1 - a2.$1) * detB) / denom;
          final iy = (detA * (b1.$2 - b2.$2) - (a1.$2 - a2.$2) * detB) / denom;
          return [ix, iy];
        }),
        'label': QudsNativeFunction('scene.label', (p, n, c) {
          final id = '${p[0]}';
          final pt = _extractPoint(p[1], c.span);
          final text = '${p[2]}';
          addPrim(
            QudsGeoLabel(
              id: id,
              x: pt.$1,
              y: pt.$2,
              text: text,
              color: (n['color'] as String?) ?? '#F8FAFC',
              fontSize: (n['fontSize'] as num?)?.toDouble() ?? 11.5,
              bold: (n['bold'] as bool?) ?? false,
              align: (n['align'] as String?) ?? 'left',
              bg: n['bg'] as String?,
            ),
            c.span,
          );
          return sceneObj;
        }),
        'syncPhysics': QudsNativeFunction('scene.syncPhysics', (p, n, c) {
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
          final excludeTags = <String>{
            if (n['excludeTags'] is List)
              for (final t in (n['excludeTags'] as List)) '$t',
          };
          final excludeIds = <String>{
            if (n['excludeIds'] is List)
              for (final t in (n['excludeIds'] as List)) '$t',
          };
          final glowTags = <String>{
            if (n['glowTags'] is List)
              for (final t in (n['glowTags'] as List)) '$t',
          };
          final defaultGloss = (n['gloss'] as bool?) ?? true;
          final defaultShadow =
              (n['dropShadow'] as bool?) ?? (n['shadow'] as bool?) ?? true;
          final useXZ = ((n['plane'] as String?) ?? 'xy').toLowerCase() == 'xz';

          for (final b in rawWorld.bodies.values) {
            if (!b.alive) continue;
            if (excludeTags.contains(b.tag) || excludeIds.contains(b.id)) {
              continue;
            }
            final tagStyle = styleMap[b.id] is Map
                ? styleMap[b.id] as Map
                : (styleMap[b.tag] is Map ? styleMap[b.tag] as Map : null);
            final px = b.x;
            final py = useXZ ? b.z : b.y;
            final fill = (tagStyle?['fill'] as String?) ??
                (tagStyle?['color'] as String?) ??
                b.color ??
                (b.isStatic ? '#475569' : '#38BDF8');
            final stroke = (tagStyle?['stroke'] as String?) ?? '#0F172ACC';
            final strokeWidth =
                (tagStyle?['strokeWidth'] as num?)?.toDouble() ?? 1.5;
            final glow = (tagStyle?['glow'] as bool?) ??
                b.glow ??
                (glowTags.contains(b.tag) || glowTags.contains(b.id));
            final shadow = (tagStyle?['shadow'] as bool?) ??
                (!b.isStatic && defaultShadow);
            final gloss = (tagStyle?['gloss'] as bool?) ?? defaultGloss;
            final rawTex = (tagStyle?['texture'] as String?) ??
                (tagStyle?['image'] as String?) ??
                b.texture;
            final resolvedTex = resolveQudsTextureAsset(
              rawTex,
              getWorkspace?.call(),
              textures,
              textureCache,
            );

            if (b.shape == 'sphere') {
              final r = (tagStyle?['radius'] as num?)?.toDouble() ?? b.radius;
              if (shadow) {
                addPrim(
                  QudsGeoCircle(
                    id: 'phys_sh_${b.id}',
                    cx: px + r * 0.16,
                    cy: py - r * 0.18,
                    radius: r * 1.02,
                    stroke: '#00000000',
                    fill: '#00000044',
                  ),
                  c.span,
                );
              }
              addPrim(
                QudsGeoCircle(
                  id: 'phys_${b.id}',
                  cx: px,
                  cy: py,
                  radius: r,
                  stroke: stroke,
                  fill: fill,
                  strokeWidth: strokeWidth,
                  glow: glow,
                  texture: resolvedTex,
                ),
                c.span,
              );
              if (gloss && resolvedTex == null) {
                addPrim(
                  QudsGeoCircle(
                    id: 'phys_hi_${b.id}',
                    cx: px - r * 0.30,
                    cy: py + r * 0.30,
                    radius: math.max(0.04, r * 0.27),
                    stroke: '#00000000',
                    fill: '#FFFFFFAA',
                  ),
                  c.span,
                );
              }
            } else {
              final bw = b.w;
              final bh = useXZ ? b.d : b.h;
              addPrim(
                QudsGeoRect(
                  id: 'phys_${b.id}',
                  x: px,
                  y: py,
                  width: bw,
                  height: bh,
                  radius: (tagStyle?['radius'] as num?)?.toDouble() ?? 0.08,
                  stroke: stroke,
                  fill: fill,
                  strokeWidth: strokeWidth,
                  glow: glow,
                  shadow: shadow,
                  texture: resolvedTex,
                ),
                c.span,
              );
            }
          }
          return sceneObj;
        }),
        'attach': QudsNativeFunction('scene.attach', (p, n, c) async {
          if (p.isEmpty) {
            throw QudsRuntimeException(
              'scene.attach(world, ...) expects a quds:physics world object.',
              c.span,
            );
          }
          final first = p[0];
          if (n['step'] == true || n['dt'] != null) {
            final dt = _toDouble(
              n['dt'] ?? activeAnimation?.dt ?? 0.0167,
              c.span,
            );
            if (first is QudsNamespace &&
                first.members['step'] is QudsCallable) {
              await c.invokeCallable(
                first.members['step'] as QudsCallable,
                [dt],
                const {},
                c.span,
              );
            }
          }
          final syncFn = sceneObj.members['syncPhysics'] as QudsCallable;
          await c.invokeCallable(syncFn, p, n, c.span);
          return sceneObj;
        }),
        'preset': QudsNativeFunction('scene.preset', (p, n, c) {
          final name =
              (n['name'] as String?) ?? (p.isNotEmpty ? '${p[0]}' : 'arcade');
          applyPreset(name);
          return sceneObj;
        }),
        'hud': QudsNativeFunction('scene.hud', (p, n, c) {
          final text = '${n['text'] ?? (p.isNotEmpty ? p[0] : '')}';
          hudLabels.add(QudsHudLabel3D(
            text: text,
            x: _toDouble(n['x'] ?? 0.5, c.span),
            y: _toDouble(n['y'] ?? 0.06, c.span),
            color: (n['color'] as String?) ?? '#F8FAFC',
            fontSize: _toDouble(n['size'] ?? n['fontSize'] ?? 13.5, c.span),
            bold: (n['bold'] as bool?) ?? true,
            align: (n['align'] as String?) ?? 'center',
            bg: n['bg'] as String?,
          ));
          return sceneObj;
        }),
        'hudBar': QudsNativeFunction('scene.hudBar', (p, n, c) {
          final label =
              '${n['caption'] ?? n['label'] ?? (p.isNotEmpty ? p[0] : '')}';
          final val =
              _toDouble(n['value'] ?? (p.length > 1 ? p[1] : 0.0), c.span);
          final maxVal =
              _toDouble(n['max'] ?? (p.length > 2 ? p[2] : 100.0), c.span);
          hudBars.add(QudsHudBar3D(
            label: label,
            value: val,
            maxValue: maxVal <= 0 ? 100.0 : maxVal,
            x: _toDouble(n['x'] ?? 0.04, c.span),
            y: _toDouble(n['y'] ?? 0.04, c.span),
            width: _toDouble(n['width'] ?? 0.34, c.span),
            color: (n['color'] as String?) ?? '#10B981',
          ));
          return sceneObj;
        }),
        'overlay': QudsNativeFunction('scene.overlay', (p, n, c) {
          final hdr = (n['title'] as String?) ??
              (p.isNotEmpty && p[0] is String ? p[0] as String : null);
          if (hdr != null && hdr.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: hdr,
              x: _toDouble(n['titleX'] ?? 0.5, c.span),
              y: _toDouble(n['titleY'] ?? 0.045, c.span),
              color: (n['titleColor'] as String?) ?? '#F8FAFC',
              fontSize: _toDouble(n['titleSize'] ?? 13.0, c.span),
              bold: true,
              align: (n['titleAlign'] as String?) ?? 'center',
              bg: (n['titleBg'] as String?) ?? '#0F172ACC',
            ));
          }
          final sub = (n['subtitle'] as String?) ?? (n['msg'] as String?);
          if (sub != null && sub.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: sub,
              x: 0.5,
              y: 0.11,
              color: (n['subtitleColor'] as String?) ?? '#A7F3D0',
              fontSize: 11.2,
              bold: true,
              align: 'center',
              bg: (n['subtitleBg'] as String?) ?? '#020617AA',
            ));
          }
          void addBarFromSpec(Object? spec, int idx, double startY) {
            if (spec is List && spec.length >= 2) {
              final lbl = '${spec[0]}';
              final val = _toDouble(spec[1], c.span);
              final maxV =
                  spec.length >= 3 ? _toDouble(spec[2], c.span) : 100.0;
              final col = spec.length >= 4 ? '${spec[3]}' : '#10B981';
              hudBars.add(QudsHudBar3D(
                label: lbl,
                value: val,
                maxValue: maxV <= 0 ? 100.0 : maxV,
                x: 0.04,
                y: startY + idx * 0.055,
                width: 0.34,
                color: col,
              ));
            }
          }

          final barStartY = sub != null && sub.isNotEmpty
              ? 0.18
              : (hdr != null && hdr.isNotEmpty ? 0.11 : 0.04);
          var barIdx = 0;
          if (n['bar'] != null) {
            addBarFromSpec(n['bar'], barIdx++, barStartY);
          }
          if (n['bars'] is List) {
            for (final bSpec in (n['bars'] as List)) {
              addBarFromSpec(bSpec, barIdx++, barStartY);
            }
          }
          final rawStats = n['stats'] ?? n['readouts'];
          if (rawStats is List) {
            for (final item in rawStats) {
              if (item is List && item.length >= 2) {
                readings.add(QudsTelemetryReading(
                  label: '${item[0]}',
                  value: '${item[1]}',
                  color: item.length >= 3 ? '${item[2]}' : null,
                  unit: item.length >= 4 ? '${item[3]}' : null,
                ));
              }
            }
          } else if (rawStats is Map) {
            for (final e in rawStats.entries) {
              readings.add(QudsTelemetryReading(
                label: '${e.key}',
                value: '${e.value}',
                color: '#38BDF8',
              ));
            }
          }
          final hint = n['hint'] as String?;
          if (hint != null && hint.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: hint,
              x: 0.5,
              y: 0.94,
              color: (n['hintColor'] as String?) ?? '#CBD5E1',
              fontSize: 11.2,
              bold: true,
              align: 'center',
              bg: (n['hintBg'] as String?) ?? '#0F172ABB',
            ));
          }
          final banner = n['banner'] as String?;
          if (banner != null && banner.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: banner,
              x: 0.5,
              y: 0.48,
              color: (n['bannerColor'] as String?) ?? '#FEF08A',
              fontSize: 16.0,
              bold: true,
              align: 'center',
              bg: (n['bannerBg'] as String?) ?? '#065F46',
            ));
          }
          return sceneObj;
        }),
        'render': QudsNativeFunction('scene.render', (p, n, c) {
          checkOutputQuota(c.span);
          final output = QudsGeometrySceneOutput(
            primitives: List.unmodifiable(primitives),
            bounds: fixedBounds ?? _computeBounds(primitives),
            interactiveInputs: List.unmodifiable(interactiveRegistry.values),
            readings: List.unmodifiable(readings),
            hudLabels: List.unmodifiable(hudLabels),
            hudBars: List.unmodifiable(hudBars),
            textures: Map<String, String>.unmodifiable(textures),
            backgroundColor: backgroundColor,
            backgroundGradient: List<String>.unmodifiable(backgroundGradient),
            animation: activeAnimation,
            title: title,
            showGrid: showGrid,
            showAxes: showAxes,
            interactive: interactive,
            interactiveTouch: explicitTouch ?? pointerRequested,
          );
          c.emitOutput(output);
          return output;
        }),
      });
      return sceneObj;
    },
    signature:
        'scene(title: String?, preset: String?, grid: bool = true, axes: bool = true, interactive: bool = true, bounds: List<double>?, fps: int?)',
    documentation:
        'Creates an interactive 2D geometry, sprite, & animation scene builder with presets, HUD overlays, physics attachment, and real image textures.',
  );

  // Quick 2D plot: viz.plot(xs, ys, title: ..., kind: "line")
  builder.function(
    'plot',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final xs = _toDoubleList(pos[0], ctx.span);
      final ys = _toDoubleList(pos[1], ctx.span);
      if (maxPrimitives != null && xs.length > maxPrimitives) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.primitiveLimit,
          'Plot point count (${xs.length}) exceeded maximum primitive limit ($maxPrimitives).',
          ctx.span,
        );
      }
      final kind = (named['kind'] as String?) ?? 'line';
      final out = QudsPlot2DOutput(
        interactiveInputs: List.unmodifiable(interactiveRegistry.values),
        animation: activeAnimation,
        title: named['title'] as String?,
        subtitle: named['subtitle'] as String?,
        xLabel: named['xLabel'] as String?,
        yLabel: named['yLabel'] as String?,
        showGrid: (named['grid'] as bool?) ?? true,
        showLegend: (named['legend'] as bool?) ?? true,
        style: _parseChartStyle(named, ctx.span),
        series: [
          QudsPlotSeries(
            xs: xs,
            ys: ys,
            name: (named['name'] as String?) ?? '',
            kind: kind,
            color: (named['color'] as String?) ?? '#2563EB',
            secondaryColor: named['secondaryColor'] as String?,
            strokeWidth:
                _optDouble(named['width'] ?? named['strokeWidth']) ?? 2.4,
            dash: (named['dash'] as String?) ?? 'solid',
            smooth: (named['smooth'] as bool?) ?? (kind != 'step'),
            fillArea: (named['fill'] as bool?) ?? (kind == 'area'),
            fillOpacity:
                _optDouble(named['fillOpacity'] ?? named['opacity']) ?? 0.28,
            marker: (named['marker'] as String?) ??
                (kind == 'scatter' ? 'circle' : 'none'),
            markerSize: _optDouble(named['markerSize'] ?? named['size']) ?? 4.2,
            showValues: (named['showValues'] as bool?) ?? false,
            barRadius: _optDouble(named['radius'] ?? named['barRadius']) ?? 6.0,
          ),
        ],
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'plot(xs: List<num>, ys: List<num>, title: String?, xLabel: String?, yLabel: String?, kind: String = "line", color: String?, theme: String?, interactive: bool = true, animate: bool = false)',
    documentation:
        'Emits a customizable 2D plot (line, area, bar, scatter, step) with optional animation and interactivity.',
  );

  // Full customizable 2D chart builder: viz.chart(title: ..., theme: ..., interactive: ..., animate: ...)
  builder.function(
    'chart',
    (pos, named, ctx) {
      var title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      var subtitle = named['subtitle'] as String?;
      var xLabel = named['xLabel'] as String?;
      var yLabel = named['yLabel'] as String?;
      var showGrid = (named['grid'] as bool?) ?? true;
      var showLegend = (named['legend'] as bool?) ?? true;
      var style = _parseChartStyle(named, ctx.span);
      final seriesList = <QudsPlotSeries>[];
      final annotations = <QudsPlotAnnotation>[];
      const palette = <String>[
        '#38BDF8',
        '#8B5CF6',
        '#10B981',
        '#F59E0B',
        '#F43F5E',
        '#06B6D4',
        '#EC4899',
        '#A3E635',
      ];
      String nextColor(Map<String, Object?> n) =>
          (n['color'] as String?) ??
          palette[seriesList.length % palette.length];

      late QudsNamespace chartObj;
      chartObj = QudsNamespace('QudsChart2D', {
        'style': QudsNativeFunction('chart.style', (p, n, c) {
          style = _parseChartStyle(n, c.span, base: style);
          if (n.containsKey('title')) title = n['title'] as String?;
          if (n.containsKey('subtitle')) subtitle = n['subtitle'] as String?;
          if (n.containsKey('grid')) {
            showGrid = (n['grid'] as bool?) ?? showGrid;
          }
          if (n.containsKey('legend')) {
            showLegend = (n['legend'] as bool?) ?? showLegend;
          }
          return chartObj;
        }),
        'axes': QudsNativeFunction('chart.axes', (p, n, c) {
          if (n.containsKey('xLabel')) xLabel = n['xLabel'] as String?;
          if (n.containsKey('yLabel')) yLabel = n['yLabel'] as String?;
          if (n.containsKey('grid')) {
            showGrid = (n['grid'] as bool?) ?? showGrid;
          }
          style = _parseChartStyle(n, c.span, base: style);
          return chartObj;
        }),
        'line': QudsNativeFunction('chart.line', (p, n, c) {
          final xs = _toDoubleList(p[0], c.span);
          final ys = _toDoubleList(p[1], c.span);
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            name: (n['name'] as String?) ?? 'S${seriesList.length + 1}',
            kind: 'line',
            color: nextColor(n),
            secondaryColor: n['secondaryColor'] as String?,
            strokeWidth: _optDouble(n['width'] ?? n['strokeWidth']) ?? 2.5,
            dash: (n['dash'] as String?) ?? 'solid',
            smooth: (n['smooth'] as bool?) ?? true,
            fillArea: (n['fill'] as bool?) ?? false,
            fillOpacity: _optDouble(n['fillOpacity'] ?? n['opacity']) ?? 0.24,
            marker: (n['marker'] as String?) ?? 'none',
            markerSize: _optDouble(n['markerSize'] ?? n['size']) ?? 4.2,
            showValues: (n['showValues'] as bool?) ?? false,
          ));
          return chartObj;
        }),
        'area': QudsNativeFunction('chart.area', (p, n, c) {
          final xs = _toDoubleList(p[0], c.span);
          final ys = _toDoubleList(p[1], c.span);
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            name: (n['name'] as String?) ?? 'Area ${seriesList.length + 1}',
            kind: 'area',
            color: nextColor(n),
            secondaryColor: n['secondaryColor'] as String?,
            strokeWidth: _optDouble(n['width'] ?? n['strokeWidth']) ?? 2.4,
            dash: (n['dash'] as String?) ?? 'solid',
            smooth: (n['smooth'] as bool?) ?? true,
            fillArea: true,
            fillOpacity: _optDouble(n['opacity'] ?? n['fillOpacity']) ?? 0.34,
            marker: (n['marker'] as String?) ?? 'none',
            markerSize: _optDouble(n['markerSize'] ?? n['size']) ?? 4.0,
            showValues: (n['showValues'] as bool?) ?? false,
          ));
          return chartObj;
        }),
        'step': QudsNativeFunction('chart.step', (p, n, c) {
          final xs = _toDoubleList(p[0], c.span);
          final ys = _toDoubleList(p[1], c.span);
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            name: (n['name'] as String?) ?? 'Step ${seriesList.length + 1}',
            kind: 'step',
            color: nextColor(n),
            strokeWidth: _optDouble(n['width'] ?? n['strokeWidth']) ?? 2.4,
            fillArea: (n['fill'] as bool?) ?? false,
            fillOpacity: _optDouble(n['opacity'] ?? n['fillOpacity']) ?? 0.22,
            marker: (n['marker'] as String?) ?? 'none',
          ));
          return chartObj;
        }),
        'bar': QudsNativeFunction('chart.bar', (p, n, c) {
          final rawX = p[0];
          final ys = _toDoubleList(p[1], c.span);
          late List<double> xs;
          var labels = <String>[];
          if (rawX is Iterable && rawX.isNotEmpty && rawX.first is String) {
            labels = [for (final item in rawX) '$item'];
            xs = [for (var i = 0; i < ys.length; i++) i.toDouble()];
          } else {
            xs = _toDoubleList(rawX, c.span);
            if (n['labels'] is Iterable) {
              labels = [for (final item in (n['labels'] as Iterable)) '$item'];
            }
          }
          final colors = n['colors'] is Iterable
              ? [for (final col in (n['colors'] as Iterable)) '$col']
              : const <String>[];
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            labels: labels,
            colors: colors,
            name: (n['name'] as String?) ?? 'Bar ${seriesList.length + 1}',
            kind: 'bar',
            color: nextColor(n),
            secondaryColor: n['secondaryColor'] as String?,
            showValues: (n['showValues'] as bool?) ?? false,
            barRadius: _optDouble(n['radius'] ?? n['barRadius']) ?? 7.0,
          ));
          return chartObj;
        }),
        'scatter': QudsNativeFunction('chart.scatter', (p, n, c) {
          final xs = _toDoubleList(p[0], c.span);
          final ys = _toDoubleList(p[1], c.span);
          final sizes = n['sizes'] is Iterable
              ? _toDoubleList(n['sizes'], c.span)
              : const <double>[];
          final labels = n['labels'] is Iterable
              ? [for (final item in (n['labels'] as Iterable)) '$item']
              : const <String>[];
          final colors = n['colors'] is Iterable
              ? [for (final col in (n['colors'] as Iterable)) '$col']
              : const <String>[];
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            sizes: sizes,
            labels: labels,
            colors: colors,
            name: (n['name'] as String?) ?? 'Scatter ${seriesList.length + 1}',
            kind: sizes.isNotEmpty ? 'bubble' : 'scatter',
            color: nextColor(n),
            marker: (n['marker'] as String?) ?? 'circle',
            markerSize: _optDouble(n['size'] ?? n['markerSize']) ?? 5.5,
            showValues: (n['showValues'] as bool?) ?? false,
          ));
          return chartObj;
        }),
        'pie': QudsNativeFunction('chart.pie', (p, n, c) {
          final labels = [for (final item in (p[0] as Iterable)) '$item'];
          final ys = _toDoubleList(p[1], c.span);
          final xs = [for (var i = 0; i < ys.length; i++) i.toDouble()];
          final donut = (n['donut'] as bool?) ?? false;
          final donutRatio =
              _optDouble(n['donutRatio']) ?? (donut ? 0.56 : style.donutRatio);
          if (donutRatio > 0 || n.containsKey('centerText')) {
            style = _parseChartStyle(
              {
                'donutRatio': donutRatio,
                if (n.containsKey('centerText')) 'centerText': n['centerText'],
              },
              c.span,
              base: style,
            );
          }
          final colors = n['colors'] is Iterable
              ? [for (final col in (n['colors'] as Iterable)) '$col']
              : const <String>[];
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            labels: labels,
            colors: colors,
            name: (n['name'] as String?) ?? '',
            kind: donut || donutRatio > 0.05 ? 'donut' : 'pie',
            color: nextColor(n),
            showValues: (n['showValues'] as bool?) ?? true,
          ));
          return chartObj;
        }),
        'radar': QudsNativeFunction('chart.radar', (p, n, c) {
          final labels = [for (final item in (p[0] as Iterable)) '$item'];
          final ys = _toDoubleList(p[1], c.span);
          final xs = [for (var i = 0; i < ys.length; i++) i.toDouble()];
          seriesList.add(QudsPlotSeries(
            xs: xs,
            ys: ys,
            labels: labels,
            name: (n['name'] as String?) ?? 'Radar ${seriesList.length + 1}',
            kind: 'radar',
            color: nextColor(n),
            strokeWidth: _optDouble(n['width'] ?? n['strokeWidth']) ?? 2.4,
            fillOpacity: _optDouble(n['opacity'] ?? n['fillOpacity']) ?? 0.28,
            marker: (n['marker'] as String?) ?? 'circle',
            markerSize: _optDouble(n['markerSize']) ?? 4.0,
          ));
          return chartObj;
        }),
        'hline': QudsNativeFunction('chart.hline', (p, n, c) {
          annotations.add(QudsPlotAnnotation(
            kind: 'hline',
            y: _toDouble(p[0], c.span),
            text: (n['text'] as String?) ?? (n['label'] as String?) ?? '',
            color: (n['color'] as String?) ?? '#F59E0B',
            dashed: (n['dashed'] as bool?) ?? true,
          ));
          return chartObj;
        }),
        'vline': QudsNativeFunction('chart.vline', (p, n, c) {
          annotations.add(QudsPlotAnnotation(
            kind: 'vline',
            x: _toDouble(p[0], c.span),
            text: (n['text'] as String?) ?? (n['label'] as String?) ?? '',
            color: (n['color'] as String?) ?? '#38BDF8',
            dashed: (n['dashed'] as bool?) ?? true,
          ));
          return chartObj;
        }),
        'callout': QudsNativeFunction('chart.callout', (p, n, c) {
          annotations.add(QudsPlotAnnotation(
            kind: 'callout',
            x: _toDouble(p[0], c.span),
            y: _toDouble(p[1], c.span),
            text: p.length > 2 ? '${p[2]}' : ((n['text'] as String?) ?? ''),
            color: (n['color'] as String?) ?? '#F43F5E',
            dashed: (n['dashed'] as bool?) ?? false,
          ));
          return chartObj;
        }),
        'render': QudsNativeFunction('chart.render', (p, n, c) {
          checkOutputQuota(c.span);
          final out = QudsPlot2DOutput(
            series: List.unmodifiable(seriesList),
            annotations: List.unmodifiable(annotations),
            interactiveInputs: List.unmodifiable(interactiveRegistry.values),
            animation: activeAnimation,
            title: title,
            subtitle: subtitle,
            xLabel: xLabel,
            yLabel: yLabel,
            showGrid: showGrid,
            showLegend: showLegend,
            style: style,
          );
          c.emitOutput(out);
          return out;
        }),
      });
      return chartObj;
    },
    signature:
        'chart(title: String?, subtitle: String?, theme: String = "auto", interactive: bool = true, animate: bool = false, animateMs: int = 1200, animateStyle: String = "reveal")',
    documentation:
        'Creates a fully customizable 2D chart builder supporting line, area, bar, scatter, bubble, step, pie/donut, radar, annotations, static/interactive modes, and draw-on animation.',
  );

  // 3D Surface plot: viz.surface3d(fn_or_grid, xMin: -3, xMax: 3, yMin: -3, yMax: 3, steps: 20)
  builder.function(
    'surface3d',
    (pos, named, ctx) async {
      checkOutputQuota(ctx.span);
      final source = pos[0];
      final xMin = _toDouble(named['xMin'] ?? -3.0, ctx.span);
      final xMax = _toDouble(named['xMax'] ?? 3.0, ctx.span);
      final yMin = _toDouble(named['yMin'] ?? -3.0, ctx.span);
      final yMax = _toDouble(named['yMax'] ?? 3.0, ctx.span);
      final colorMap = (named['colorMap'] as String?) ?? 'viridis';
      final wireframe = (named['wireframe'] as bool?) ?? true;
      final yaw = _toDouble(named['yaw'] ?? 0.68, ctx.span);
      final pitch = _toDouble(named['pitch'] ?? 0.54, ctx.span);
      final title = named['title'] as String?;

      final sampled = await _sampleSurface3D(
        source: source,
        xMin: xMin,
        xMax: xMax,
        yMin: yMin,
        yMax: yMax,
        steps: ((named['steps'] ?? 32) as num).toInt().clamp(2, 80),
        maxPrimitives: maxPrimitives,
        ctx: ctx,
      );

      final out = QudsSurface3DOutput(
        xs: sampled.$1,
        ys: sampled.$2,
        zs: sampled.$3,
        title: title,
        subtitle: named['subtitle'] as String?,
        xLabel: (named['xLabel'] as String?) ?? 'X',
        yLabel: (named['yLabel'] as String?) ?? 'Y',
        zLabel: (named['zLabel'] as String?) ?? 'Z',
        colorMap: colorMap,
        wireframe: wireframe,
        wireframeColor: named['wireframeColor'] as String?,
        wireframeWidth: _optDouble(named['wireframeWidth']) ?? 0.7,
        shading: (named['shading'] as String?) ?? 'lit',
        lighting: _optDouble(named['lighting']) ?? 0.75,
        opacity: _optDouble(named['opacity']) ?? 0.92,
        theme: (named['theme'] as String?) ?? 'auto',
        background: named['background'] as String?,
        axisColor: named['axisColor'] as String?,
        gridColor: named['gridColor'] as String?,
        textColor: named['textColor'] as String?,
        projection: (named['projection'] as String?) ?? 'perspective',
        yaw: yaw,
        pitch: pitch,
        zoom: _optDouble(named['zoom']) ?? 1.0,
        showAxes: (named['showAxes'] as bool?) ?? true,
        showColorBar: (named['showColorBar'] as bool?) ?? true,
        showFloorGrid: (named['showFloorGrid'] as bool?) ?? true,
        interactive: (named['interactive'] as bool?) ?? true,
        autoRotate: (named['autoRotate'] as bool?) ?? false,
        autoRotateSpeed: _optDouble(named['autoRotateSpeed']) ?? 0.45,
        animate: (named['animate'] as bool?) ?? false,
        animateMs: (named['animateMs'] as num?)?.toInt() ?? 1500,
        animateStyle: (named['animateStyle'] as String?) ?? 'rise',
        interactiveInputs: List.unmodifiable(interactiveRegistry.values),
        animation: activeAnimation,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'surface3d(fnOrGrid, xMin: double = -3.0, xMax: double = 3.0, yMin: double = -3.0, yMax: double = 3.0, steps: int = 18, title: String?, colorMap: String = "viridis", wireframe: bool = true, interactive: bool = true, autoRotate: bool = false, animate: bool = false)',
    documentation:
        'Emits a customizable 3D surface mesh z = f(x, y) supporting lighting, axes, color bar, static/interactive orbit, auto-rotate, draw-on animation, and SVG export.',
  );

  // Full customizable 3D chart builder: viz.chart3d(title: ..., theme: ..., interactive: ..., autoRotate: ..., animate: ...)
  builder.function(
    'chart3d',
    (pos, named, ctx) {
      var title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      var subtitle = named['subtitle'] as String?;
      var xLabel = (named['xLabel'] as String?) ?? 'X';
      var yLabel = (named['yLabel'] as String?) ?? 'Y';
      var zLabel = (named['zLabel'] as String?) ?? 'Z';
      var colorMap = (named['colorMap'] as String?) ?? 'viridis';
      var wireframe = (named['wireframe'] as bool?) ?? true;
      var wireframeColor = named['wireframeColor'] as String?;
      var wireframeWidth = _optDouble(named['wireframeWidth']) ?? 0.7;
      var shading = (named['shading'] as String?) ?? 'lit';
      var lighting = _optDouble(named['lighting']) ?? 0.75;
      var opacity = _optDouble(named['opacity']) ?? 0.92;
      var theme = (named['theme'] as String?) ?? 'auto';
      var background = named['background'] as String?;
      var axisColor = named['axisColor'] as String?;
      var gridColor = named['gridColor'] as String?;
      var textColor = named['textColor'] as String?;
      var projection = (named['projection'] as String?) ?? 'perspective';
      var yaw = _optDouble(named['yaw']) ?? 0.68;
      var pitch = _optDouble(named['pitch']) ?? 0.54;
      var zoom = _optDouble(named['zoom']) ?? 1.0;
      var showAxes = (named['showAxes'] as bool?) ?? true;
      var showColorBar = (named['showColorBar'] as bool?) ?? true;
      var showFloorGrid = (named['showFloorGrid'] as bool?) ?? true;
      var interactive = (named['interactive'] as bool?) ?? true;
      var autoRotate = (named['autoRotate'] as bool?) ?? false;
      var autoRotateSpeed = _optDouble(named['autoRotateSpeed']) ?? 0.45;
      var animate = (named['animate'] as bool?) ?? false;
      var animateMs = (named['animateMs'] as num?)?.toInt() ?? 1500;
      var animateStyle = (named['animateStyle'] as String?) ?? 'rise';

      var surfXs = <double>[];
      var surfYs = <double>[];
      var surfZs = <List<double>>[];
      final curves = <QudsCurve3D>[];
      final scatters = <QudsScatter3D>[];
      final bars = <QudsBar3D>[];
      var xLabels = <String>[];
      var yLabels = <String>[];

      late QudsNamespace chart3dObj;
      chart3dObj = QudsNamespace('QudsChart3D', {
        'style': QudsNativeFunction('chart3d.style', (p, n, c) {
          if (n.containsKey('title')) title = n['title'] as String?;
          if (n.containsKey('subtitle')) subtitle = n['subtitle'] as String?;
          if (n.containsKey('colorMap')) colorMap = '${n['colorMap']}';
          if (n.containsKey('wireframe')) wireframe = n['wireframe'] as bool;
          if (n.containsKey('wireframeColor')) {
            wireframeColor = n['wireframeColor'] as String?;
          }
          if (n.containsKey('wireframeWidth')) {
            wireframeWidth = _toDouble(n['wireframeWidth'], c.span);
          }
          if (n.containsKey('shading')) shading = '${n['shading']}';
          if (n.containsKey('lighting')) {
            lighting = _toDouble(n['lighting'], c.span);
          }
          if (n.containsKey('opacity')) {
            opacity = _toDouble(n['opacity'], c.span);
          }
          if (n.containsKey('theme')) theme = '${n['theme']}';
          if (n.containsKey('background')) {
            background = n['background'] as String?;
          }
          if (n.containsKey('axisColor')) axisColor = n['axisColor'] as String?;
          if (n.containsKey('gridColor')) gridColor = n['gridColor'] as String?;
          if (n.containsKey('textColor')) textColor = n['textColor'] as String?;
          if (n.containsKey('projection')) projection = '${n['projection']}';
          if (n.containsKey('showAxes')) showAxes = n['showAxes'] as bool;
          if (n.containsKey('showColorBar')) {
            showColorBar = n['showColorBar'] as bool;
          }
          if (n.containsKey('showFloorGrid')) {
            showFloorGrid = n['showFloorGrid'] as bool;
          }
          if (n.containsKey('interactive')) {
            interactive = n['interactive'] as bool;
          }
          if (n.containsKey('autoRotate')) autoRotate = n['autoRotate'] as bool;
          if (n.containsKey('autoRotateSpeed')) {
            autoRotateSpeed = _toDouble(n['autoRotateSpeed'], c.span);
          }
          if (n.containsKey('animate')) animate = n['animate'] as bool;
          if (n.containsKey('animateMs')) {
            animateMs = (n['animateMs'] as num).toInt();
          }
          if (n.containsKey('animateStyle')) {
            animateStyle = '${n['animateStyle']}';
          }
          return chart3dObj;
        }),
        'camera': QudsNativeFunction('chart3d.camera', (p, n, c) {
          if (n.containsKey('yaw')) yaw = _toDouble(n['yaw'], c.span);
          if (n.containsKey('pitch')) pitch = _toDouble(n['pitch'], c.span);
          if (n.containsKey('zoom')) zoom = _toDouble(n['zoom'], c.span);
          if (n.containsKey('projection')) projection = '${n['projection']}';
          return chart3dObj;
        }),
        'axes': QudsNativeFunction('chart3d.axes', (p, n, c) {
          if (n.containsKey('xLabel')) xLabel = '${n['xLabel']}';
          if (n.containsKey('yLabel')) yLabel = '${n['yLabel']}';
          if (n.containsKey('zLabel')) zLabel = '${n['zLabel']}';
          if (n.containsKey('showAxes')) showAxes = n['showAxes'] as bool;
          if (n.containsKey('showFloorGrid')) {
            showFloorGrid = n['showFloorGrid'] as bool;
          }
          if (n.containsKey('showColorBar')) {
            showColorBar = n['showColorBar'] as bool;
          }
          return chart3dObj;
        }),
        'surface': QudsNativeFunction('chart3d.surface', (p, n, c) async {
          final sampled = await _sampleSurface3D(
            source: p[0],
            xMin: _toDouble(n['xMin'] ?? -3.0, c.span),
            xMax: _toDouble(n['xMax'] ?? 3.0, c.span),
            yMin: _toDouble(n['yMin'] ?? -3.0, c.span),
            yMax: _toDouble(n['yMax'] ?? 3.0, c.span),
            steps: ((n['steps'] ?? 32) as num).toInt().clamp(2, 80),
            maxPrimitives: maxPrimitives,
            ctx: c,
          );
          surfXs = sampled.$1;
          surfYs = sampled.$2;
          surfZs = sampled.$3;
          if (n.containsKey('colorMap')) colorMap = '${n['colorMap']}';
          if (n.containsKey('wireframe')) wireframe = n['wireframe'] as bool;
          return chart3dObj;
        }),
        'curve': QudsNativeFunction('chart3d.curve', (p, n, c) {
          curves.add(QudsCurve3D(
            xs: _toDoubleList(p[0], c.span),
            ys: _toDoubleList(p[1], c.span),
            zs: _toDoubleList(p[2], c.span),
            name: (n['name'] as String?) ?? 'Curve ${curves.length + 1}',
            color: (n['color'] as String?) ?? '#38BDF8',
            gradientColor: n['gradientColor'] as String?,
            strokeWidth: _optDouble(n['width'] ?? n['strokeWidth']) ?? 2.6,
            glow: (n['glow'] as bool?) ?? true,
          ));
          return chart3dObj;
        }),
        'scatter': QudsNativeFunction('chart3d.scatter', (p, n, c) {
          final sizes = n['sizes'] is Iterable
              ? _toDoubleList(n['sizes'], c.span)
              : const <double>[];
          scatters.add(QudsScatter3D(
            xs: _toDoubleList(p[0], c.span),
            ys: _toDoubleList(p[1], c.span),
            zs: _toDoubleList(p[2], c.span),
            name: (n['name'] as String?) ?? 'Scatter ${scatters.length + 1}',
            color: (n['color'] as String?) ?? '#F59E0B',
            size: _optDouble(n['size']) ?? 5.5,
            sizes: sizes,
            dropLines: (n['dropLines'] as bool?) ?? false,
            colorByZ: (n['colorByZ'] as bool?) ?? true,
          ));
          return chart3dObj;
        }),
        'bars': QudsNativeFunction('chart3d.bars', (p, n, c) {
          final grid = p[0];
          if (n['xLabels'] is Iterable) {
            xLabels = [for (final v in (n['xLabels'] as Iterable)) '$v'];
          }
          if (n['yLabels'] is Iterable) {
            yLabels = [for (final v in (n['yLabels'] as Iterable)) '$v'];
          }
          if (n.containsKey('colorMap')) colorMap = '${n['colorMap']}';
          if (grid is Iterable) {
            var r = 0;
            for (final row in grid) {
              if (row is Iterable) {
                var col = 0;
                for (final val in row) {
                  bars.add(QudsBar3D(
                    x: col.toDouble(),
                    y: r.toDouble(),
                    value: _toDouble(val, c.span),
                  ));
                  col++;
                }
              }
              r++;
            }
          }
          return chart3dObj;
        }),
        'bar': QudsNativeFunction('chart3d.bar', (p, n, c) {
          bars.add(QudsBar3D(
            x: _toDouble(p[0], c.span),
            y: _toDouble(p[1], c.span),
            value: _toDouble(p[2], c.span),
            color: n['color'] as String?,
            label: (n['label'] as String?) ?? '',
          ));
          return chart3dObj;
        }),
        'render': QudsNativeFunction('chart3d.render', (p, n, c) {
          checkOutputQuota(c.span);
          final out = QudsSurface3DOutput(
            xs: surfXs,
            ys: surfYs,
            zs: surfZs,
            title: title,
            subtitle: subtitle,
            xLabel: xLabel,
            yLabel: yLabel,
            zLabel: zLabel,
            colorMap: colorMap,
            wireframe: wireframe,
            wireframeColor: wireframeColor,
            wireframeWidth: wireframeWidth,
            shading: shading,
            lighting: lighting,
            opacity: opacity,
            theme: theme,
            background: background,
            axisColor: axisColor,
            gridColor: gridColor,
            textColor: textColor,
            projection: projection,
            yaw: yaw,
            pitch: pitch,
            zoom: zoom,
            showAxes: showAxes,
            showColorBar: showColorBar,
            showFloorGrid: showFloorGrid,
            interactive: interactive,
            autoRotate: autoRotate,
            autoRotateSpeed: autoRotateSpeed,
            animate: animate,
            animateMs: animateMs,
            animateStyle: animateStyle,
            curves: List.unmodifiable(curves),
            scatters: List.unmodifiable(scatters),
            bars: List.unmodifiable(bars),
            xLabels: List.unmodifiable(xLabels),
            yLabels: List.unmodifiable(yLabels),
            interactiveInputs: List.unmodifiable(interactiveRegistry.values),
            animation: activeAnimation,
          );
          c.emitOutput(out);
          return out;
        }),
      });
      return chart3dObj;
    },
    signature:
        'chart3d(title: String?, subtitle: String?, theme: String = "auto", colorMap: String = "viridis", interactive: bool = true, autoRotate: bool = false, animate: bool = false)',
    documentation:
        'Creates a fully customizable 3D chart builder supporting lit surfaces, 3D parametric curves, 3D scatter clouds, 3D bar prisms, axes, color bar, static/interactive orbit, auto-rotate, and draw-on animation.',
  );

  // 2D Vector / Slope Field: viz.vectorField(fn, xMin: -4, xMax: 4, yMin: -4, yMax: 4, steps: 11)
  builder.function(
    'vectorField',
    (pos, named, ctx) async {
      checkOutputQuota(ctx.span);
      final fn = pos[0];
      if (fn is! QudsCallable) {
        throw QudsRuntimeException(
          'viz.vectorField expects a callable (x, y) -> [vx, vy].',
          ctx.span,
        );
      }
      final xMin = _toDouble(named['xMin'] ?? -4.0, ctx.span);
      final xMax = _toDouble(named['xMax'] ?? 4.0, ctx.span);
      final yMin = _toDouble(named['yMin'] ?? -4.0, ctx.span);
      final yMax = _toDouble(named['yMax'] ?? 4.0, ctx.span);
      final steps = ((named['steps'] ?? 11) as num).toInt().clamp(2, 40);
      if (maxPrimitives != null && (steps + 1) * (steps + 1) > maxPrimitives) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.primitiveLimit,
          'Vector field arrow count exceeded maximum primitive limit ($maxPrimitives).',
          ctx.span,
        );
      }
      final arrows = <QudsVectorFieldArrow>[];
      for (var j = 0; j <= steps; j++) {
        final y = yMin + (yMax - yMin) * (j / steps);
        for (var i = 0; i <= steps; i++) {
          final x = xMin + (xMax - xMin) * (i / steps);
          final res = await ctx.invokeCallable(fn, [x, y], {}, ctx.span);
          final vec = _extractPoint(res, ctx.span);
          arrows.add(QudsVectorFieldArrow(x: x, y: y, vx: vec.$1, vy: vec.$2));
        }
      }
      final out = QudsVectorFieldOutput(
        arrows: arrows,
        bounds: QudsGeoBounds(minX: xMin, maxX: xMax, minY: yMin, maxY: yMax),
        title: named['title'] as String?,
        color: (named['color'] as String?) ?? '#38BDF8',
        interactiveInputs: List.unmodifiable(interactiveRegistry.values),
        animation: activeAnimation,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'vectorField(fn, xMin: double = -4.0, xMax: double = 4.0, yMin: double = -4.0, yMax: double = 4.0, steps: int = 11, title: String?)',
    documentation:
        'Evaluates a 2D vector/slope field (x, y) -> [vx, vy] and emits an interactive vector field.',
  );

  // Interactive Graph / Network builder: viz.graph(title: ..., directed: false)
  builder.function(
    'graph',
    (pos, named, ctx) {
      final title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : null);
      final directed = (named['directed'] as bool?) ?? false;
      final nodes = <QudsGraphNode>[];
      final edges = <QudsGraphEdge>[];

      late QudsNamespace graphObj;
      graphObj = QudsNamespace('QudsGraph', {
        'node': QudsNativeFunction('graph.node', (p, n, c) {
          final id = '${p[0]}';
          final x = p.length > 1 ? _toDouble(p[1], c.span) : 0.0;
          final y = p.length > 2 ? _toDouble(p[2], c.span) : 0.0;
          nodes.removeWhere((existing) => existing.id == id);
          nodes.add(QudsGraphNode(
            id: id,
            x: x,
            y: y,
            label: (n['label'] as String?) ?? id,
            color: (n['color'] as String?) ?? '#2563EB',
            highlighted: (n['highlighted'] as bool?) ?? false,
          ));
          return graphObj;
        }),
        'circleLayout': QudsNativeFunction('graph.circleLayout', (p, n, c) {
          final ids = [for (final item in (p[0] as Iterable)) '$item'];
          final radius = _toDouble(n['radius'] ?? 4.0, c.span);
          final color = (n['color'] as String?) ?? '#2563EB';
          final count = ids.length;
          for (var i = 0; i < count; i++) {
            final angle = (2 * math.pi * i) / math.max(count, 1) - math.pi / 2;
            final id = ids[i];
            nodes.removeWhere((existing) => existing.id == id);
            nodes.add(QudsGraphNode(
              id: id,
              x: radius * math.cos(angle),
              y: radius * math.sin(angle),
              label: id,
              color: color,
            ));
          }
          return graphObj;
        }),
        'edge': QudsNativeFunction('graph.edge', (p, n, c) {
          final from = '${p[0]}';
          final to = '${p[1]}';
          final weight = n['weight'] != null
              ? _toDouble(n['weight'], c.span)
              : (p.length > 2 ? _toDouble(p[2], c.span) : null);
          edges.add(QudsGraphEdge(
            from: from,
            to: to,
            weight: weight,
            directed: (n['directed'] as bool?) ?? directed,
            color: (n['color'] as String?) ?? '#64748B',
            highlighted: (n['highlighted'] as bool?) ?? false,
          ));
          return graphObj;
        }),
        'highlightPath': QudsNativeFunction('graph.highlightPath', (p, n, c) {
          final path = [for (final item in (p[0] as Iterable)) '$item'];
          final pathSet = path.toSet();
          for (var i = 0; i < nodes.length; i++) {
            if (pathSet.contains(nodes[i].id)) {
              final cur = nodes[i];
              nodes[i] = QudsGraphNode(
                id: cur.id,
                x: cur.x,
                y: cur.y,
                label: cur.label,
                color: cur.color,
                highlighted: true,
              );
            }
          }
          final edgePairs = <(String, String)>{};
          for (var i = 0; i + 1 < path.length; i++) {
            edgePairs.add((path[i], path[i + 1]));
            if (!directed) edgePairs.add((path[i + 1], path[i]));
          }
          for (var i = 0; i < edges.length; i++) {
            final cur = edges[i];
            if (edgePairs.contains((cur.from, cur.to))) {
              edges[i] = QudsGraphEdge(
                from: cur.from,
                to: cur.to,
                weight: cur.weight,
                directed: cur.directed,
                color: cur.color,
                highlighted: true,
              );
            }
          }
          return graphObj;
        }),
        'render': QudsNativeFunction('graph.render', (p, n, c) {
          checkOutputQuota(c.span);
          final out = QudsGraphOutput(
            nodes: List.unmodifiable(nodes),
            edges: List.unmodifiable(edges),
            directed: directed,
            title: title,
            interactiveInputs: List.unmodifiable(interactiveRegistry.values),
            animation: activeAnimation,
          );
          c.emitOutput(out);
          return out;
        }),
      });
      return graphObj;
    },
    signature: 'graph(title: String?, directed: bool = false)',
    documentation:
        'Creates an interactive graph/network builder with circleLayout, node, edge, highlightPath, and render.',
  );

  // Micro-App Form output card: viz.form(entries, title: ..., summary: ...)
  builder.function(
    'form',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final entries = <String, Object?>{};
      if (pos.isNotEmpty) {
        final raw = pos[0];
        if (raw is Map) {
          for (final e in raw.entries) {
            entries['${e.key}'] = e.value;
          }
        } else if (raw is Iterable) {
          for (final item in raw) {
            if (item is List && item.length >= 2) {
              entries['${item[0]}'] = item[1];
            } else if (item is QudsRecord && item.positional.length >= 2) {
              entries['${item.positional[0]}'] = item.positional[1];
            }
          }
        }
      }
      final out = QudsFormOutput(
        entries: entries,
        title: named['title'] as String?,
        summary: named['summary'] as String?,
        interactiveInputs: List.unmodifiable(interactiveRegistry.values),
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'form(entries: Map<String, Object?>, title: String?, summary: String?)',
    documentation:
        'Emits an interactive Micro-App form card displaying declared controls and live computed results.',
  );

  // Structured table: viz.table(["x", "y"], [[1, 2], [3, 4]], title: ...)
  builder.function(
    'table',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final cols = [for (final c in (pos[0] as Iterable)) '$c'];
      final rows = [
        for (final r in (pos[1] as Iterable)) (r as Iterable).toList()
      ];
      final out = QudsTableOutput(
        columns: cols,
        rows: rows,
        title: named['title'] as String?,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'table(columns: List<String>, rows: List<List<Object?>>, title: String?)',
    documentation: 'Emits a structured tabular data view.',
  );

  // Numeric matrix display: viz.matrix([[1.0, 2.0], [3.0, 4.0]], title: ...)
  builder.function(
    'matrix',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final raw = pos[0] as Iterable;
      final values = [
        for (final row in raw) _toDoubleList(row, ctx.span),
      ];
      final out = QudsMatrixOutput(values, title: named['title'] as String?);
      ctx.emitOutput(out);
      return out;
    },
    signature: 'matrix(values: List<List<num>>, title: String?)',
    documentation: 'Emits a structured 2D numeric matrix view.',
  );

  // LaTeX & Markdown outputs
  builder.function(
    'latex',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final out = QudsTextOutput('${pos[0]}',
          format: 'latex', title: named['title'] as String?);
      ctx.emitOutput(out);
      return out;
    },
    signature: 'latex(expression: String, title: String?)',
    documentation: 'Emits a LaTeX math block.',
  );

  builder.function(
    'markdown',
    (pos, named, ctx) {
      checkOutputQuota(ctx.span);
      final out = QudsTextOutput('${pos[0]}',
          format: 'markdown', title: named['title'] as String?);
      ctx.emitOutput(out);
      return out;
    },
    signature: 'markdown(content: String, title: String?)',
    documentation: 'Emits a formatted Markdown block.',
  );

  // -------------------------------------------------------------------------
  // Multi-Screen Native App Router & Declarative Screen Builder (`viz.app`)
  // -------------------------------------------------------------------------

  Map<String, Object?>? readUiEvent(QudsCallContext ctx) {
    final raw = ctx.interactiveInputs['__quds_ui_event'];
    if (raw is Map) return raw.cast<String, Object?>();
    return null;
  }

  void syncNavFromEvent(QudsCallContext ctx, String defaultRoute) {
    simState.putIfAbsent('__nav_route', () => defaultRoute);
    simState.putIfAbsent('__nav_param', () => '');
    simState.putIfAbsent('__nav_stack', () => <List<String>>[]);

    final evt = readUiEvent(ctx);
    if (evt == null) return;
    final seq = (evt['seq'] as num?)?.toInt() ?? 0;
    final lastNavSeq = (simState['__nav_last_seq'] as num?)?.toInt() ?? 0;
    if (seq <= lastNavSeq) return;
    simState['__nav_last_seq'] = seq;

    final stack = (simState['__nav_stack'] as List).cast<List<String>>();
    final isBack = evt['isBack'] == true;
    final isTab = evt['isTab'] == true;
    final navTo = evt['navTo'] as String?;
    final navParam = (evt['navParam'] ?? '').toString();

    if (isBack) {
      if (stack.isNotEmpty) {
        final prev = stack.removeLast();
        simState['__nav_route'] = prev[0];
        simState['__nav_param'] = prev[1];
      }
      return;
    }

    if (navTo != null && navTo.isNotEmpty) {
      final curRoute = (simState['__nav_route'] as String?) ?? defaultRoute;
      final curParam = (simState['__nav_param'] as String?) ?? '';
      if (isTab) {
        stack.clear();
        simState['__nav_route'] = navTo;
        simState['__nav_param'] = navParam;
      } else if (navTo != curRoute || navParam != curParam) {
        stack.add([curRoute, curParam]);
        simState['__nav_route'] = navTo;
        simState['__nav_param'] = navParam;
      }
    }
  }

  builder.function(
    'route',
    (pos, named, ctx) {
      final defaultRoute = pos.isNotEmpty
          ? '${pos[0]}'
          : (named['initial']?.toString() ?? 'home');
      syncNavFromEvent(ctx, defaultRoute);
      return (simState['__nav_route'] as String?) ?? defaultRoute;
    },
    signature: 'route(initial: String = "home") -> String',
    documentation:
        'Returns the active multi-screen application route ID, processing any pending tab/navigation/back event automatically.',
  );

  builder.function(
    'routeParam',
    (pos, named, ctx) {
      syncNavFromEvent(ctx, 'home');
      return (simState['__nav_param'] as String?) ?? '';
    },
    signature: 'routeParam() -> String',
    documentation:
        'Returns the optional string parameter passed to the current screen route.',
  );

  builder.function(
    'canBack',
    (pos, named, ctx) {
      syncNavFromEvent(ctx, 'home');
      final stack = simState['__nav_stack'];
      return stack is List && stack.isNotEmpty;
    },
    signature: 'canBack() -> bool',
    documentation:
        'Returns true if the multi-screen navigation back stack is non-empty.',
  );

  builder.function(
    'navigate',
    (pos, named, ctx) {
      final target = pos.isNotEmpty ? '${pos[0]}' : 'home';
      final param =
          (named['param'] ?? (pos.length > 1 ? pos[1] : '')).toString();
      final replace = (named['replace'] as bool?) ?? false;
      final clearStack = (named['clearStack'] as bool?) ?? false;
      simState.putIfAbsent('__nav_stack', () => <List<String>>[]);
      final stack = (simState['__nav_stack'] as List).cast<List<String>>();
      final curRoute = (simState['__nav_route'] as String?) ?? 'home';
      final curParam = (simState['__nav_param'] as String?) ?? '';
      if (clearStack) {
        stack.clear();
      } else if (!replace && (curRoute != target || curParam != param)) {
        stack.add([curRoute, curParam]);
      }
      simState['__nav_route'] = target;
      simState['__nav_param'] = param;
      return target;
    },
    signature:
        'navigate(route: String, param: String = "", replace: bool = false, clearStack: bool = false) -> String',
    documentation:
        'Programmatically transitions the standalone multi-screen app to another screen.',
  );

  builder.function(
    'pop',
    (pos, named, ctx) {
      final stack = simState['__nav_stack'];
      if (stack is List && stack.isNotEmpty) {
        final prev = (stack.removeLast() as List).cast<String>();
        simState['__nav_route'] = prev[0];
        simState['__nav_param'] = prev[1];
        return prev[0];
      }
      return (simState['__nav_route'] as String?) ?? 'home';
    },
    signature: 'pop() -> String',
    documentation: 'Pops the current screen back to the previous route.',
  );

  builder.function(
    'event',
    (pos, named, ctx) {
      final evt = readUiEvent(ctx);
      return QudsNamespace('UiEvent', {
        'id': evt?['id']?.toString() ?? '',
        'action': evt?['action']?.toString() ?? '',
        'value': evt?['value'],
        'seq': (evt?['seq'] as num?)?.toInt() ?? 0,
      });
    },
    signature: 'event() -> UiEvent {id, action, value, seq}',
    documentation:
        'Reads the latest UI button, chip, input, toggle, or card interaction event.',
  );

  Map<String, Object?> normalizeMap(Object? raw) {
    if (raw is Map) {
      return {
        for (final e in raw.entries) '${e.key}': e.value,
      };
    }
    return const {};
  }

  builder.function(
    'app',
    (pos, named, ctx) {
      final title =
          (named['title'] as String?) ?? (pos.isNotEmpty ? '${pos[0]}' : 'App');
      final route = (named['route'] as String?) ??
          (simState['__nav_route'] as String?) ??
          'home';
      final routeParam = (named['routeParam'] as String?) ??
          (simState['__nav_param'] as String?) ??
          '';
      final accent = (named['accent'] as String?) ?? '#38BDF8';
      final stack = simState['__nav_stack'];
      final canBack =
          (named['canBack'] as bool?) ?? (stack is List && stack.isNotEmpty);
      final tabs = <Map<String, Object?>>[
        if (named['tabs'] is Iterable)
          for (final t in (named['tabs'] as Iterable)) normalizeMap(t),
      ];
      final blocks = <Map<String, Object?>>[];

      late QudsNamespace appObj;
      appObj = QudsNamespace('QudsAppScreen', {
        'hero': QudsNativeFunction('app.hero', (p, n, c) {
          blocks.add({
            'type': 'hero',
            'title': p.isNotEmpty ? '${p[0]}' : (n['title']?.toString() ?? ''),
            'subtitle':
                p.length > 1 ? '${p[1]}' : (n['subtitle']?.toString() ?? ''),
            if (n['badge'] != null) 'badge': '${n['badge']}',
            'color': (n['color'] as String?) ?? accent,
            if (n['actionId'] != null) 'actionId': '${n['actionId']}',
            if (n['actionLabel'] != null) 'actionLabel': '${n['actionLabel']}',
            if (n['navTo'] != null) 'navTo': '${n['navTo']}',
            if (n['navParam'] != null) 'navParam': '${n['navParam']}',
            if (n['imageAsset'] != null || n['imagePath'] != null)
              'imageAsset': '${n['imageAsset'] ?? n['imagePath']}',
          });
          return appObj;
        }),
        'stats': QudsNativeFunction('app.stats', (p, n, c) {
          final items = <Map<String, Object?>>[
            if (p.isNotEmpty && p[0] is Iterable)
              for (final item in (p[0] as Iterable)) normalizeMap(item),
          ];
          blocks.add({'type': 'stats', 'items': items});
          return appObj;
        }),
        'section': QudsNativeFunction('app.section', (p, n, c) {
          blocks.add({
            'type': 'section',
            'title': p.isNotEmpty ? '${p[0]}' : (n['title']?.toString() ?? ''),
            if (n['subtitle'] != null) 'subtitle': '${n['subtitle']}',
          });
          return appObj;
        }),
        'card': QudsNativeFunction('app.card', (p, n, c) {
          blocks.add({
            'type': 'card',
            'id': p.isNotEmpty ? '${p[0]}' : (n['id']?.toString() ?? ''),
            'title': p.length > 1 ? '${p[1]}' : (n['title']?.toString() ?? ''),
            if (n['subtitle'] != null) 'subtitle': '${n['subtitle']}',
            if (n['trailing'] != null) 'trailing': '${n['trailing']}',
            if (n['badge'] != null) 'badge': '${n['badge']}',
            if (n['icon'] != null) 'icon': '${n['icon']}',
            'color': (n['color'] as String?) ?? accent,
            if (n['imageAsset'] != null || n['imagePath'] != null)
              'imageAsset': '${n['imageAsset'] ?? n['imagePath']}',
            if (n['actionId'] != null) 'actionId': '${n['actionId']}',
            if (n['actionLabel'] != null) 'actionLabel': '${n['actionLabel']}',
            if (n['navTo'] != null) 'navTo': '${n['navTo']}',
            if (n['navParam'] != null) 'navParam': '${n['navParam']}',
          });
          return appObj;
        }),
        'button': QudsNativeFunction('app.button', (p, n, c) {
          final resolvedLabel = p.length > 1
              ? '${p[1]}'
              : ((n['label'] ?? n['text'] ?? n['title'])?.toString() ?? '');
          final explicitStyle = n['style'] as String?;
          final primaryFlag = n['primary'] as bool?;
          final resolvedStyle =
              explicitStyle ?? (primaryFlag == false ? 'tonal' : 'primary');
          blocks.add({
            'type': 'button',
            'id': p.isNotEmpty ? '${p[0]}' : (n['id']?.toString() ?? ''),
            'label': resolvedLabel,
            'style': resolvedStyle,
            if (n['color'] != null) 'color': '${n['color']}',
            if (n['icon'] != null) 'icon': '${n['icon']}',
            if (n['navTo'] != null) 'navTo': '${n['navTo']}',
            if (n['navParam'] != null) 'navParam': '${n['navParam']}',
          });
          return appObj;
        }),
        'rowButtons': QudsNativeFunction('app.rowButtons', (p, n, c) {
          final items = <Map<String, Object?>>[
            if (p.isNotEmpty && p[0] is Iterable)
              for (final item in (p[0] as Iterable))
                () {
                  final m = normalizeMap(item);
                  final lbl = m['label'] ?? m['text'] ?? m['title'];
                  if (lbl != null && m['label'] == null) {
                    m['label'] = '$lbl';
                  }
                  if (m['style'] == null && m['primary'] is bool) {
                    m['style'] = (m['primary'] as bool) ? 'primary' : 'tonal';
                  }
                  return m;
                }(),
          ];
          blocks.add({'type': 'rowButtons', 'items': items});
          return appObj;
        }),
        'chips': QudsNativeFunction('app.chips', (p, n, c) {
          final options = <String>[
            if (p.length > 1 && p[1] is Iterable)
              for (final o in (p[1] as Iterable)) '$o',
          ];
          blocks.add({
            'type': 'chips',
            'id': p.isNotEmpty ? '${p[0]}' : (n['id']?.toString() ?? ''),
            'options': options,
            'selected': (n['selected'] ?? '').toString(),
          });
          return appObj;
        }),
        'input': QudsNativeFunction('app.input', (p, n, c) {
          blocks.add({
            'type': 'input',
            'id': p.isNotEmpty ? '${p[0]}' : (n['id']?.toString() ?? ''),
            'label': p.length > 1 ? '${p[1]}' : (n['label']?.toString() ?? ''),
            'value': (n['value'] ?? '').toString(),
            if (n['placeholder'] != null) 'placeholder': '${n['placeholder']}',
          });
          return appObj;
        }),
        'toggle': QudsNativeFunction('app.toggle', (p, n, c) {
          blocks.add({
            'type': 'toggle',
            'id': p.isNotEmpty ? '${p[0]}' : (n['id']?.toString() ?? ''),
            'label': p.length > 1 ? '${p[1]}' : (n['label']?.toString() ?? ''),
            'value': (n['value'] as bool?) ?? false,
            if (n['subtitle'] != null) 'subtitle': '${n['subtitle']}',
          });
          return appObj;
        }),
        'progress': QudsNativeFunction('app.progress', (p, n, c) {
          blocks.add({
            'type': 'progress',
            'label': p.isNotEmpty ? '${p[0]}' : (n['label']?.toString() ?? ''),
            'value': ((p.length > 1 ? p[1] : n['value']) as num?)
                    ?.toDouble()
                    .clamp(0.0, 1.0) ??
                0.0,
            if (n['trailing'] != null) 'trailing': '${n['trailing']}',
            'color': (n['color'] as String?) ?? accent,
          });
          return appObj;
        }),
        'alert': QudsNativeFunction('app.alert', (p, n, c) {
          blocks.add({
            'type': 'alert',
            'text': p.isNotEmpty ? '${p[0]}' : (n['text']?.toString() ?? ''),
            'tone': (n['tone'] as String?) ?? 'info',
          });
          return appObj;
        }),
        'divider': QudsNativeFunction('app.divider', (p, n, c) {
          blocks.add({'type': 'divider'});
          return appObj;
        }),
        'render': QudsNativeFunction('app.render', (p, n, c) {
          checkOutputQuota(c.span);
          final out = QudsAppOutput(
            title: title,
            route: route,
            routeParam: routeParam,
            accentColor: accent,
            canBack: canBack,
            tabs: List.unmodifiable(tabs),
            blocks: List.unmodifiable(blocks),
          );
          c.emitOutput(out);
          return out;
        }),
      });
      return appObj;
    },
    signature:
        'app(title: String, route: String?, accent: String = "#38BDF8", tabs: List<Map>?, canBack: bool?) -> QudsAppScreen',
    documentation:
        'Creates a declarative multi-screen standalone application view rendered natively with tabs, cards, inputs, toggles, buttons, and navigation.',
  );

  return builder.build();
}

(double, double) _extractPoint(Object? value, SourceSpan span) {
  if (value is QudsInstance) {
    final x = value.fields['x'];
    final y = value.fields['y'];
    if (x is num && y is num) return (x.toDouble(), y.toDouble());
  }
  if (value is QudsNamespace) {
    final x = value.members['x'];
    final y = value.members['y'];
    if (x is num && y is num) return (x.toDouble(), y.toDouble());
  }
  if (value is QudsRecord && value.positional.length >= 2) {
    return (
      _toDouble(value.positional[0], span),
      _toDouble(value.positional[1], span)
    );
  }
  if (value is List && value.length >= 2) {
    return (_toDouble(value[0], span), _toDouble(value[1], span));
  }
  if (value is Map && value.containsKey('x') && value.containsKey('y')) {
    return (_toDouble(value['x'], span), _toDouble(value['y'], span));
  }
  throw QudsRuntimeException(
    'Expected a 2D point (Vec2, viz.point, [x, y], or (x, y)), got `${qudsTypeName(value)}`.',
    span,
  );
}

double _toDouble(Object? v, SourceSpan span) {
  if (v is num) return v.toDouble();
  throw QudsRuntimeException(
      'Expected numeric value, got `${qudsTypeName(v)}`.', span);
}

List<double> _toDoubleList(Object? v, SourceSpan span) {
  if (v is! Iterable) {
    throw QudsRuntimeException(
        'Expected numeric list, got `${qudsTypeName(v)}`.', span);
  }
  return [for (final item in v) _toDouble(item, span)];
}

QudsGeoBounds _computeBounds(List<QudsGeoPrimitive> primitives) {
  var minX = double.infinity;
  var maxX = double.negativeInfinity;
  var minY = double.infinity;
  var maxY = double.negativeInfinity;

  void include(double x, double y) {
    if (!x.isFinite || !y.isFinite) return;
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }

  for (final p in primitives) {
    switch (p) {
      case QudsGeoPoint():
        include(p.x, p.y);
      case QudsGeoSegment():
        include(p.x1, p.y1);
        include(p.x2, p.y2);
      case QudsGeoLine():
        include(p.x1, p.y1);
        include(p.x2, p.y2);
      case QudsGeoVector():
        include(p.x1, p.y1);
        include(p.x2, p.y2);
      case QudsGeoCircle():
        include(p.cx - p.radius, p.cy - p.radius);
        include(p.cx + p.radius, p.cy + p.radius);
      case QudsGeoRect():
        include(p.x - p.width / 2, p.y - p.height / 2);
        include(p.x + p.width / 2, p.y + p.height / 2);
      case QudsGeoSprite():
        include(p.x - p.width / 2, p.y - p.height / 2);
        include(p.x + p.width / 2, p.y + p.height / 2);
      case QudsGeoArc():
        include(p.cx - p.radius, p.cy - p.radius);
        include(p.cx + p.radius, p.cy + p.radius);
      case QudsGeoPolygon():
        for (final pt in p.points) {
          include(pt.$1, pt.$2);
        }
      case QudsGeoCurve():
        for (final pt in p.points) {
          include(pt.$1, pt.$2);
        }
      case QudsGeoAngle():
        include(p.ax, p.ay);
        include(p.vx, p.vy);
        include(p.bx, p.by);
      case QudsGeoLabel():
        include(p.x, p.y);
    }
  }

  if (!minX.isFinite) {
    return const QudsGeoBounds(minX: -5, maxX: 5, minY: -5, maxY: 5);
  }
  final dx = math.max((maxX - minX) * 0.15, 0.5);
  final dy = math.max((maxY - minY) * 0.15, 0.5);
  return QudsGeoBounds(
    minX: minX - dx,
    maxX: maxX + dx,
    minY: minY - dy,
    maxY: maxY + dy,
  );
}

const Map<String, List<String>> _namedPalettes = {
  'rainbow': [
    '#FF2A6D',
    '#FF8C00',
    '#FFD60A',
    '#10B981',
    '#00E5FF',
    '#6366F1',
    '#D946EF',
  ],
  'butterfly': [
    '#FF007F',
    '#FF6B35',
    '#FFD166',
    '#06D6A0',
    '#118AB2',
    '#8338EC',
    '#FF4D94',
  ],
  'sunset': ['#FF006E', '#FB5607', '#FFBE0B', '#F43F5E', '#8338EC'],
  'ocean': ['#0EA5E9', '#06B6D4', '#10B981', '#3B82F6', '#6366F1'],
  'aurora': ['#22D3EE', '#34D399', '#A855F7', '#EC4899', '#38BDF8'],
  'neon': ['#00F5D4', '#00BBF9', '#9B5DE5', '#F15BB5', '#FEE440'],
  'fire': ['#7F1D1D', '#EF4444', '#F97316', '#FACC15', '#FEF08A'],
  'viridis': ['#440154', '#3B528B', '#21918C', '#5EC962', '#FDE725'],
  'plasma': ['#0D0887', '#7E03A8', '#CC4778', '#F89540', '#F0F921'],
};

String _hslToHex(double hDeg, double s, double l) {
  final h = ((hDeg % 360.0) + 360.0) % 360.0;
  final sat = s.clamp(0.0, 1.0);
  final lit = l.clamp(0.0, 1.0);
  final c = (1.0 - (2.0 * lit - 1.0).abs()) * sat;
  final x = c * (1.0 - ((h / 60.0) % 2.0 - 1.0).abs());
  final m = lit - c / 2.0;
  double r = 0, g = 0, b = 0;
  if (h < 60) {
    r = c;
    g = x;
  } else if (h < 120) {
    r = x;
    g = c;
  } else if (h < 180) {
    g = c;
    b = x;
  } else if (h < 240) {
    g = x;
    b = c;
  } else if (h < 300) {
    r = x;
    b = c;
  } else {
    r = c;
    b = x;
  }
  final ri = ((r + m) * 255.0).round().clamp(0, 255);
  final gi = ((g + m) * 255.0).round().clamp(0, 255);
  final bi = ((b + m) * 255.0).round().clamp(0, 255);
  return '#${ri.toRadixString(16).padLeft(2, '0').toUpperCase()}'
      '${gi.toRadixString(16).padLeft(2, '0').toUpperCase()}'
      '${bi.toRadixString(16).padLeft(2, '0').toUpperCase()}';
}

double? _optDouble(Object? value) => value is num ? value.toDouble() : null;

QudsChartStyle _parseChartStyle(
  Map<String, Object?> named,
  SourceSpan span, {
  QudsChartStyle base = const QudsChartStyle(),
}) {
  return QudsChartStyle(
    theme: (named['theme'] as String?) ?? base.theme,
    background: named.containsKey('background')
        ? named['background'] as String?
        : base.background,
    plotBackground: named.containsKey('plotBackground')
        ? named['plotBackground'] as String?
        : base.plotBackground,
    gridColor: named.containsKey('gridColor')
        ? named['gridColor'] as String?
        : base.gridColor,
    gridStyle: (named['gridStyle'] as String?) ?? base.gridStyle,
    axisColor: named.containsKey('axisColor')
        ? named['axisColor'] as String?
        : base.axisColor,
    textColor: named.containsKey('textColor')
        ? named['textColor'] as String?
        : base.textColor,
    titleColor: named.containsKey('titleColor')
        ? named['titleColor'] as String?
        : base.titleColor,
    fontSize: _optDouble(named['fontSize']) ?? base.fontSize,
    titleSize: _optDouble(named['titleSize']) ?? base.titleSize,
    borderRadius: _optDouble(named['borderRadius']) ?? base.borderRadius,
    legendPosition: (named['legendPosition'] as String?) ?? base.legendPosition,
    xMin: named.containsKey('xMin') ? _optDouble(named['xMin']) : base.xMin,
    xMax: named.containsKey('xMax') ? _optDouble(named['xMax']) : base.xMax,
    yMin: named.containsKey('yMin') ? _optDouble(named['yMin']) : base.yMin,
    yMax: named.containsKey('yMax') ? _optDouble(named['yMax']) : base.yMax,
    xTicks: (named['xTicks'] as num?)?.toInt() ?? base.xTicks,
    yTicks: (named['yTicks'] as num?)?.toInt() ?? base.yTicks,
    interactive: (named['interactive'] as bool?) ?? base.interactive,
    showCrosshair: (named['crosshair'] as bool?) ??
        (named['showCrosshair'] as bool?) ??
        base.showCrosshair,
    animate: (named['animate'] as bool?) ?? base.animate,
    animateMs: (named['animateMs'] as num?)?.toInt() ?? base.animateMs,
    animateStyle: (named['animateStyle'] as String?) ?? base.animateStyle,
    donutRatio: _optDouble(named['donutRatio']) ?? base.donutRatio,
    centerText: named.containsKey('centerText')
        ? named['centerText'] as String?
        : base.centerText,
    stacked: (named['stacked'] as bool?) ?? base.stacked,
  );
}

Future<(List<double>, List<double>, List<List<double>>)> _sampleSurface3D({
  required Object? source,
  required double xMin,
  required double xMax,
  required double yMin,
  required double yMax,
  required int steps,
  required int? maxPrimitives,
  required QudsCallContext ctx,
}) async {
  if (source is QudsCallable) {
    if (maxPrimitives != null && (steps + 1) * (steps + 1) > maxPrimitives) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.primitiveLimit,
        '3D surface resolution exceeded maximum primitive limit ($maxPrimitives).',
        ctx.span,
      );
    }
    final xs = [
      for (var i = 0; i <= steps; i++) xMin + (xMax - xMin) * (i / steps)
    ];
    final ys = [
      for (var j = 0; j <= steps; j++) yMin + (yMax - yMin) * (j / steps)
    ];
    final zs = <List<double>>[];
    for (final y in ys) {
      final row = <double>[];
      for (final x in xs) {
        final res = await ctx.invokeCallable(source, [x, y], {}, ctx.span);
        row.add(_toDouble(res, ctx.span));
      }
      zs.add(row);
    }
    return (xs, ys, zs);
  } else if (source is Iterable) {
    final zs = [for (final row in source) _toDoubleList(row, ctx.span)];
    final rows = zs.length;
    final cols = rows == 0 ? 0 : zs.first.length;
    final xs = [
      for (var i = 0; i < cols; i++)
        cols <= 1 ? xMin : xMin + (xMax - xMin) * (i / (cols - 1))
    ];
    final ys = [
      for (var j = 0; j < rows; j++)
        rows <= 1 ? yMin : yMin + (yMax - yMin) * (j / (rows - 1))
    ];
    return (xs, ys, zs);
  }
  throw QudsRuntimeException(
    '3D surface expects a function (x, y) -> num or a 2D numeric grid.',
    ctx.span,
  );
}
