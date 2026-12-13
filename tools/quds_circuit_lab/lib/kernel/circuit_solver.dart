import 'dart:math' as math;
import 'dart:typed_data';

import 'circuit_model.dart';

/// Solved steady-state electrical measurements for a single component branch.
class BranchSolution {
  const BranchSolution({
    required this.componentId,
    required this.current,
    required this.voltageDrop,
    required this.power,
    required this.v1,
    required this.v2,
    this.conducting = true,
  });

  final String componentId;

  /// Conventional current (Amps) flowing from `p1` toward `p2`.
  /// Electron flow direction is opposite (`-current`, i.e., `p2 -> p1` when positive).
  final double current;

  /// Voltage difference `V(p1) - V(p2)` in Volts.
  final double voltageDrop;

  /// Power absorbed (`V * I` in Watts; negative for sources delivering power).
  final double power;

  final double v1;
  final double v2;

  /// For diodes/LEDs/switches: true when conducting.
  final bool conducting;
}

/// Pedagogical calculation step displayed below the circuit schematic.
class CalculationStep {
  const CalculationStep({
    required this.index,
    required this.titleEn,
    required this.titleAr,
    required this.equations,
  });

  final int index;
  final String titleEn;
  final String titleAr;
  final List<CalculationEquation> equations;
}

class CalculationEquation {
  const CalculationEquation({
    required this.expression,
    this.colorHex = '#38BDF8',
    this.noteEn,
    this.noteAr,
  });

  final String expression;
  final String colorHex;
  final String? noteEn;
  final String? noteAr;
}

/// Complete DC operating point result stored as a zero-copy `QudsHostHandle`.
class CircuitDcResult {
  const CircuitDcResult({
    required this.converged,
    required this.nodeVoltages,
    required this.pointVoltages,
    required this.branches,
    required this.totalCurrent,
    required this.equivalentResistance,
    required this.totalPower,
    required this.sourceVoltage,
    required this.groundPoint,
    required this.steps,
    this.warnings = const [],
  });

  final bool converged;
  final Map<String, double> nodeVoltages;
  final Map<GridPoint, double> pointVoltages;
  final Map<String, BranchSolution> branches;
  final double totalCurrent;
  final double equivalentResistance;
  final double totalPower;
  final double sourceVoltage;
  final GridPoint? groundPoint;
  final List<CalculationStep> steps;
  final List<String> warnings;

  BranchSolution? branch(String id) => branches[id];

  Map<Object?, Object?> toQudsSummaryMap() => <Object?, Object?>{
        'converged': converged,
        'totalCurrent': _round(totalCurrent, 4),
        'req': equivalentResistance.isFinite
            ? _round(equivalentResistance, 4)
            : 0.0,
        'totalPower': _round(totalPower, 4),
        'sourceVoltage': _round(sourceVoltage, 4),
        'warnings': List<Object?>.from(warnings),
        'nodes': <Object?, Object?>{
          for (final e in nodeVoltages.entries) e.key: _round(e.value, 4),
        },
        'branches': <Object?, Object?>{
          for (final e in branches.entries)
            e.key: <Object?, Object?>{
              'current': _round(e.value.current, 4),
              'voltage': _round(e.value.voltageDrop, 4),
              'power': _round(e.value.power, 4),
              'conducting': e.value.conducting,
            },
        },
      };
}

/// Zero-copy time-domain transient simulation result storing `Float64List`
/// waveforms directly inside `QudsKernel.handles`.
class CircuitTransientResult {
  const CircuitTransientResult({
    required this.timeAxis,
    required this.duration,
    required this.dt,
    required this.branchCurrents,
    required this.branchVoltages,
    required this.nodeVoltages,
    required this.channelColors,
    required this.channelLabels,
  });

  final Float64List timeAxis;
  final double duration;
  final double dt;
  final Map<String, Float64List> branchCurrents;
  final Map<String, Float64List> branchVoltages;
  final Map<String, Float64List> nodeVoltages;
  final Map<String, String> channelColors;
  final Map<String, String> channelLabels;

  int get sampleCount => timeAxis.length;
}

/// Zero-copy parameter sweep result (`R` vs `I` / `P`).
class CircuitSweepResult {
  const CircuitSweepResult({
    required this.componentId,
    required this.probeId,
    required this.parameterValues,
    required this.probeCurrents,
    required this.totalCurrents,
    required this.totalPowers,
    required this.unit,
  });

  final String componentId;
  final String probeId;
  final Float64List parameterValues;
  final Float64List probeCurrents;
  final Float64List totalCurrents;
  final Float64List totalPowers;
  final String unit;
}

/// General-purpose Modified Nodal Analysis (MNA) + Nonlinear Diode Newton-Raphson
/// + Backward-Euler Transient SPICE-like solver for arbitrary [CircuitDocument]s.
class CircuitSolver {
  const CircuitSolver();

  static const double _wireResistance = 1e-4;
  static const double _switchClosedR = 1e-3;
  static const double _switchOpenR = 1e9;
  static const double _diodeOnR = 0.5;
  static const double _diodeOffR = 1e7;
  static const double _capDcR = 1e9;
  static const double _indDcR = 1e-3;
  static const double _gMin = 1e-12;

  /// Solves the DC steady-state operating point of [doc].
  CircuitDcResult solveDc(CircuitDocument doc) {
    final comps = doc.components;
    if (comps.isEmpty) {
      return const CircuitDcResult(
        converged: true,
        nodeVoltages: {},
        pointVoltages: {},
        branches: {},
        totalCurrent: 0,
        equivalentResistance: 0,
        totalPower: 0,
        sourceVoltage: 0,
        groundPoint: null,
        steps: [],
      );
    }

    final topo = _buildTopology(doc);
    final diodeStates = <String, bool>{
      for (final c in comps)
        if (c.type == CircuitComponentType.diode ||
            c.type == CircuitComponentType.led)
          c.id: true,
    };

    _MnaSolution? sol;
    var converged = true;

    for (var iter = 0; iter < 24; iter++) {
      sol = _solveLinearMna(
        topo: topo,
        comps: comps,
        diodeConducting: diodeStates,
        timeSec: 0.0,
        isTransient: false,
      );
      if (sol == null) {
        converged = false;
        break;
      }

      var changed = false;
      for (final c in comps) {
        if (c.type != CircuitComponentType.diode &&
            c.type != CircuitComponentType.led) {
          continue;
        }
        final v1 = sol.voltageAt(topo.netOf(c.p1));
        final v2 = sol.voltageAt(topo.netOf(c.p2));
        final vd = v1 - v2;
        final wasOn = diodeStates[c.id] ?? true;
        final nowOn = vd >= c.value - 1e-4;
        if (nowOn != wasOn) {
          diodeStates[c.id] = nowOn;
          changed = true;
        }
      }
      if (!changed) break;
    }

    if (sol == null) {
      return CircuitDcResult(
        converged: false,
        nodeVoltages: const {},
        pointVoltages: const {},
        branches: const {},
        totalCurrent: 0,
        equivalentResistance: double.infinity,
        totalPower: 0,
        sourceVoltage: 0,
        groundPoint: topo.groundPoint,
        steps: const [],
        warnings: const [
          'Singular circuit matrix — check for short-circuited voltage sources.',
        ],
      );
    }

    final branches = _extractBranches(
      topo: topo,
      comps: comps,
      sol: sol,
      diodeConducting: diodeStates,
      isTransient: false,
    );

    final pointVoltages = <GridPoint, double>{};
    for (final pt in topo.allPoints) {
      pointVoltages[pt] = sol.voltageAt(topo.netOf(pt));
    }

    final nodeVoltages = <String, double>{};
    for (final entry in doc.namedNodes.entries) {
      nodeVoltages[entry.key] = sol.voltageAt(topo.netOf(entry.value));
    }
    if (nodeVoltages.isEmpty) {
      for (var i = 0; i < topo.netCount; i++) {
        nodeVoltages[i == 0 ? 'GND' : 'N$i'] = sol.voltageAt(i);
      }
    }

    var sourceVoltage = 0.0;
    var totalCurrent = 0.0;
    var totalPower = 0.0;
    final warnings = <String>[];

    for (final c in comps) {
      final b = branches[c.id];
      if (b == null) continue;
      if (c.type == CircuitComponentType.dcSource ||
          c.type == CircuitComponentType.acSource) {
        final delivered = -b.power;
        if (c.type == CircuitComponentType.dcSource && sourceVoltage == 0.0) {
          sourceVoltage = c.value.abs();
        }
        totalCurrent += b.current.abs();
        if (delivered > 0) totalPower += delivered;
        if (b.current.abs() > 500.0) {
          warnings.add(
              'Short-circuit warning on ${c.displayName} (${b.current.abs().toStringAsFixed(1)} A)!');
        }
      } else if (c.type == CircuitComponentType.currentSource) {
        totalCurrent += c.value.abs();
        final delivered = -b.power;
        if (delivered > 0) totalPower += delivered;
      }
    }

    if (sourceVoltage == 0.0) {
      for (final c in comps) {
        if (c.type == CircuitComponentType.acSource) {
          sourceVoltage = c.value.abs();
          break;
        }
      }
    }

    final req = (sourceVoltage > 1e-9 && totalCurrent > 1e-9)
        ? sourceVoltage / totalCurrent
        : double.infinity;

    final steps = _buildCalculationSteps(
      doc: doc,
      topo: topo,
      sol: sol,
      branches: branches,
      sourceVoltage: sourceVoltage,
      totalCurrent: totalCurrent,
      req: req,
      totalPower: totalPower,
    );

    return CircuitDcResult(
      converged: converged,
      nodeVoltages: nodeVoltages,
      pointVoltages: pointVoltages,
      branches: branches,
      totalCurrent: totalCurrent,
      equivalentResistance: req,
      totalPower: totalPower,
      sourceVoltage: sourceVoltage,
      groundPoint: topo.groundPoint,
      steps: steps,
      warnings: warnings,
    );
  }

  /// Runs a Backward-Euler time-domain transient simulation producing zero-copy
  /// `Float64List` waveforms for all components and named nodes.
  CircuitTransientResult solveTransient(
    CircuitDocument doc, {
    double duration = 0.4,
    int steps = 200,
  }) {
    final safeSteps = steps.clamp(16, 2000);
    final safeDuration = duration.clamp(0.001, 20.0);
    final dt = safeDuration / safeSteps;
    final comps = doc.components;

    final timeAxis = Float64List(safeSteps);
    final branchCurrents = <String, Float64List>{};
    final branchVoltages = <String, Float64List>{};
    final channelColors = <String, String>{};
    final channelLabels = <String, String>{};

    for (final c in comps) {
      if (c.type == CircuitComponentType.ground) continue;
      branchCurrents[c.id] = Float64List(safeSteps);
      branchVoltages[c.id] = Float64List(safeSteps);
      channelColors[c.id] = c.colorHex;
      channelLabels[c.id] = c.displayName;
    }

    final nodeVoltages = <String, Float64List>{
      for (final name in doc.namedNodes.keys) name: Float64List(safeSteps),
    };

    if (comps.isEmpty) {
      return CircuitTransientResult(
        timeAxis: timeAxis,
        duration: safeDuration,
        dt: dt,
        branchCurrents: branchCurrents,
        branchVoltages: branchVoltages,
        nodeVoltages: nodeVoltages,
        channelColors: channelColors,
        channelLabels: channelLabels,
      );
    }

    final topo = _buildTopology(doc);
    // Initial state: uncharged capacitors (0V), zero inductor current (0A)
    final capVoltages = <String, double>{
      for (final c in comps)
        if (c.type == CircuitComponentType.capacitor) c.id: 0.0,
    };
    final indCurrents = <String, double>{
      for (final c in comps)
        if (c.type == CircuitComponentType.inductor) c.id: 0.0,
    };
    final diodeStates = <String, bool>{
      for (final c in comps)
        if (c.type == CircuitComponentType.diode ||
            c.type == CircuitComponentType.led)
          c.id: true,
    };

    for (var s = 0; s < safeSteps; s++) {
      final t = s * dt;
      timeAxis[s] = t;

      _MnaSolution? sol;
      for (var iter = 0; iter < 12; iter++) {
        sol = _solveLinearMna(
          topo: topo,
          comps: comps,
          diodeConducting: diodeStates,
          timeSec: t,
          isTransient: true,
          dt: dt,
          capPrevVoltages: capVoltages,
          indPrevCurrents: indCurrents,
        );
        if (sol == null) break;
        var changed = false;
        for (final c in comps) {
          if (c.type != CircuitComponentType.diode &&
              c.type != CircuitComponentType.led) {
            continue;
          }
          final vd =
              sol.voltageAt(topo.netOf(c.p1)) - sol.voltageAt(topo.netOf(c.p2));
          final nowOn = vd >= c.value - 1e-4;
          if (nowOn != (diodeStates[c.id] ?? true)) {
            diodeStates[c.id] = nowOn;
            changed = true;
          }
        }
        if (!changed) break;
      }

      if (sol == null) continue;

      final stepBranches = _extractBranches(
        topo: topo,
        comps: comps,
        sol: sol,
        diodeConducting: diodeStates,
        isTransient: true,
        dt: dt,
        capPrevVoltages: capVoltages,
        indPrevCurrents: indCurrents,
      );

      for (final c in comps) {
        final b = stepBranches[c.id];
        if (b == null) continue;
        branchCurrents[c.id]?[s] = b.current;
        branchVoltages[c.id]?[s] = b.voltageDrop;
        if (c.type == CircuitComponentType.capacitor) {
          capVoltages[c.id] = b.voltageDrop;
        } else if (c.type == CircuitComponentType.inductor) {
          indCurrents[c.id] = b.current;
        }
      }

      for (final entry in doc.namedNodes.entries) {
        nodeVoltages[entry.key]?[s] = sol.voltageAt(topo.netOf(entry.value));
      }
    }

    return CircuitTransientResult(
      timeAxis: timeAxis,
      duration: safeDuration,
      dt: dt,
      branchCurrents: branchCurrents,
      branchVoltages: branchVoltages,
      nodeVoltages: nodeVoltages,
      channelColors: channelColors,
      channelLabels: channelLabels,
    );
  }

  /// Sweeps a component's primary value across `[from, to]` in [steps] steps
  /// and records zero-copy `Float64List` response curves.
  CircuitSweepResult sweepParameter(
    CircuitDocument doc, {
    required String componentId,
    required double from,
    required double to,
    int steps = 25,
    String? probeId,
  }) {
    final target = doc.byId(componentId);
    if (target == null) {
      throw ArgumentError('Component "$componentId" not found for sweep.');
    }
    final count = steps.clamp(2, 200);
    final paramVals = Float64List(count);
    final probeCurr = Float64List(count);
    final totalCurr = Float64List(count);
    final totalPwr = Float64List(count);
    final resolvedProbe = probeId ?? componentId;

    final clone = doc.clone();
    for (var i = 0; i < count; i++) {
      final frac = i / (count - 1);
      final v = from + (to - from) * frac;
      paramVals[i] = v;
      clone.upsert(target.copyWith(value: v));
      final dc = solveDc(clone);
      totalCurr[i] = dc.totalCurrent;
      totalPwr[i] = dc.totalPower;
      probeCurr[i] = (dc.branch(resolvedProbe)?.current ?? 0.0).abs();
    }

    return CircuitSweepResult(
      componentId: componentId,
      probeId: resolvedProbe,
      parameterValues: paramVals,
      probeCurrents: probeCurr,
      totalCurrents: totalCurr,
      totalPowers: totalPwr,
      unit: target.type.defaultUnit,
    );
  }

  _Topology _buildTopology(CircuitDocument doc) {
    final pointSet = <GridPoint>{};
    for (final c in doc.components) {
      pointSet.add(c.p1);
      if (!c.type.isOneTerminal) pointSet.add(c.p2);
    }
    for (final p in doc.namedNodes.values) {
      pointSet.add(p);
    }

    // Choose ground reference point:
    // 1. Explicit ground component
    // 2. Negative terminal (`p2`) of first DC or AC voltage source
    // 3. Fallback: first point
    GridPoint? groundPoint;
    for (final c in doc.components) {
      if (c.type == CircuitComponentType.ground) {
        groundPoint = c.p1;
        break;
      }
    }
    if (groundPoint == null) {
      for (final c in doc.components) {
        if (c.type == CircuitComponentType.dcSource ||
            c.type == CircuitComponentType.acSource) {
          groundPoint = c.p2;
          break;
        }
      }
    }
    groundPoint ??=
        pointSet.isNotEmpty ? pointSet.first : const GridPoint(0, 0);

    // Every distinct GridPoint is its own MNA node (wires are modeled as tiny
    // 1e-4 Ω resistors so every wire segment has an exact branch current for
    // glowing electron flow animation without risking singular wire loops!).
    final pointToNet = <GridPoint, int>{};
    pointToNet[groundPoint] = 0;
    var nextId = 1;
    final sortedPoints = pointSet.toList()
      ..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
    for (final pt in sortedPoints) {
      pointToNet.putIfAbsent(pt, () => nextId++);
    }

    return _Topology(
      allPoints: sortedPoints,
      pointToNet: pointToNet,
      netCount: nextId,
      groundPoint: groundPoint,
    );
  }

  _MnaSolution? _solveLinearMna({
    required _Topology topo,
    required List<CircuitComponent> comps,
    required Map<String, bool> diodeConducting,
    required double timeSec,
    required bool isTransient,
    double dt = 0.002,
    Map<String, double> capPrevVoltages = const {},
    Map<String, double> indPrevCurrents = const {},
  }) {
    final nNodes = topo.netCount - 1; // excluding ground (net 0)
    final vSources = <CircuitComponent>[
      for (final c in comps)
        if (c.type == CircuitComponentType.dcSource ||
            c.type == CircuitComponentType.acSource)
          c,
    ];
    final dim = nNodes + vSources.length;
    if (dim == 0) {
      return _MnaSolution(
        nodeVoltages: Float64List(topo.netCount),
        vSourceCurrents: const {},
      );
    }

    final a = List.generate(dim, (_) => Float64List(dim));
    final z = Float64List(dim);

    // Tiny Gmin conductance to ground to prevent singular floating subcircuits
    for (var i = 0; i < nNodes; i++) {
      a[i][i] += _gMin;
    }

    void stampConductance(int n1, int n2, double g) {
      if (n1 > 0) a[n1 - 1][n1 - 1] += g;
      if (n2 > 0) a[n2 - 1][n2 - 1] += g;
      if (n1 > 0 && n2 > 0) {
        a[n1 - 1][n2 - 1] -= g;
        a[n2 - 1][n1 - 1] -= g;
      }
    }

    // Current entering n2 and leaving n1 (conventional current from n1 -> n2)
    void stampCurrent(int n1, int n2, double iVal) {
      if (n1 > 0) z[n1 - 1] -= iVal;
      if (n2 > 0) z[n2 - 1] += iVal;
    }

    var vIdx = 0;
    for (final c in comps) {
      final n1 = topo.netOf(c.p1);
      final n2 = topo.netOf(c.p2);

      switch (c.type) {
        case CircuitComponentType.ground:
          break;

        case CircuitComponentType.wire:
          stampConductance(n1, n2, 1.0 / _wireResistance);

        case CircuitComponentType.resistor:
        case CircuitComponentType.lamp:
          final r = math.max(1e-4, c.value.abs());
          stampConductance(n1, n2, 1.0 / r);

        case CircuitComponentType.switchComp:
          final r = c.closed ? _switchClosedR : _switchOpenR;
          stampConductance(n1, n2, 1.0 / r);

        case CircuitComponentType.currentSource:
          stampCurrent(n1, n2, c.value);

        case CircuitComponentType.capacitor:
          if (!isTransient) {
            stampConductance(n1, n2, 1.0 / _capDcR);
          } else {
            final farads = math.max(1e-12, c.value.abs() * 1e-6);
            final geq = farads / dt;
            final vPrev = capPrevVoltages[c.id] ?? 0.0;
            // I = geq * (V - Vprev) = geq * V - geq * Vprev
            stampConductance(n1, n2, geq);
            stampCurrent(n1, n2, -geq * vPrev);
          }

        case CircuitComponentType.inductor:
          if (!isTransient) {
            stampConductance(n1, n2, 1.0 / _indDcR);
          } else {
            final henrys = math.max(1e-9, c.value.abs() * 1e-3);
            final geq = dt / henrys;
            final iPrev = indPrevCurrents[c.id] ?? 0.0;
            // I = Iprev + geq * V
            stampConductance(n1, n2, geq);
            stampCurrent(n1, n2, iPrev);
          }

        case CircuitComponentType.diode:
        case CircuitComponentType.led:
          final isOn = diodeConducting[c.id] ?? true;
          if (isOn) {
            final g = 1.0 / _diodeOnR;
            // I = (V - Vf) / Ron = g*V - g*Vf
            stampConductance(n1, n2, g);
            stampCurrent(n1, n2, -g * c.value);
          } else {
            stampConductance(n1, n2, 1.0 / _diodeOffR);
          }

        case CircuitComponentType.dcSource:
        case CircuitComponentType.acSource:
          final row = nNodes + vIdx;
          if (n1 > 0) {
            a[n1 - 1][row] += 1.0;
            a[row][n1 - 1] += 1.0;
          }
          if (n2 > 0) {
            a[n2 - 1][row] -= 1.0;
            a[row][n2 - 1] -= 1.0;
          }
          // Tiny internal series resistance (1e-6 Ω) stabilizes parallel ideal sources
          a[row][row] -= 1e-6;
          double vVal = c.value;
          if (c.type == CircuitComponentType.acSource) {
            final phaseRad = c.phaseDeg * math.pi / 180.0;
            vVal = isTransient
                ? c.value *
                    math.sin(2.0 * math.pi * c.frequency * timeSec + phaseRad)
                : c.value * math.cos(phaseRad);
          }
          z[row] = vVal;
          vIdx++;
      }
    }

    final x = _gaussianElimination(a, z);
    if (x == null) return null;

    final voltages = Float64List(topo.netCount);
    for (var i = 0; i < nNodes; i++) {
      voltages[i + 1] = x[i];
    }

    final vCurrents = <String, double>{};
    for (var i = 0; i < vSources.length; i++) {
      // MNA row sign convention: x[nNodes + i] is current leaving p1 into the source
      // (i.e. flowing p1 -> p2 inside the source). So conventional current p1 -> p2 = x[...].
      vCurrents[vSources[i].id] = x[nNodes + i];
    }

    return _MnaSolution(nodeVoltages: voltages, vSourceCurrents: vCurrents);
  }

  Map<String, BranchSolution> _extractBranches({
    required _Topology topo,
    required List<CircuitComponent> comps,
    required _MnaSolution sol,
    required Map<String, bool> diodeConducting,
    required bool isTransient,
    double dt = 0.002,
    Map<String, double> capPrevVoltages = const {},
    Map<String, double> indPrevCurrents = const {},
  }) {
    final out = <String, BranchSolution>{};
    for (final c in comps) {
      if (c.type == CircuitComponentType.ground) continue;
      final v1 = sol.voltageAt(topo.netOf(c.p1));
      final v2 = sol.voltageAt(topo.netOf(c.p2));
      final dv = v1 - v2;

      double current = 0.0;
      var conducting = true;

      switch (c.type) {
        case CircuitComponentType.ground:
          break;
        case CircuitComponentType.wire:
          current = dv / _wireResistance;
        case CircuitComponentType.resistor:
        case CircuitComponentType.lamp:
          current = dv / math.max(1e-4, c.value.abs());
        case CircuitComponentType.switchComp:
          conducting = c.closed;
          current = dv / (c.closed ? _switchClosedR : _switchOpenR);
        case CircuitComponentType.currentSource:
          current = c.value;
        case CircuitComponentType.capacitor:
          if (!isTransient) {
            current = dv / _capDcR;
          } else {
            final farads = math.max(1e-12, c.value.abs() * 1e-6);
            current = (farads / dt) * (dv - (capPrevVoltages[c.id] ?? 0.0));
          }
        case CircuitComponentType.inductor:
          if (!isTransient) {
            current = dv / _indDcR;
          } else {
            final henrys = math.max(1e-9, c.value.abs() * 1e-3);
            current = (indPrevCurrents[c.id] ?? 0.0) + (dt / henrys) * dv;
          }
        case CircuitComponentType.diode:
        case CircuitComponentType.led:
          conducting = diodeConducting[c.id] ?? false;
          current = conducting ? (dv - c.value) / _diodeOnR : dv / _diodeOffR;
        case CircuitComponentType.dcSource:
        case CircuitComponentType.acSource:
          current = sol.vSourceCurrents[c.id] ?? 0.0;
      }

      if (current.abs() < 1e-9) current = 0.0;
      final cleanDv = dv.abs() < 1e-9 ? 0.0 : dv;
      out[c.id] = BranchSolution(
        componentId: c.id,
        current: current,
        voltageDrop: cleanDv,
        power: cleanDv * current,
        v1: v1,
        v2: v2,
        conducting: conducting,
      );
    }
    return out;
  }

  /// Generates clean, real step-by-step KCL, Node Voltage, Ohm's Law, and
  /// Power/Req equations matching the circuit currently on the board.
  List<CalculationStep> _buildCalculationSteps({
    required CircuitDocument doc,
    required _Topology topo,
    required _MnaSolution sol,
    required Map<String, BranchSolution> branches,
    required double sourceVoltage,
    required double totalCurrent,
    required double req,
    required double totalPower,
  }) {
    final steps = <CalculationStep>[];

    // Step 1: KCL at interior resistive nodes (merging wire-connected nets visually)
    final uf = _UnionFind(topo.netCount);
    for (final c in doc.components) {
      if (c.type == CircuitComponentType.wire) {
        uf.union(topo.netOf(c.p1), topo.netOf(c.p2));
      }
    }
    final rootLabels = <int, String>{};
    for (final entry in doc.namedNodes.entries) {
      rootLabels[uf.find(topo.netOf(entry.value))] = entry.key;
    }
    final gndRoot = uf.find(0);
    rootLabels.putIfAbsent(gndRoot, () => '0V');

    final sourceRoots = <int>{gndRoot};
    for (final c in doc.components) {
      if (c.type == CircuitComponentType.dcSource ||
          c.type == CircuitComponentType.acSource) {
        sourceRoots.add(uf.find(topo.netOf(c.p1)));
        sourceRoots.add(uf.find(topo.netOf(c.p2)));
      }
    }

    final kclEqs = <CalculationEquation>[];
    final visitedRoots = <int>{};
    for (final pt in topo.allPoints) {
      final root = uf.find(topo.netOf(pt));
      if (sourceRoots.contains(root) || !visitedRoots.add(root)) continue;
      final nodeName = rootLabels[root] ?? 'N$root';
      final terms = <String>[];
      for (final c in doc.components) {
        if (c.type != CircuitComponentType.resistor &&
            c.type != CircuitComponentType.lamp) {
          continue;
        }
        final r1 = uf.find(topo.netOf(c.p1));
        final r2 = uf.find(topo.netOf(c.p2));
        if (r1 != root && r2 != root) continue;
        final other = r1 == root ? r2 : r1;
        final rText = _fmtCompact(c.value);
        if (other == gndRoot) {
          terms.add('(V_$nodeName)/$rText');
        } else if (sourceRoots.contains(other)) {
          final vKnown = sol.voltageAt(other);
          terms.add('(V_$nodeName - ${_fmtCompact(vKnown)})/$rText');
        } else {
          final otherName = rootLabels[other] ?? 'N$other';
          terms.add('(V_$nodeName - V_$otherName)/$rText');
        }
      }
      if (terms.isNotEmpty) {
        final vSolved = sol.voltageAt(topo.netOf(pt));
        kclEqs.add(CalculationEquation(
          expression:
              '$nodeName:  ${terms.join(' + ')} = 0   ⇒   V_$nodeName = ${_fmtCompact(vSolved)} V',
          colorHex: '#34D399',
        ));
      }
    }

    if (kclEqs.isEmpty) {
      // Simple series/single-loop circuit: show KVL / Node potentials
      final seenNodes = <int>{};
      for (final entry in doc.namedNodes.entries) {
        final root = uf.find(topo.netOf(entry.value));
        if (!seenNodes.add(root)) continue;
        final v = sol.voltageAt(topo.netOf(entry.value));
        kclEqs.add(CalculationEquation(
          expression: 'V_${entry.key} = ${_fmtCompact(v)} V',
          colorHex: '#38BDF8',
        ));
      }
    }

    if (kclEqs.isNotEmpty) {
      steps.add(CalculationStep(
        index: 1,
        titleEn: 'STEP 1 : KCL & NODE VOLTAGES',
        titleAr: 'الخطوة 1 : معادلات كيرشوف وجهود العقد (KCL)',
        equations: kclEqs,
      ));
    }

    // Step 2: Branch currents (Ohm's law / Diode / LED)
    final branchEqs = <CalculationEquation>[];
    for (final c in doc.components) {
      if (c.type == CircuitComponentType.wire ||
          c.type == CircuitComponentType.ground ||
          c.type == CircuitComponentType.dcSource ||
          c.type == CircuitComponentType.acSource) {
        continue;
      }
      final b = branches[c.id];
      if (b == null) continue;
      if (c.type == CircuitComponentType.resistor ||
          c.type == CircuitComponentType.lamp) {
        branchEqs.add(CalculationEquation(
          expression:
              'I(${c.displayName}) = ${_fmtCompact(b.voltageDrop.abs())}V / ${_fmtCompact(c.value)}Ω = ${_fmtCompact(b.current.abs())} A',
          colorHex: c.colorHex,
        ));
      } else if (c.type == CircuitComponentType.led ||
          c.type == CircuitComponentType.diode) {
        final stateStr = b.conducting ? 'ON' : 'OFF';
        branchEqs.add(CalculationEquation(
          expression:
              'I(${c.displayName}) = ${_fmtCompact(b.current.abs())} A  [$stateStr, ΔV = ${_fmtCompact(b.voltageDrop)}V]',
          colorHex: c.colorHex,
        ));
      } else if (c.type == CircuitComponentType.switchComp) {
        branchEqs.add(CalculationEquation(
          expression:
              '${c.displayName} [${c.closed ? "CLOSED" : "OPEN"}]  ⇒  I = ${_fmtCompact(b.current.abs())} A',
          colorHex: c.colorHex,
        ));
      } else {
        branchEqs.add(CalculationEquation(
          expression:
              '${c.displayName}: ΔV = ${_fmtCompact(b.voltageDrop)}V,  I = ${_fmtCompact(b.current.abs())} A',
          colorHex: c.colorHex,
        ));
      }
    }
    if (branchEqs.isNotEmpty) {
      steps.add(CalculationStep(
        index: steps.length + 1,
        titleEn: 'STEP ${steps.length + 1} : BRANCH CURRENTS (OHM\'S LAW)',
        titleAr: 'الخطوة ${steps.length + 1} : تيارات الفروع (قانون أوم)',
        equations: branchEqs,
      ));
    }

    // Step 3: Total Current, Equivalent Resistance & Total Power
    final finalEqs = <CalculationEquation>[
      CalculationEquation(
        expression: 'I_T = ${_fmtCompact(totalCurrent)} A',
        colorHex: '#34D399',
      ),
      if (req.isFinite)
        CalculationEquation(
          expression:
              'R_eq = V / I_T = ${_fmtCompact(sourceVoltage)} / ${_fmtCompact(totalCurrent)} = ${_fmtCompact(req)} Ω',
          colorHex: '#38BDF8',
        ),
      CalculationEquation(
        expression:
            'P = V × I_T = ${_fmtCompact(sourceVoltage)} × ${_fmtCompact(totalCurrent)} = ${_fmtCompact(totalPower)} W',
        colorHex: '#FBBF24',
      ),
    ];
    steps.add(CalculationStep(
      index: steps.length + 1,
      titleEn: 'STEP ${steps.length + 1} : EQUIVALENT RESISTANCE & POWER',
      titleAr: 'الخطوة ${steps.length + 1} : المقاومة المكافئة والقدرة الكلية',
      equations: finalEqs,
    ));

    return steps;
  }

  /// Dense Gaussian elimination with partial pivoting (`O(n^3)` — instant for
  /// schematic circuits with up to hundreds of nodes).
  static Float64List? _gaussianElimination(
    List<Float64List> a,
    Float64List b,
  ) {
    final n = b.length;
    final m = List.generate(n, (i) => Float64List.fromList(a[i]));
    final rhs = Float64List.fromList(b);

    for (var col = 0; col < n; col++) {
      var pivotRow = col;
      var maxAbs = m[col][col].abs();
      for (var row = col + 1; row < n; row++) {
        final v = m[row][col].abs();
        if (v > maxAbs) {
          maxAbs = v;
          pivotRow = row;
        }
      }
      if (maxAbs < 1e-15) return null;

      if (pivotRow != col) {
        final tmpRow = m[col];
        m[col] = m[pivotRow];
        m[pivotRow] = tmpRow;
        final tmpVal = rhs[col];
        rhs[col] = rhs[pivotRow];
        rhs[pivotRow] = tmpVal;
      }

      final pivot = m[col][col];
      for (var row = col + 1; row < n; row++) {
        final factor = m[row][col] / pivot;
        if (factor == 0.0) continue;
        m[row][col] = 0.0;
        for (var k = col + 1; k < n; k++) {
          m[row][k] -= factor * m[col][k];
        }
        rhs[row] -= factor * rhs[col];
      }
    }

    final x = Float64List(n);
    for (var row = n - 1; row >= 0; row--) {
      var sum = rhs[row];
      for (var k = row + 1; k < n; k++) {
        sum -= m[row][k] * x[k];
      }
      x[row] = sum / m[row][row];
      if (!x[row].isFinite) return null;
    }
    return x;
  }

  static String _fmtCompact(double v) {
    if (!v.isFinite) return '∞';
    if (v.abs() < 1e-6) return '0';
    if ((v - v.roundToDouble()).abs() < 1e-3) return '${v.round()}';
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }
}

class _Topology {
  const _Topology({
    required this.allPoints,
    required this.pointToNet,
    required this.netCount,
    required this.groundPoint,
  });

  final List<GridPoint> allPoints;
  final Map<GridPoint, int> pointToNet;
  final int netCount;
  final GridPoint groundPoint;

  int netOf(GridPoint p) => pointToNet[p] ?? 0;
}

class _MnaSolution {
  const _MnaSolution({
    required this.nodeVoltages,
    required this.vSourceCurrents,
  });

  final Float64List nodeVoltages;
  final Map<String, double> vSourceCurrents;

  double voltageAt(int netId) =>
      (netId >= 0 && netId < nodeVoltages.length) ? nodeVoltages[netId] : 0.0;
}

class _UnionFind {
  _UnionFind(int n) : _parent = List<int>.generate(n, (i) => i);
  final List<int> _parent;

  int find(int x) {
    while (_parent[x] != x) {
      _parent[x] = _parent[_parent[x]];
      x = _parent[x];
    }
    return x;
  }

  void union(int a, int b) {
    final ra = find(a);
    final rb = find(b);
    if (ra != rb) _parent[rb] = ra;
  }
}

double _round(double v, int places) {
  if (!v.isFinite) return 0.0;
  final p = math.pow(10, places).toDouble();
  return (v * p).roundToDouble() / p;
}
