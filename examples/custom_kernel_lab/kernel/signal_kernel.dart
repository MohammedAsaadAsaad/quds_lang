/// Standalone Domain Kernel Example: **Quds Signal Lab** (Mini-MATLAB DSP).
///
/// Demonstrates how any specialized project establishes its own independent
/// [QudsKernel] with:
/// - Custom `host:signal` DSP functions backed by zero-copy `Float64List`
///   [QudsHostHandle]s (no JSON array marshaling on every call)
/// - Custom `host:signal_ui` declarative widget helpers with graceful fallbacks
/// - Declarative [QudsWidgetDescriptor] metadata exportable as `quds_kernel.json`
///   for full autocomplete and hover docs in Quds IDE / `QudsEditorEngine`
///
/// Notice: **ZERO** modifications to Quds core language, `quds:*` SDK, or
/// `Quds Player` are required.
library quds_signal_lab.kernel;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:quds/interpreter.dart';

/// Native zero-copy signal waveform stored inside the host kernel's
/// [QudsHostHandleStore]. Quds scripts pass opaque handles to this object
/// across DSP operations and directly to native Flutter painters.
class SignalBuffer {
  SignalBuffer({
    required this.samples,
    required this.sampleRate,
    this.label = 'signal',
  });

  final Float64List samples;
  final double sampleRate;
  final String label;

  int get length => samples.length;

  double computeRms() {
    if (samples.isEmpty) return 0.0;
    var sumSq = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i];
      sumSq += v * v;
    }
    return math.sqrt(sumSq / samples.length);
  }

  double computePeak() {
    var peak = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final a = samples[i].abs();
      if (a > peak) peak = a;
    }
    return peak;
  }

  /// Computes the first [bins] normalized DFT magnitude bins.
  List<double> computeSpectrum({int bins = 16}) {
    final n = samples.length;
    if (n == 0 || bins <= 0) return const [];
    final count = math.min(bins, n ~/ 2);
    final out = List<double>.filled(count, 0.0);
    for (var k = 0; k < count; k++) {
      var re = 0.0;
      var im = 0.0;
      for (var t = 0; t < n; t++) {
        final angle = -2.0 * math.pi * k * t / n;
        final s = samples[t];
        re += s * math.cos(angle);
        im += s * math.sin(angle);
      }
      out[k] = math.sqrt(re * re + im * im) / n;
    }
    return out;
  }
}

/// Builds a standalone **Quds Signal Lab** [QudsKernel] (`quds_signal_lab` v1.0.0).
QudsKernel createSignalLabKernel() {
  final builder = QudsKernelBuilder(
    'quds_signal_lab',
    version: '1.0.0',
    description:
        'Standalone DSP & Oscilloscope host kernel demonstrating extensible Quds host modules, zero-copy handles, and custom Flutter display widgets.',
  );

  builder.capability(
    'signal.dsp',
    apiVersion: 1,
    description: 'Create and transform native Float64List signal buffers.',
  );

  builder.defineModule(
    'host:signal',
    (mod, ctx) {
      SignalBuffer requireBuffer(Object? arg, String fnName) {
        final buf = ctx.handles.get<SignalBuffer>(arg);
        if (buf == null) {
          throw ArgumentError(
            '$fnName() expected a valid SignalBuffer handle, got $arg.',
          );
        }
        return buf;
      }

      double asDouble(Object? v, double fallback) =>
          v is num ? v.toDouble() : fallback;

      int asInt(Object? v, int fallback) => v is num ? v.toInt() : fallback;

      mod.function(
        'sineWave',
        (pos, named, _) {
          final freq = asDouble(
            named['freq'] ?? (pos.isNotEmpty ? pos[0] : null),
            5.0,
          );
          final amp = asDouble(named['amp'], 1.0);
          final phase = asDouble(named['phase'], 0.0);
          final count = asInt(named['samples'], 256).clamp(8, 65536);
          final sampleRate = asDouble(named['sampleRate'], 256.0);
          final label = '${named['label'] ?? 'sine(${freq}Hz)'}';

          final data = Float64List(count);
          for (var i = 0; i < count; i++) {
            final t = i / sampleRate;
            data[i] = amp * math.sin(2.0 * math.pi * freq * t + phase);
          }
          final buffer = SignalBuffer(
            samples: data,
            sampleRate: sampleRate,
            label: label,
          );
          return ctx.handles.put<SignalBuffer>(
            'SignalBuffer',
            buffer,
            meta: {
              'label': label,
              'samples': count,
              'sampleRate': sampleRate,
              'freq': freq,
            },
          );
        },
        capability: 'signal.dsp',
        signature:
            'sineWave(freq: double, {amp?: double, phase?: double, samples?: int, sampleRate?: double, label?: String}) -> Handle',
        documentation:
            'Generates a zero-copy sine waveform stored natively in the host kernel and returns an opaque SignalBuffer handle.',
      );

      mod.function(
        'squareWave',
        (pos, named, _) {
          final freq = asDouble(
            named['freq'] ?? (pos.isNotEmpty ? pos[0] : null),
            4.0,
          );
          final amp = asDouble(named['amp'], 1.0);
          final count = asInt(named['samples'], 256).clamp(8, 65536);
          final sampleRate = asDouble(named['sampleRate'], 256.0);
          final label = '${named['label'] ?? 'square(${freq}Hz)'}';

          final data = Float64List(count);
          for (var i = 0; i < count; i++) {
            final t = i / sampleRate;
            data[i] = math.sin(2.0 * math.pi * freq * t) >= 0 ? amp : -amp;
          }
          return ctx.handles.put<SignalBuffer>(
            'SignalBuffer',
            SignalBuffer(samples: data, sampleRate: sampleRate, label: label),
            meta: {'label': label, 'samples': count, 'freq': freq},
          );
        },
        capability: 'signal.dsp',
        signature:
            'squareWave(freq: double, {amp?: double, samples?: int, sampleRate?: double, label?: String}) -> Handle',
        documentation:
            'Generates a zero-copy square waveform handle in the host kernel.',
      );

      mod.function(
        'addWaves',
        (pos, named, _) {
          final a = requireBuffer(
            named['a'] ?? (pos.isNotEmpty ? pos[0] : null),
            'addWaves',
          );
          final b = requireBuffer(
            named['b'] ?? (pos.length > 1 ? pos[1] : null),
            'addWaves',
          );
          final count = math.min(a.length, b.length);
          final data = Float64List(count);
          for (var i = 0; i < count; i++) {
            data[i] = a.samples[i] + b.samples[i];
          }
          final label = '${named['label'] ?? '${a.label} + ${b.label}'}';
          return ctx.handles.put<SignalBuffer>(
            'SignalBuffer',
            SignalBuffer(
              samples: data,
              sampleRate: a.sampleRate,
              label: label,
            ),
            meta: {'label': label, 'samples': count},
          );
        },
        capability: 'signal.dsp',
        signature: 'addWaves(a: Handle, b: Handle, {label?: String}) -> Handle',
        documentation:
            'Superposes two SignalBuffer handles sample-by-sample in native memory and returns a new handle.',
      );

      mod.function(
        'scaleWave',
        (pos, named, _) {
          final sig = requireBuffer(
            named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
            'scaleWave',
          );
          final gain = asDouble(
            named['gain'] ?? (pos.length > 1 ? pos[1] : null),
            1.0,
          );
          final data = Float64List(sig.length);
          for (var i = 0; i < sig.length; i++) {
            data[i] = sig.samples[i] * gain;
          }
          final label = '${named['label'] ?? '${sig.label} * $gain'}';
          return ctx.handles.put<SignalBuffer>(
            'SignalBuffer',
            SignalBuffer(
              samples: data,
              sampleRate: sig.sampleRate,
              label: label,
            ),
            meta: {'label': label, 'samples': sig.length, 'gain': gain},
          );
        },
        capability: 'signal.dsp',
        signature:
            'scaleWave(signal: Handle, gain: double, {label?: String}) -> Handle',
        documentation:
            'Scales a SignalBuffer handle by a gain factor in native memory.',
      );

      mod.function(
        'rms',
        (pos, named, _) {
          final sig = requireBuffer(
            named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
            'rms',
          );
          return sig.computeRms();
        },
        signature: 'rms(signal: Handle) -> double',
        documentation: 'Computes the root-mean-square amplitude of a signal.',
      );

      mod.function(
        'peak',
        (pos, named, _) {
          final sig = requireBuffer(
            named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
            'peak',
          );
          return sig.computePeak();
        },
        signature: 'peak(signal: Handle) -> double',
        documentation: 'Computes the peak absolute amplitude of a signal.',
      );

      mod.function(
        'sampleCount',
        (pos, named, _) {
          final sig = requireBuffer(
            named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
            'sampleCount',
          );
          return sig.length;
        },
        signature: 'sampleCount(signal: Handle) -> int',
        documentation: 'Returns the number of samples in a SignalBuffer.',
      );

      mod.function(
        'spectrum',
        (pos, named, _) {
          final sig = requireBuffer(
            named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
            'spectrum',
          );
          final bins =
              asInt(named['bins'] ?? (pos.length > 1 ? pos[1] : null), 16);
          return sig.computeSpectrum(bins: bins);
        },
        signature: 'spectrum(signal: Handle, {bins?: int}) -> List<double>',
        documentation:
            'Computes the first N normalized DFT magnitude bins of a signal.',
      );

      mod.function(
        'release',
        (pos, named, _) => ctx.handles.release(
          named['signal'] ?? (pos.isNotEmpty ? pos[0] : null),
        ),
        signature: 'release(signal: Handle) -> bool',
        documentation:
            'Releases a SignalBuffer handle from host kernel memory.',
      );
    },
    description:
        'Zero-copy digital signal processing engine operating on native Float64List buffers.',
  );

  builder.defineModule(
    'host:signal_ui',
    (mod, _) {
      mod.function(
        'oscilloscope',
        (pos, named, _) {
          final signal = named['signal'] ?? (pos.isNotEmpty ? pos[0] : null);
          final title = '${named['title'] ?? 'Oscilloscope'}';
          return <Object?, Object?>{
            'type': 'custom',
            'name': 'signal:scope',
            'props': <Object?, Object?>{
              'signal': signal,
              'title': title,
              'color': named['color'] ?? '#38BDF8',
              'height': named['height'] ?? 200.0,
              if (named['onReset'] != null) 'onReset': named['onReset'],
            },
            'fallback': named['fallback'] ??
                <Object?, Object?>{
                  'type': 'card',
                  'title': title,
                  'subtitle':
                      'Native signal:scope widget unavailable in this host.',
                },
          };
        },
        signature:
            'oscilloscope(signal: Handle, {title?: String, color?: String, height?: double, onReset?: String, fallback?: Map}) -> Map',
        documentation:
            'Displays a SignalBuffer handle in the kernel-native Flutter oscilloscope widget with a declarative fallback.',
      );

      mod.function(
        'splitPane',
        (pos, named, _) => <Object?, Object?>{
          'type': 'custom',
          'name': 'signal:split_pane',
          'props': <Object?, Object?>{
            'ratio': named['ratio'] ?? 0.5,
          },
          'children': named['children'] ?? (pos.isNotEmpty ? pos[0] : const []),
          'fallback': named['fallback'] ??
              <Object?, Object?>{
                'type': 'column',
                'gap': 12.0,
                'children':
                    named['children'] ?? (pos.isNotEmpty ? pos[0] : const []),
              },
        },
        signature:
            'splitPane({ratio?: double, children?: List, fallback?: Map}) -> Map',
        documentation:
            'Side-by-side custom workspace container rendering nested Quds children.',
      );
    },
    description:
        'Ergonomic Quds builders for Signal Lab custom Flutter display widgets.',
  );

  builder.widgetDescriptor(
    const QudsWidgetDescriptor(
      name: 'signal:scope',
      description:
          'Zero-copy native Flutter oscilloscope painting a SignalBuffer handle directly from host kernel memory.',
      props: [
        QudsWidgetPropSpec(
          name: 'signal',
          type: 'Handle<SignalBuffer>',
          required: true,
          documentation: 'Zero-copy handle returned by host:signal.*',
        ),
        QudsWidgetPropSpec(
          name: 'title',
          type: 'String',
          defaultValue: 'Oscilloscope',
        ),
        QudsWidgetPropSpec(
          name: 'color',
          type: 'String',
          defaultValue: '#38BDF8',
        ),
        QudsWidgetPropSpec(
          name: 'height',
          type: 'double',
          defaultValue: 200.0,
        ),
        QudsWidgetPropSpec(
          name: 'onReset',
          type: 'String',
          documentation:
              'Optional action name dispatched when Reset is tapped.',
        ),
      ],
      emitsActions: ['onReset'],
    ),
  );

  builder.widgetDescriptor(
    const QudsWidgetDescriptor(
      name: 'signal:split_pane',
      description:
          'Two-column workbench split container hosting nested Quds child widgets.',
      acceptsChildren: true,
      props: [
        QudsWidgetPropSpec(
          name: 'ratio',
          type: 'double',
          defaultValue: 0.5,
          documentation: 'Flex ratio (0.2..0.8) for the primary pane.',
        ),
      ],
    ),
  );

  return builder.build();
}
