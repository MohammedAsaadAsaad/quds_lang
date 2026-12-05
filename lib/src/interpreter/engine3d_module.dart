/// Built-in `quds:engine3d` Real-Time 3D Game Engine module for the embedded
/// Quds interpreter (100% pure Dart, zero `dart:io` dependencies, 60fps-ready).
///
/// Works natively alongside `quds:physics` (`scene.syncPhysics(world, ...)`)
/// and `quds:audio` so rich 3D games can be written cleanly in interpreted Quds.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../source.dart';
import 'assets_module.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'model3d_loader.dart';
import 'outputs.dart';
import 'physics_module.dart';
import 'values.dart';
import 'workspace.dart';

/// Builds the `quds:engine3d` [QudsHostModule].
QudsHostModule buildQudsEngine3DModule({
  int? maxOutputs,
  Map<String, Object?>? persistentState,
  Map<String, QudsInteractiveInput>? sharedInteractiveRegistry,
  QudsWorkspace? Function()? getWorkspace,
}) {
  var outputCounter = 0;
  final simState = persistentState ?? <String, Object?>{};
  final interactiveRegistry =
      sharedInteractiveRegistry ?? <String, QudsInteractiveInput>{};
  final textureCache = <String, (int, String)>{};
  final modelCache = <String, QudsModel3DData>{};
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

  // Persistent state setter (pairs with unified e3d.state)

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

  Object? cloneStoreValue(Object? v) {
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
        simState[fullKey] = cloneStoreValue(entry.value);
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
        final fresh = cloneStoreValue(entry.value);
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
      return createStore(prefix, defaults);
    },
    signature: 'store(defaults: Map? / named fields) -> StateStore',
    documentation:
        'Creates a reactive persistent state store automatically synced across 60fps frames (st.score += 10, st.initOnce(fn), st.reset()).',
  );

  // Reusable persistent drag-to-aim & pull-to-shoot controller (Billiards, Golf, Cannon)
  builder.function(
    'aimControl',
    (pos, named, ctx) {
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
      final sensitivity = _num3d(named['sensitivity'] ?? 2.55, ctx.span);
      final powerSens = _num3d(named['powerSensitivity'] ?? 75.0, ctx.span);
      final minPow = _num3d(named['minPower'] ?? 22.0, ctx.span);
      final maxPow = _num3d(named['maxPower'] ?? 100.0, ctx.span);
      final defPow =
          _num3d(named['defaultPower'] ?? 72.0, ctx.span).clamp(minPow, maxPow);
      final pullToShoot = _num3d(named['pullToShoot'] ?? 0.28, ctx.span);
      final usePowerDrag = (named['powerDrag'] as bool?) ?? true;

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

      final key = '__quds_aim_$id';
      final data = (simState[key] as Map<String, Object?>?) ??
          <String, Object?>{
            'angle': 0.0,
            'power': defPow,
            'wasDown': false,
            'startY': 0.0,
            'lastX': 0.0,
            'lastY': 0.0,
          };
      simState[key] = data;

      var angle = (data['angle'] as num).toDouble();
      var power = (data['power'] as num).toDouble();
      var wasDown = data['wasDown'] as bool;
      var startY = (data['startY'] as num).toDouble();
      var lastX = (data['lastX'] as num).toDouble();
      var lastY = (data['lastY'] as num).toDouble();
      var fired = false;

      if (active) {
        final down = readPtrDown();
        final px = readPtrNum('x');
        final py = readPtrNum('y');
        if (down) {
          if (wasDown) {
            angle += (px - lastX) * sensitivity;
            if (usePowerDrag) {
              power = (power - (py - lastY) * powerSens).clamp(minPow, maxPow);
            }
          } else {
            startY = py;
          }
          wasDown = true;
          lastX = px;
          lastY = py;
        } else if (wasDown) {
          wasDown = false;
          if (pullToShoot > 0.0 && (startY - lastY) > pullToShoot) {
            fired = true;
          }
        }
      } else {
        wasDown = false;
      }

      data['angle'] = angle;
      data['power'] = power;
      data['wasDown'] = wasDown;
      data['startY'] = startY;
      data['lastX'] = lastX;
      data['lastY'] = lastY;

      late final QudsNamespace aimNs;
      void syncFields() {
        final a = (data['angle'] as num).toDouble();
        final p = (data['power'] as num).toDouble();
        aimNs.members['angle'] = a;
        aimNs.members['power'] = p;
        aimNs.members['dirX'] = math.sin(a);
        aimNs.members['dirZ'] = math.cos(a);
      }

      aimNs = QudsNamespace(
        'AimControl($id)',
        <String, Object?>{
          'angle': angle,
          'power': power,
          'dirX': math.sin(angle),
          'dirZ': math.cos(angle),
          'fired': fired,
          'pulling': wasDown,
          'vector': QudsNativeFunction('aim.vector', (p, n, c) {
            final spd = _num3d(
              n['speed'] ?? (p.isNotEmpty ? p[0] : 12.0),
              c.span,
            );
            final a = (data['angle'] as num).toDouble();
            return <double>[math.sin(a) * spd, 0.0, math.cos(a) * spd];
          }),
          'cyclePower': QudsNativeFunction('aim.cyclePower', (p, n, c) {
            final steps = (p.isNotEmpty && p[0] is List)
                ? [for (final v in (p[0] as List)) _num3d(v, c.span)]
                : const <double>[40.0, 72.0, 100.0];
            final cur = (data['power'] as num).toDouble();
            var next = steps.first;
            for (final s in steps) {
              if (s > cur + 4.0) {
                next = s;
                break;
              }
            }
            data['power'] = next.clamp(minPow, maxPow);
            syncFields();
            return data['power'];
          }),
          'setAngle': QudsNativeFunction('aim.setAngle', (p, n, c) {
            data['angle'] = _num3d(p[0], c.span);
            syncFields();
            return aimNs;
          }),
          'setPower': QudsNativeFunction('aim.setPower', (p, n, c) {
            data['power'] = _num3d(p[0], c.span).clamp(minPow, maxPow);
            syncFields();
            return aimNs;
          }),
          'reset': QudsNativeFunction('aim.reset', (p, n, c) {
            data['angle'] = 0.0;
            data['power'] = defPow;
            data['wasDown'] = false;
            syncFields();
            return aimNs;
          }),
        },
        onSetMember: (m, v, span) {
          if (m == 'angle') {
            data['angle'] = _num3d(v, span);
            syncFields();
          } else if (m == 'power') {
            data['power'] = _num3d(v, span).clamp(minPow, maxPow);
            syncFields();
          }
        },
      );
      return aimNs;
    },
    signature:
        'aimControl(id: String?, ptr: PointerState?, active: bool = true, sensitivity: double = 2.55, defaultPower: double = 72.0, pullToShoot: double = 0.28) -> AimControl',
    documentation:
        'Persistent drag-to-aim and pull-to-shoot controller returning {angle, power, dirX, dirZ, fired, pulling, vector(speed), cyclePower(), reset()}.',
  );

  // Reusable smoothed touch movement controller (Racer, Bowling, Star Trench, Parkour)
  builder.function(
    'moveControl',
    (pos, named, ctx) {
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
      final scaleX = _num3d(named['scaleX'] ?? named['speed'] ?? 5.0, ctx.span);
      final scaleY = _num3d(named['scaleY'] ?? named['speed'] ?? 5.0, ctx.span);
      final minX = _num3d(
        named['minX'] ??
            -(named['clampX'] is num
                ? (named['clampX'] as num).toDouble()
                : scaleX),
        ctx.span,
      );
      final maxX = _num3d(
        named['maxX'] ??
            (named['clampX'] is num
                ? (named['clampX'] as num).toDouble()
                : scaleX),
        ctx.span,
      );
      final minY = _num3d(
        named['minY'] ??
            -(named['clampY'] is num
                ? (named['clampY'] as num).toDouble()
                : scaleY),
        ctx.span,
      );
      final maxY = _num3d(
        named['maxY'] ??
            (named['clampY'] is num
                ? (named['clampY'] as num).toDouble()
                : scaleY),
        ctx.span,
      );
      final offsetY = _num3d(named['offsetY'] ?? 0.0, ctx.span);
      final smooth = _num3d(named['smooth'] ?? 10.0, ctx.span);
      final dt = _num3d(
        named['dt'] ?? activeAnimation?.dt ?? 0.0167,
        ctx.span,
      );
      final initX = _num3d(named['initX'] ?? 0.0, ctx.span);
      final initY = _num3d(named['initY'] ?? offsetY, ctx.span);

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
        if (rawPtr is Map && rawPtr[k] is bool) return rawPtr[k] as bool;
        final raw = ctx.interactiveInputs['__quds_pointer'];
        if (raw is Map && raw[k] is bool) return raw[k] as bool;
        return false;
      }

      final key = '__quds_move_$id';
      final data = (simState[key] as Map<String, Object?>?) ??
          <String, Object?>{'x': initX, 'y': initY};
      simState[key] = data;

      var x = (data['x'] as num).toDouble();
      var y = (data['y'] as num).toDouble();
      final px = readPtrNum('x');
      final py = readPtrNum('y');
      final ptrActive = readPtrBool('down') || readPtrBool('active');

      if (active) {
        final tx = (px * scaleX).clamp(minX, maxX);
        final ty = (offsetY + py * scaleY).clamp(minY, maxY);
        final alpha = (dt * smooth).clamp(0.0, 1.0);
        x = x + (tx - x) * alpha;
        y = y + (ty - y) * alpha;
        data['x'] = x;
        data['y'] = y;
      }

      late final QudsNamespace mvNs;
      mvNs = QudsNamespace('MoveControl($id)', <String, Object?>{
        'x': x,
        'y': y,
        'z': y,
        'rawX': px,
        'rawY': py,
        'active': ptrActive,
        'reset': QudsNativeFunction('move.reset', (p, n, c) {
          data['x'] = initX;
          data['y'] = initY;
          mvNs.members['x'] = initX;
          mvNs.members['y'] = initY;
          mvNs.members['z'] = initY;
          return mvNs;
        }),
      });
      return mvNs;
    },
    signature:
        'moveControl(id: String?, ptr: PointerState?, scaleX: double = 5.0, scaleY: double = 5.0, clampX: double?, clampY: double?, smooth: double = 10.0) -> MoveControl',
    documentation:
        'Persistent smoothed touch steering controller returning {x, y, z, rawX, rawY, active, reset()}.',
  );

  // =========================================================================
  // Native Runtime Game Decorators: @e3d.on, @e3d.once, @e3d.loop, @e3d.state
  // =========================================================================

  // @e3d.on("btnId", caption: "Label") — registers button & invokes fn when tapped!
  builder.decorator(
    'on',
    (pos, named, ctx) {
      final id =
          pos.isNotEmpty ? '${pos[0]}' : (named['id'] as String?) ?? 'action';
      final label = (named['caption'] as String?) ??
          (named['label'] as String?) ??
          (pos.length > 1 ? '${pos[1]}' : id);
      return QudsNativeFunction(
        'e3d.on($id)',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@e3d.on("$id") must decorate a function.',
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
    signature: '@e3d.on(id: String, caption: String?)',
    documentation:
        'Registers an interactive game button and automatically runs the decorated function on tap frames.',
    isSync: true,
  );

  // @e3d.once or @e3d.once("key") — runs the decorated setup function ONCE across frames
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
        'e3d.once',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@e3d.once must decorate a function.',
              innerCtx.span,
            );
          }
          return applyOnce(innerPos[0] as QudsCallable, keyName, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature: '@e3d.once([key: String])',
    documentation:
        'Automatically executes the decorated setup function once on the first frame.',
  );

  // @e3d.loop(fps: 60) — enables animation clock and automatically calls fn(dt) or fn() each frame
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
        'e3d.loop($fps)',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@e3d.loop must decorate a function.',
              innerCtx.span,
            );
          }
          return applyLoop(innerPos[0] as QudsCallable, fps, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature: '@e3d.loop(fps: int = 60)',
    documentation:
        'Enables the real-time animation clock and runs the decorated update function every frame.',
  );

  // @e3d.state or @e3d.state("prefix") — binds a state-blueprint function directly to a persistent StateStore!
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

      // Legacy functional call: e3d.state("key", initialValue)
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
        'e3d.state',
        (innerPos, _, innerCtx) async {
          if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
            throw QudsRuntimeException(
              '@e3d.state must decorate a blueprint function returning a map of default fields.',
              innerCtx.span,
            );
          }
          return applyState(innerPos[0] as QudsCallable, pfx, innerCtx);
        },
        isDecorator: true,
      );
    },
    signature:
        'state(key: String, initial: Object?) | @e3d.state([name: String])',
    documentation:
        'Reads persistent state or decorates a state-blueprint function into a live StateStore.',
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
      var skyColors = const ['#030712', '#0B1730', '#172E56'];
      var fogColor = '#172E56';
      var fogNear = 24.0;
      var fogFar = 95.0;
      var ambient = 0.36;
      var sun = (0.45, 0.85, -0.35);
      var sunColor = '#FFFBEB';
      final interactiveTouch = (named['touch'] as bool?) ?? true;
      final lights = <QudsLight3D>[];

      void applyPreset(String presetName) {
        switch (presetName.toLowerCase().trim()) {
          case 'hall':
          case 'billiards':
            skyColors = const ['#060913', '#0F172A', '#1E293B'];
            fogColor = '#0F172A';
            fogNear = 26.0;
            fogFar = 90.0;
            ambient = 0.56;
            sun = (0.22, 0.92, -0.32);
            sunColor = '#FFFBEB';
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 9.5,
                z: -3.5,
                color: '#FEF3C7',
                intensity: 1.55,
                radius: 26.0));
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 9.5,
                z: 3.5,
                color: '#E0F2FE',
                intensity: 1.45,
                radius: 26.0));
            break;
          case 'alley':
          case 'bowling':
            skyColors = const ['#050712', '#0F172A', '#1E1B4B'];
            fogColor = '#0F172A';
            fogNear = 28.0;
            fogFar = 95.0;
            ambient = 0.52;
            sun = (0.25, 0.88, -0.35);
            sunColor = '#FEF9C3';
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 8.0,
                z: 8.0,
                color: '#FEF08A',
                intensity: 1.5,
                radius: 24.0));
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 6.0,
                z: 20.0,
                color: '#38BDF8',
                intensity: 1.6,
                radius: 18.0));
            break;
          case 'pinball':
          case 'arcade':
            skyColors = const ['#040610', '#0F172A', '#1E1B4B'];
            fogColor = '#090D1F';
            fogNear = 28.0;
            fogFar = 95.0;
            ambient = 0.54;
            sun = (0.3, 0.88, -0.3);
            sunColor = '#F8FAFC';
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 10.0,
                z: 4.0,
                color: '#EC4899',
                intensity: 1.6,
                radius: 26.0));
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 9.0,
                z: -5.0,
                color: '#38BDF8',
                intensity: 1.5,
                radius: 22.0));
            break;
          case 'canyon':
            skyColors = const ['#0C4A6E', '#0369A1', '#F59E0B'];
            fogColor = '#92400E';
            fogNear = 30.0;
            fogFar = 105.0;
            ambient = 0.62;
            sun = (0.45, 0.85, -0.35);
            sunColor = '#FEF3C7';
            lights.add(const QudsLight3D(
                x: 6.0,
                y: 14.0,
                z: -4.0,
                color: '#FEF3C7',
                intensity: 1.6,
                radius: 34.0));
            break;
          case 'arena':
            skyColors = const ['#040610', '#0F172A', '#1E1B4B'];
            fogColor = '#0B1120';
            fogNear = 28.0;
            fogFar = 95.0;
            ambient = 0.54;
            sun = (0.35, 0.88, -0.35);
            sunColor = '#E0F2FE';
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 10.0,
                z: 0.0,
                color: '#38BDF8',
                intensity: 1.7,
                radius: 26.0));
            break;
          case 'night_neon':
          case 'cyber':
            skyColors = const ['#030712', '#170B3B', '#4C1D95', '#DB2777'];
            fogColor = '#2E1065';
            fogNear = 28.0;
            fogFar = 98.0;
            ambient = 0.42;
            sun = (0.25, 0.7, 0.65);
            sunColor = '#FDE047';
            break;
          case 'space':
            skyColors = const ['#020617', '#07132B', '#0F294A'];
            fogColor = '#07132B';
            fogNear = 26.0;
            fogFar = 96.0;
            ambient = 0.36;
            sun = (-0.4, 0.8, -0.3);
            sunColor = '#E0F2FE';
            break;
          case 'marble':
          case 'twilight':
            skyColors = const ['#020617', '#1E1B4B', '#3B0764'];
            fogColor = '#1E1B4B';
            fogNear = 22.0;
            fogFar = 75.0;
            ambient = 0.42;
            sun = (0.45, 0.85, -0.3);
            sunColor = '#FFFBEB';
            break;
          case 'sunset':
            skyColors = const ['#0F172A', '#1E293B', '#7C2D12', '#F59E0B'];
            fogColor = '#431407';
            fogNear = 26.0;
            fogFar = 90.0;
            ambient = 0.42;
            sun = (0.5, 0.75, -0.4);
            sunColor = '#FEF08A';
            lights.add(const QudsLight3D(
                x: 0.0,
                y: 8.0,
                z: 12.0,
                color: '#F59E0B',
                intensity: 1.5,
                radius: 22.0));
            break;
          case 'sky':
          case 'daylight':
          case 'meadow':
          case 'adventure':
            skyColors = const ['#0369A1', '#0EA5E9', '#7DD3FC', '#E0F2FE'];
            fogColor = '#BAE6FD';
            fogNear = 36.0;
            fogFar = 125.0;
            ambient = 0.56;
            sun = (0.45, 0.92, -0.35);
            sunColor = '#FFFBEB';
            break;
        }
      }

      if (named['preset'] is String) {
        applyPreset(named['preset'] as String);
      }

      final rawSky = named['sky'] ?? named['skyColors'];
      if (rawSky is List && rawSky.length >= 2) {
        skyColors = [for (final c in rawSky) '$c'];
        if (named['fog'] == null && named['fogColor'] == null) {
          fogColor = skyColors.last;
        }
      }
      if (named['fog'] is String) fogColor = named['fog'] as String;
      if (named['fogColor'] is String) fogColor = named['fogColor'] as String;
      if (named['fogNear'] != null) {
        fogNear = _num3d(named['fogNear'], ctx.span);
      }
      if (named['fogFar'] != null) {
        fogFar = _num3d(named['fogFar'], ctx.span);
      }
      if (named['ambient'] != null) {
        ambient = _num3d(named['ambient'], ctx.span);
      }
      if (named['sun'] != null || named['sunDir'] != null) {
        sun = vec3(
          named['sun'] ?? named['sunDir'],
          ctx.span,
          dx: sun.$1,
          dy: sun.$2,
          dz: sun.$3,
        );
      }
      if (named['sunColor'] is String) sunColor = named['sunColor'] as String;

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
      final particles = <QudsParticle3D>[];
      final sprites = <QudsSprite3D>[];
      final billboards = <QudsBillboard3D>[];
      final hudLabels = <QudsHudLabel3D>[];
      final hudBars = <QudsHudBar3D>[];
      final readings = <QudsTelemetryReading>[];
      final textures = <String, String>{};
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

        final rawTex = (n['texture'] as String?) ?? (n['image'] as String?);
        final resolvedTex = resolveQudsTextureAsset(
          rawTex,
          getWorkspace?.call(),
          textures,
          textureCache,
        );
        final uvScale = _num3d(
          n['uvScale'] ?? n['uvRepeat'] ?? n['textureScale'] ?? 1.0,
          span,
        ).clamp(0.1, 32.0);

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
              .clamp(5, 64),
          material: (n['material'] as String?) ?? 'auto',
          roughness: _num3d(n['roughness'] ?? 0.45, span).clamp(0.04, 1.0),
          metallic: _num3d(n['metallic'] ?? 0.0, span).clamp(0.0, 1.0),
          texture: resolvedTex,
          uvScale: uvScale,
          smooth: (n['smooth'] as bool?) ?? true,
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
          var desiredX = tgt.$1 + off.$1;
          var desiredY = tgt.$2 + off.$2;
          var desiredZ = tgt.$3 + off.$3;
          final smooth = n['smooth'] != null
              ? _num3d(n['smooth'], c.span).clamp(0.0, 30.0)
              : 0.0;
          if (smooth > 0.0) {
            final dt = (activeAnimation?.dt ?? 0.0167).clamp(0.001, 0.1);
            final alpha = (1.0 - math.exp(-smooth * dt)).clamp(0.01, 1.0);
            final prev = simState['__quds_follow_cam'] as List<double>?;
            if (prev != null && prev.length == 3) {
              desiredX = prev[0] + (desiredX - prev[0]) * alpha;
              desiredY = prev[1] + (desiredY - prev[1]) * alpha;
              desiredZ = prev[2] + (desiredZ - prev[2]) * alpha;
            }
            simState['__quds_follow_cam'] = <double>[
              desiredX,
              desiredY,
              desiredZ,
            ];
          }
          camera = QudsCamera3D(
            x: desiredX,
            y: desiredY,
            z: desiredZ,
            tx: tgt.$1 + ahead.$1,
            ty: tgt.$2 + ahead.$2,
            tz: tgt.$3 + ahead.$3,
            fov: _num3d(n['fov'] ?? 62.0, c.span).clamp(25.0, 110.0),
            near: _num3d(n['near'] ?? 0.25, c.span).clamp(0.05, 5.0),
            far: _num3d(n['far'] ?? 180.0, c.span).clamp(20.0, 600.0),
          );
          return sceneObj;
        }),
        'cameraOrbit': QudsNativeFunction('scene3d.cameraOrbit', (p, n, c) {
          final tgt = vec3(n['target'] ?? (p.isNotEmpty ? p[0] : null), c.span);
          final radius = _num3d(n['radius'] ?? 12.0, c.span).clamp(1.0, 200.0);
          final angle = n['angle'] != null
              ? _num3d(n['angle'], c.span)
              : ((activeAnimation?.time ?? 0.0) *
                  _num3d(n['speed'] ?? 0.6, c.span));
          final height = _num3d(n['height'] ?? 4.5, c.span);
          camera = QudsCamera3D(
            x: tgt.$1 + math.sin(angle) * radius,
            y: tgt.$2 + height,
            z: tgt.$3 - math.cos(angle) * radius,
            tx: tgt.$1,
            ty: tgt.$2,
            tz: tgt.$3,
            fov: _num3d(n['fov'] ?? 60.0, c.span).clamp(25.0, 110.0),
            near: _num3d(n['near'] ?? 0.25, c.span).clamp(0.05, 5.0),
            far: _num3d(n['far'] ?? 180.0, c.span).clamp(20.0, 600.0),
          );
          return sceneObj;
        }),
        'cameraRig': QudsNativeFunction('scene3d.cameraRig', (p, n, c) {
          final mode =
              '${n['mode'] ?? (p.isNotEmpty ? p[0] : 'chase')}'.toLowerCase();
          final tgt = vec3(n['target'] ?? (p.length > 1 ? p[1] : null), c.span,
              dx: 0.0, dy: 1.2, dz: 0.0);
          final boost = n['boost'] != null
              ? _num3d(n['boost'], c.span).clamp(0.0, 1.5)
              : 0.0;
          final bank = n['bank'] != null
              ? _num3d(n['bank'], c.span).clamp(-1.0, 1.0)
              : 0.0;
          final smooth = n['smooth'] != null
              ? _num3d(n['smooth'], c.span).clamp(0.0, 30.0)
              : 8.5;
          final distScale = n['distance'] != null
              ? _num3d(n['distance'], c.span).clamp(0.5, 2.5)
              : 1.0;
          final baseFov = n['fov'] != null
              ? _num3d(n['fov'], c.span).clamp(35.0, 100.0)
              : 65.0;

          double ox = 0.0, oy = 3.0, oz = -9.2;
          double ax = 0.0, ay = 0.3, az = 30.0;
          double fovDelta = 0.0;
          double rollFactor = 0.14;
          final animT = activeAnimation?.time ?? 0.0;

          switch (mode) {
            case 'cockpit':
            case 'close':
              ox = 0.0;
              oy = 1.45;
              oz = -4.9;
              ax = 0.0;
              ay = 0.35;
              az = 34.0;
              fovDelta = 7.0;
              rollFactor = 0.24;
              break;
            case 'action':
            case 'low':
              ox = -bank * 1.45;
              oy = 1.95;
              oz = -7.2;
              ax = bank * 1.2;
              ay = 0.6;
              az = 28.0;
              fovDelta = 5.0;
              rollFactor = 0.28;
              break;
            case 'wide':
            case 'panoramic':
              ox = 0.0;
              oy = 4.6;
              oz = -12.4;
              ax = 0.0;
              ay = 0.2;
              az = 34.0;
              fovDelta = -2.0;
              rollFactor = 0.08;
              break;
            case 'topdown':
            case 'tactical':
              ox = 0.0;
              oy = 11.8;
              oz = -10.2;
              ax = 0.0;
              ay = -0.2;
              az = 18.0;
              fovDelta = -5.0;
              rollFactor = 0.0;
              break;
            case 'cinematic':
            case 'orbit':
              ox = math.sin(animT * 0.65) * 4.2;
              oy = 3.6 + math.cos(animT * 0.45) * 0.8;
              oz = -10.5;
              ax = 0.0;
              ay = 0.35;
              az = 24.0;
              fovDelta = 2.0;
              rollFactor = 0.12;
              break;
            case 'chase':
            default:
              ox = 0.0;
              oy = 3.0;
              oz = -9.2;
              ax = 0.0;
              ay = 0.3;
              az = 30.0;
              fovDelta = 0.0;
              rollFactor = 0.14;
              break;
          }

          var desiredX = tgt.$1 * 0.56 + ox * distScale;
          var desiredY = tgt.$2 + (oy - boost * 0.35) * distScale;
          var desiredZ = tgt.$3 + (oz - boost * 1.15) * distScale;
          var desiredTx = tgt.$1 * 0.32 + ax;
          var desiredTy = tgt.$2 + ay;
          var desiredTz = tgt.$3 + az;
          var desiredFov =
              (baseFov + fovDelta + boost * 14.5).clamp(32.0, 102.0);
          var desiredRoll = -bank * rollFactor;

          if (smooth > 0.0) {
            final dt = (activeAnimation?.dt ?? 0.0167).clamp(0.001, 0.1);
            final alpha = (1.0 - math.exp(-smooth * dt)).clamp(0.02, 1.0);
            final prev = simState['__quds_cam_rig'] as List<double>?;
            if (prev != null && prev.length == 8) {
              desiredX = prev[0] + (desiredX - prev[0]) * alpha;
              desiredY = prev[1] + (desiredY - prev[1]) * alpha;
              desiredZ = prev[2] + (desiredZ - prev[2]) * alpha;
              desiredTx = prev[3] + (desiredTx - prev[3]) * alpha;
              desiredTy = prev[4] + (desiredTy - prev[4]) * alpha;
              desiredTz = prev[5] + (desiredTz - prev[5]) * alpha;
              desiredFov = prev[6] + (desiredFov - prev[6]) * alpha;
              desiredRoll = prev[7] + (desiredRoll - prev[7]) * alpha;
            }
            simState['__quds_cam_rig'] = <double>[
              desiredX,
              desiredY,
              desiredZ,
              desiredTx,
              desiredTy,
              desiredTz,
              desiredFov,
              desiredRoll,
            ];
          }

          camera = QudsCamera3D(
            x: desiredX,
            y: desiredY,
            z: desiredZ,
            tx: desiredTx,
            ty: desiredTy,
            tz: desiredTz,
            ux: math.sin(desiredRoll),
            uy: math.cos(desiredRoll),
            uz: 0.0,
            fov: desiredFov,
            near: _num3d(n['near'] ?? 0.25, c.span).clamp(0.05, 5.0),
            far: _num3d(n['far'] ?? 190.0, c.span).clamp(20.0, 600.0),
          );
          return sceneObj;
        }),
        'model': QudsNativeFunction('scene3d.model', (p, n, c) {
          final id = (n['id'] as String?) ??
              (p.isNotEmpty && p[0] is String
                  ? p[0] as String
                  : 'model_${meshSeq++}');
          final normalize = (n['normalize'] as bool?) ?? true;
          final maxTri = n['maxTriangles'] is num
              ? (n['maxTriangles'] as num).toInt().clamp(1, 20000)
              : 8000;
          QudsModel3DData? parsed;

          if (n['vertices'] is List && n['indices'] is List) {
            final vs = [
              for (final v in (n['vertices'] as List)) _num3d(v, c.span)
            ];
            final idxs = [
              for (final i in (n['indices'] as List)) (i as num).toInt()
            ];
            parsed = QudsModel3DData(
              vertices: vs,
              indices: idxs,
              normals: computeSmoothVertexNormals(vs, idxs),
            );
          } else if (n['obj'] is String) {
            final objSrc = n['obj'] as String;
            final mtlRaw = n['mtl'] is String ? n['mtl'] as String : null;
            final mtlColors = mtlRaw != null
                ? parseMtlColors(mtlRaw)
                : const <String, String>{};
            final key = 'obj:${objSrc.hashCode}:${mtlRaw.hashCode}:$normalize';
            parsed = modelCache.putIfAbsent(
              key,
              () => parseObjModel3D(
                objSrc,
                normalize: normalize,
                maxTriangles: maxTri,
                mtlColors: mtlColors,
              ),
            );
          } else if (n['glb'] is Uint8List || n['glb'] is List) {
            final rawGlb = n['glb'];
            final bytes = rawGlb is Uint8List
                ? rawGlb
                : Uint8List.fromList([
                    for (final b in (rawGlb as List)) (b as num).toInt() & 0xFF
                  ]);
            parsed = parseGlbModel3D(
              bytes,
              normalize: normalize,
              maxTriangles: maxTri,
            );
          } else if (n['glb'] is String) {
            final glbStr = n['glb'] as String;
            final key = 'glb:${glbStr.hashCode}:$normalize';
            parsed = modelCache.putIfAbsent(
              key,
              () => parseGlbBase64Model3D(
                glbStr,
                normalize: normalize,
                maxTriangles: maxTri,
              ),
            );
          } else if (n['source'] is String || n['path'] is String) {
            final rawSrc = (n['source'] ?? n['path']) as String;
            final key = 'src:${rawSrc.hashCode}:$normalize';
            parsed = modelCache[key];
            if (parsed == null) {
              if (rawSrc.startsWith('data:model/gltf-binary')) {
                parsed = parseGlbBase64Model3D(
                  rawSrc,
                  normalize: normalize,
                  maxTriangles: maxTri,
                );
              } else if (rawSrc.contains('\nv ') || rawSrc.startsWith('v ')) {
                parsed = parseObjModel3D(
                  rawSrc,
                  normalize: normalize,
                  maxTriangles: maxTri,
                );
              } else {
                final ws = getWorkspace?.call();
                final norm = QudsWorkspace.normalizePath(rawSrc);
                if (ws != null && ws.hasAnyFile(norm)) {
                  final rawBytes = ws.readAssetBytes(norm);
                  if (rawBytes != null) {
                    if (norm.toLowerCase().endsWith('.glb')) {
                      parsed = parseGlbModel3D(
                        rawBytes,
                        normalize: normalize,
                        maxTriangles: maxTri,
                      );
                    } else {
                      final rawText =
                          utf8.decode(rawBytes, allowMalformed: true);
                      final mtlColors = <String, String>{};
                      final slashIdx = norm.lastIndexOf('/');
                      final baseDir =
                          slashIdx >= 0 ? norm.substring(0, slashIdx + 1) : '';
                      for (final mtlName in extractObjMtlFiles(rawText)) {
                        final mtlPath =
                            QudsWorkspace.normalizePath('$baseDir$mtlName');
                        final mtlBytes = ws.hasAnyFile(mtlPath)
                            ? ws.readAssetBytes(mtlPath)
                            : (ws.hasAnyFile(mtlName)
                                ? ws.readAssetBytes(mtlName)
                                : null);
                        if (mtlBytes != null) {
                          mtlColors.addAll(parseMtlColors(
                            utf8.decode(mtlBytes, allowMalformed: true),
                          ));
                        }
                      }
                      if (n['mtl'] is String) {
                        mtlColors.addAll(parseMtlColors(n['mtl'] as String));
                      }
                      parsed = parseObjModel3D(
                        rawText,
                        normalize: normalize,
                        maxTriangles: maxTri,
                        mtlColors: mtlColors,
                      );
                    }
                  }
                }
              }
              if (parsed != null) modelCache[key] = parsed;
            }
          }

          if (parsed == null || parsed.triangleCount == 0) {
            throw QudsRuntimeException(
              'scene.model("$id") requires valid obj:, glb:, source:/path:, or vertices:/indices: geometry.',
              c.span,
            );
          }

          final posArg = n['pos'] ?? (p.length > 1 ? p[1] : null);
          final p3 = vec3(posArg, c.span);
          final rot3 = vec3(n['rot'], c.span);
          final scale3 = vec3(
            n['scale'] ?? n['size'],
            c.span,
            dx: 1.0,
            dy: 1.0,
            dz: 1.0,
          );
          meshes.add(QudsMesh3D(
            id: id,
            kind: 'mesh',
            x: p3.$1,
            y: p3.$2,
            z: p3.$3,
            rx: rot3.$1,
            ry: rot3.$2,
            rz: rot3.$3,
            sx: scale3.$1,
            sy: scale3.$2,
            sz: scale3.$3,
            color: (n['color'] as String?) ?? '#38BDF8',
            accentColor:
                (n['accent'] as String?) ?? (n['accentColor'] as String?),
            emissive: _num3d(n['emissive'] ?? 0.0, c.span).clamp(0.0, 1.0),
            wireframe: (n['wireframe'] as bool?) ?? false,
            glow: (n['glow'] as bool?) ?? false,
            castShadow: (n['castShadow'] as bool?) ?? true,
            opacity: _num3d(n['opacity'] ?? 1.0, c.span).clamp(0.05, 1.0),
            material: (n['material'] as String?) ?? 'metal',
            roughness: _num3d(n['roughness'] ?? 0.35, c.span).clamp(0.04, 1.0),
            metallic: _num3d(n['metallic'] ?? 0.35, c.span).clamp(0.0, 1.0),
            texture: n['texture'] is String ? n['texture'] as String : null,
            vertices: parsed.vertices,
            indices: parsed.indices,
            normals: parsed.normals,
            uvs: parsed.uvs,
            faceColors: parsed.faceColors,
            smooth: (n['smooth'] as bool?) ?? true,
          ));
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
              defaultSegments: 24);
          return sceneObj;
        }),
        'cylinder': QudsNativeFunction('scene3d.cylinder', (p, n, c) {
          addMesh('cylinder', p, n, c.span,
              defaultSx: 0.5,
              defaultSy: 2.0,
              defaultSz: 0.5,
              defaultColor: '#10B981',
              defaultSegments: 28);
          return sceneObj;
        }),
        'cone': QudsNativeFunction('scene3d.cone', (p, n, c) {
          addMesh('cone', p, n, c.span,
              defaultSx: 0.6,
              defaultSy: 1.6,
              defaultSz: 0.6,
              defaultColor: '#F43F5E',
              defaultSegments: 28);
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
        'ring': QudsNativeFunction('scene3d.ring', (p, n, c) {
          addMesh('ring', p, n, c.span,
              defaultSx: 2.0,
              defaultSy: 0.22,
              defaultSz: 2.0,
              defaultColor: '#F59E0B',
              defaultCastShadow: false,
              defaultSegments: 32);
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
        'sprite': QudsNativeFunction('scene3d.sprite', (p, n, c) {
          final id = (n['id'] as String?) ??
              (p.isNotEmpty && p[0] is String
                  ? p[0] as String
                  : 'sprite_${meshSeq++}');
          final sp = vec3(
            n['pos'] ?? (p.length > 1 ? p[1] : null),
            c.span,
          );
          final rawTex = (n['texture'] as String?) ??
              (n['image'] as String?) ??
              (p.length > 2 ? '${p[2]}' : null);
          final resolvedTex = resolveQudsTextureAsset(
            rawTex,
            getWorkspace?.call(),
            textures,
            textureCache,
          );
          if (resolvedTex == null || resolvedTex.isEmpty) {
            return sceneObj;
          }
          var sw = 2.0;
          var sh = 2.0;
          final rawSize = n['size'];
          if (rawSize is num) {
            sw = rawSize.toDouble();
            sh = rawSize.toDouble();
          } else if (rawSize is List && rawSize.isNotEmpty) {
            sw = _num3d(rawSize[0], c.span);
            sh = rawSize.length > 1 ? _num3d(rawSize[1], c.span) : sw;
          }
          if (n['width'] != null) sw = _num3d(n['width'], c.span);
          if (n['height'] != null) sh = _num3d(n['height'], c.span);
          sprites.add(QudsSprite3D(
            id: id,
            texture: resolvedTex,
            x: sp.$1,
            y: sp.$2,
            z: sp.$3,
            width: sw,
            height: sh,
            roll: n['roll'] != null ? _num3d(n['roll'], c.span) : 0.0,
            opacity: n['opacity'] != null
                ? _num3d(n['opacity'], c.span).clamp(0.0, 1.0)
                : 1.0,
            castShadow: (n['castShadow'] as bool?) ?? true,
            glowColor: (n['glowColor'] as String?) ??
                (n['glow'] is String ? n['glow'] as String : null),
            tint: n['tint'] as String?,
            thrusterColor: n['thrusterColor'] as String?,
            thrusterPower: n['thrusterPower'] != null
                ? _num3d(n['thrusterPower'], c.span).clamp(0.0, 3.0)
                : 0.0,
            thrusterSpread: n['thrusterSpread'] != null
                ? _num3d(n['thrusterSpread'], c.span)
                : 0.08,
            thrusterY:
                n['thrusterY'] != null ? _num3d(n['thrusterY'], c.span) : 0.29,
            thrusterRadius: n['thrusterRadius'] != null
                ? _num3d(n['thrusterRadius'], c.span)
                : 0.046,
          ));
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
        'preset': QudsNativeFunction('scene3d.preset', (p, n, c) {
          final name =
              (n['name'] as String?) ?? (p.isNotEmpty ? '${p[0]}' : 'daylight');
          applyPreset(name);
          return sceneObj;
        }),
        'overlay': QudsNativeFunction('scene3d.overlay', (p, n, c) {
          final hdr = (n['title'] as String?) ??
              (p.isNotEmpty && p[0] is String ? p[0] as String : null);
          if (hdr != null && hdr.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: hdr,
              x: _num3d(n['titleX'] ?? 0.5, c.span),
              y: _num3d(n['titleY'] ?? 0.045, c.span),
              color: (n['titleColor'] as String?) ?? '#F8FAFC',
              fontSize: _num3d(n['titleSize'] ?? 13.5, c.span),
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
              fontSize: 11.4,
              bold: true,
              align: 'center',
              bg: (n['subtitleBg'] as String?) ?? '#020617AA',
            ));
          }
          void addBarFromSpec(Object? spec, int idx, double startY) {
            if (spec is List && spec.length >= 2) {
              final lbl = '${spec[0]}';
              final val = _num3d(spec[1], c.span);
              final maxV = spec.length >= 3 ? _num3d(spec[2], c.span) : 100.0;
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
              fontSize: 11.5,
              bold: true,
              align: 'center',
              bg: n['hintBg'] as String?,
            ));
          }
          final banner = n['banner'] as String?;
          if (banner != null && banner.isNotEmpty) {
            hudLabels.add(QudsHudLabel3D(
              text: banner,
              x: 0.5,
              y: 0.48,
              color: (n['bannerColor'] as String?) ?? '#FEF08A',
              fontSize: 16.5,
              bold: true,
              align: 'center',
              bg: (n['bannerBg'] as String?) ?? '#065F46',
            ));
          }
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
            final accent = (tagStyle?['accent'] as String?) ?? b.accent;
            final emissive = tagStyle?['emissive'] is num
                ? (tagStyle!['emissive'] as num).toDouble()
                : (b.emissive ??
                    (emissiveTags.contains(b.tag) || emissiveTags.contains(b.id)
                        ? 0.45
                        : defaultEmissive));
            final glow = (tagStyle?['glow'] as bool?) ??
                b.glow ??
                (glowTags.contains(b.tag) || glowTags.contains(b.id));
            final castShadow = (tagStyle?['castShadow'] as bool?) ??
                (!b.isStatic &&
                    !noShadowTags.contains(b.tag) &&
                    !noShadowTags.contains(b.id));
            final bodyMat = b.material != 'auto' ? b.material : null;
            final material = (tagStyle?['material'] as String?) ??
                bodyMat ??
                (n['material'] as String?) ??
                (kind == 'sphere' ? 'glossy' : 'auto');
            final roughness = tagStyle?['roughness'] is num
                ? (tagStyle!['roughness'] as num).toDouble().clamp(0.04, 1.0)
                : (b.roughness ??
                    (n['roughness'] is num
                        ? (n['roughness'] as num).toDouble().clamp(0.04, 1.0)
                        : (kind == 'sphere' ? 0.14 : 0.45)));
            final metallic = tagStyle?['metallic'] is num
                ? (tagStyle!['metallic'] as num).toDouble().clamp(0.0, 1.0)
                : (b.metallic ??
                    (n['metallic'] is num
                        ? (n['metallic'] as num).toDouble().clamp(0.0, 1.0)
                        : 0.0));
            final rawTex = (tagStyle?['texture'] as String?) ??
                (tagStyle?['image'] as String?) ??
                b.texture;
            final resolvedTex = resolveQudsTextureAsset(
              rawTex,
              getWorkspace?.call(),
              textures,
              textureCache,
            );
            final uvScale = (tagStyle?['uvScale'] as num?)?.toDouble() ?? 1.0;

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
              texture: resolvedTex,
              uvScale: uvScale,
            ));
          }
          return sceneObj;
        }),
        'attach': QudsNativeFunction('scene3d.attach', (p, n, c) async {
          if (p.isEmpty) {
            throw QudsRuntimeException(
              'scene.attach(world, ...) expects a quds:physics world object.',
              c.span,
            );
          }
          final first = p[0];
          if (n['step'] == true || n['dt'] != null) {
            final dt = _num3d(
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
            sprites: List<QudsSprite3D>.unmodifiable(sprites),
            billboards: List<QudsBillboard3D>.unmodifiable(billboards),
            hudLabels: List<QudsHudLabel3D>.unmodifiable(hudLabels),
            hudBars: List<QudsHudBar3D>.unmodifiable(hudBars),
            textures: Map<String, String>.unmodifiable(textures),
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
