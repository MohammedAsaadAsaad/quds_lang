import 'package:flutter/material.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import '../ui/calculation_steps_widget.dart';
import '../ui/circuit_board_widget.dart';
import '../ui/circuit_scope_widget.dart';
import 'circuit_kernel.dart';
import 'circuit_solver.dart';

/// Pairs [QudsCircuitKernelHost] with a [QudsFlutterKernel] registering native
/// Flutter display widgets (`circuit:board`, `circuit:scope`, `circuit:equations`)
/// backed by zero-copy `QudsKernel.handles`.
QudsFlutterKernel createCircuitFlutterKernel(
  QudsCircuitKernelHost host, {
  bool Function()? isArabicGetter,
}) {
  final fk = QudsFlutterKernel(host.kernel);

  fk.registerWidget(
    'circuit:board',
    (ctx) {
      final height = (ctx.numProp('height') ?? 320.0).clamp(160.0, 900.0);
      final interactive = ctx.boolProp('interactive', fallback: true);
      return InteractiveCircuitBoard(
        host: host,
        isArabic: isArabicGetter?.call() ?? true,
        interactive: interactive,
        height: height,
      );
    },
    descriptor:
        host.kernel.widgets.firstWhere((w) => w.name == 'circuit:board'),
  );

  fk.registerWidget(
    'circuit:scope',
    (ctx) {
      final waveform = ctx.resolveHandle<CircuitTransientResult>('waveform') ??
          host.transientResult;
      final sweep =
          ctx.resolveHandle<CircuitSweepResult>('sweep') ?? host.sweepResult;
      final height = (ctx.numProp('height') ?? 190.0).clamp(110.0, 500.0);
      final title = ctx.strProp('title') ?? 'Oscilloscope';
      final probed = {
        for (final c in host.document.components)
          if (c.probed) c.id,
      };
      return CircuitScopeWidget(
        transient: waveform,
        sweep: sweep,
        title: title,
        isArabic: isArabicGetter?.call() ?? true,
        height: height,
        probedIds: probed,
        onRunTransient: host.runTransientNow,
      );
    },
    descriptor:
        host.kernel.widgets.firstWhere((w) => w.name == 'circuit:scope'),
  );

  fk.registerWidget(
    'circuit:equations',
    (ctx) => ListenableBuilder(
      listenable: host,
      builder: (_, __) => CalculationStepsWidget(
        dcResult: host.dcResult,
        isArabic: isArabicGetter?.call() ?? true,
        title: ctx.strProp('title'),
      ),
    ),
    descriptor:
        host.kernel.widgets.firstWhere((w) => w.name == 'circuit:equations'),
  );

  return fk;
}
