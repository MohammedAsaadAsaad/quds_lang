import 'package:flutter/foundation.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

import 'circuit_model.dart';
import 'circuit_presets.dart';
import 'circuit_solver.dart';

/// Result of interpreting a Quds circuit script inside [QudsCircuitKernelHost].
class CircuitScriptRunReport {
  const CircuitScriptRunReport({
    required this.succeeded,
    required this.printedLines,
    required this.elapsedMs,
    this.error,
  });

  final bool succeeded;
  final List<String> printedLines;
  final int elapsedMs;
  final String? error;
}

/// Complete standalone host kernel controller built **100% on top of `QudsKernel`**.
///
/// Owns:
/// - The live [CircuitDocument] (editable visually via drag-and-drop OR by
///   interpreting Quds code!)
/// - The pure-Dart SPICE/MNA [CircuitSolver]
/// - Zero-copy [QudsHostHandle]s for DC results, Transient `Float64List`
///   waveforms, and Parameter Sweep curves
/// - Bidirectional sync: visual edits update [qudsSource], and editing &
///   running [qudsSource] updates the live schematic!
class QudsCircuitKernelHost extends ChangeNotifier {
  QudsCircuitKernelHost({
    CircuitSolver solver = const CircuitSolver(),
  }) : _solver = solver {
    _kernel = _buildKernel();
    _dcResult = _solver.solveDc(document);
  }

  final CircuitSolver _solver;
  final CircuitDocument document = CircuitDocument();

  late final QudsKernel _kernel;
  QudsKernel get kernel => _kernel;

  late CircuitDcResult _dcResult;
  CircuitDcResult get dcResult => _dcResult;

  CircuitTransientResult? _transientResult;
  CircuitTransientResult? get transientResult => _transientResult;

  CircuitSweepResult? _sweepResult;
  CircuitSweepResult? get sweepResult => _sweepResult;

  QudsHostHandle? _lastDcHandle;
  QudsHostHandle? get lastDcHandle => _lastDcHandle;

  QudsHostHandle? _lastTransientHandle;
  QudsHostHandle? get lastTransientHandle => _lastTransientHandle;

  QudsHostHandle? _lastSweepHandle;
  QudsHostHandle? get lastSweepHandle => _lastSweepHandle;

  String _qudsSource = '';
  String get qudsSource => _qudsSource;

  String? _selectedComponentId;
  String? get selectedComponentId => _selectedComponentId;

  CircuitComponent? get selectedComponent => _selectedComponentId == null
      ? null
      : document.byId(_selectedComponentId!);

  bool _simulationRunning = true;
  bool get simulationRunning => _simulationRunning;

  bool _electronFlow = true;
  bool get electronFlow => _electronFlow;

  bool _showVoltages = true;
  bool get showVoltages => _showVoltages;

  bool _showCurrents = true;
  bool get showCurrents => _showCurrents;

  String _activePresetId = 'wheatstone_bridge';
  String get activePresetId => _activePresetId;

  CircuitScriptRunReport _lastReport = const CircuitScriptRunReport(
    succeeded: true,
    printedLines: [],
    elapsedMs: 0,
  );
  CircuitScriptRunReport get lastReport => _lastReport;

  final List<CircuitDocument> _undoStack = [];
  final List<CircuitDocument> _redoStack = [];
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  /// Creates a [QudsEditorEngine] pre-bound to this kernel's custom modules
  /// (`host:circuit`, `host:circuit_ui`, `host:kernel`) and custom widgets!
  QudsEditorEngine createEditorEngine() => QudsEditorEngine.fromKernel(_kernel);

  /// Exports `quds_kernel.json` for Quds IDE / external tools.
  String exportSchemaJson() => _kernel.toSchema().toJsonString();

  // --- View & simulation toggles ---

  void setSimulationRunning(bool running) {
    if (_simulationRunning == running) return;
    _simulationRunning = running;
    notifyListeners();
  }

  void setElectronFlow(bool value) {
    if (_electronFlow == value) return;
    _electronFlow = value;
    notifyListeners();
  }

  void setShowVoltages(bool value) {
    if (_showVoltages == value) return;
    _showVoltages = value;
    notifyListeners();
  }

  void setShowCurrents(bool value) {
    if (_showCurrents == value) return;
    _showCurrents = value;
    notifyListeners();
  }

  void selectComponent(String? id) {
    if (_selectedComponentId == id) return;
    _selectedComponentId = id;
    notifyListeners();
  }

  // --- Visual drag-and-drop editing (automatically updates solver + Quds code!) ---

  void _pushUndo() {
    _undoStack.add(document.clone());
    if (_undoStack.length > 40) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(document.clone());
    document.replaceFrom(_undoStack.removeLast());
    if (_selectedComponentId != null &&
        document.byId(_selectedComponentId!) == null) {
      _selectedComponentId = null;
    }
    _recomputeAfterVisualEdit();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(document.clone());
    document.replaceFrom(_redoStack.removeLast());
    _recomputeAfterVisualEdit();
  }

  /// Adds a new component snapped to the grid at [p1] -> [p2].
  CircuitComponent addComponentVisual(
    CircuitComponentType type,
    GridPoint p1,
    GridPoint p2, {
    double? value,
    String? colorHex,
    bool pushUndo = true,
  }) {
    if (pushUndo) _pushUndo();
    final id = document.nextIdFor(type);
    final comp = CircuitComponent(
      id: id,
      type: type,
      p1: p1,
      p2: type.isOneTerminal ? p1 : p2,
      value: value ?? type.defaultValue,
      colorHex: colorHex ?? type.defaultColorHex,
      probed: type == CircuitComponentType.resistor ||
          type == CircuitComponentType.capacitor ||
          type == CircuitComponentType.inductor ||
          type == CircuitComponentType.acSource,
    );
    document.upsert(comp);
    _selectedComponentId = id;
    _recomputeAfterVisualEdit();
    return comp;
  }

  void updateComponentVisual(
    CircuitComponent updated, {
    bool pushUndo = true,
  }) {
    if (pushUndo) _pushUndo();
    document.upsert(updated);
    _recomputeAfterVisualEdit();
  }

  void moveComponentVisual(
    String id,
    int dx,
    int dy, {
    bool pushUndo = true,
  }) {
    if (dx == 0 && dy == 0) return;
    if (pushUndo) _pushUndo();
    if (document.moveBy(id, dx, dy)) {
      _recomputeAfterVisualEdit();
    }
  }

  void moveTerminalVisual(
    String id, {
    required bool isFirstTerminal,
    required GridPoint target,
    bool pushUndo = true,
  }) {
    final comp = document.byId(id);
    if (comp == null) return;
    if (comp.type.isOneTerminal) {
      if (comp.p1 == target) return;
      if (pushUndo) _pushUndo();
      document.upsert(comp.copyWith(p1: target, p2: target));
      _recomputeAfterVisualEdit();
      return;
    }
    final other = isFirstTerminal ? comp.p2 : comp.p1;
    if (target == other) return;
    final current = isFirstTerminal ? comp.p1 : comp.p2;
    if (current == target) return;
    if (pushUndo) _pushUndo();
    document.upsert(
      isFirstTerminal ? comp.copyWith(p1: target) : comp.copyWith(p2: target),
    );
    _recomputeAfterVisualEdit();
  }

  void toggleSwitchVisual(String id) {
    final comp = document.byId(id);
    if (comp == null || comp.type != CircuitComponentType.switchComp) return;
    _pushUndo();
    document.upsert(comp.copyWith(closed: !comp.closed));
    _recomputeAfterVisualEdit();
  }

  void rotateSelected90() {
    final id = _selectedComponentId;
    if (id == null) return;
    _pushUndo();
    if (document.rotate90(id)) {
      _recomputeAfterVisualEdit();
    }
  }

  void flipSelected() {
    final id = _selectedComponentId;
    if (id == null) return;
    _pushUndo();
    if (document.flip(id)) {
      _recomputeAfterVisualEdit();
    }
  }

  void deleteComponentVisual(String id) {
    _pushUndo();
    if (document.remove(id)) {
      if (_selectedComponentId == id) _selectedComponentId = null;
      _recomputeAfterVisualEdit();
    }
  }

  void clearBoardVisual() {
    _pushUndo();
    document.clear();
    document.title = 'CUSTOM CIRCUIT';
    document.subtitle = 'Drag components from palette or write Quds code';
    _selectedComponentId = null;
    _sweepResult = null;
    _transientResult = null;
    _recomputeAfterVisualEdit();
  }

  /// Regenerates Quds code from the visual schematic without modifying the board.
  void syncCodeFromBoard() {
    _qudsSource = document.toQudsSource();
    notifyListeners();
  }

  void _recomputeAfterVisualEdit() {
    _solveDcInternal();
    _solveTransientInternalIfRelevant();
    _qudsSource = document.toQudsSource();
    notifyListeners();
  }

  // --- Quds Code -> Live Schematic & Simulation ---

  /// Loads a built-in preset by executing its pure Quds 1.2 source script!
  Future<CircuitScriptRunReport> loadPreset(CircuitPreset preset) async {
    _activePresetId = preset.id;
    _selectedComponentId = null;
    _sweepResult = null;
    _transientResult = null;
    _undoStack.clear();
    _redoStack.clear();
    return runQudsCode(preset.source, pushUndo: false);
  }

  bool _inScriptRun = false;
  bool _pendingExternalNotify = false;

  void _notifyExternalMutation({bool syncCode = false}) {
    if (_inScriptRun) return;
    if (syncCode) {
      _qudsSource = document.toQudsSource();
    }
    if (_pendingExternalNotify) return;
    _pendingExternalNotify = true;
    Future<void>.microtask(() {
      _pendingExternalNotify = false;
      notifyListeners();
    });
  }

  /// Interprets arbitrary Quds 1.2 [source] using this kernel's `host:circuit`
  /// module, updating the live visual schematic, zero-copy handles, and console.
  Future<CircuitScriptRunReport> runQudsCode(
    String source, {
    bool pushUndo = true,
  }) async {
    final sw = Stopwatch()..start();
    final backup = document.clone();
    final prevSweep = _sweepResult;
    final prevTrans = _transientResult;
    if (pushUndo) _pushUndo();

    _qudsSource = source;
    _sweepResult = null;
    _inScriptRun = true;

    final session = _kernel.createSession(allowTopLevelRebind: true);
    var ranExplicitSolve = false;
    var ranExplicitTransient = false;

    try {
      final result = await session.run(source, file: 'circuit.quds');
      sw.stop();

      if (!result.succeeded) {
        // Restore previous valid circuit if the edited script failed to parse/run
        document.replaceFrom(backup);
        _sweepResult = prevSweep;
        _transientResult = prevTrans;
        _lastReport = CircuitScriptRunReport(
          succeeded: false,
          printedLines: List<String>.from(result.printedLines),
          elapsedMs: sw.elapsedMilliseconds,
          error: '${result.error}',
        );
        notifyListeners();
        return _lastReport;
      }

      ranExplicitSolve = _lastDcHandle != null;
      ranExplicitTransient =
          _transientResult != null && !identical(_transientResult, prevTrans);
      if (!ranExplicitSolve ||
          _dcResult.branches.length !=
              document.components
                  .where((c) => c.type != CircuitComponentType.ground)
                  .length) {
        _solveDcInternal();
      }
      if (!ranExplicitTransient) {
        _solveTransientInternalIfRelevant();
      }
      if (_selectedComponentId != null &&
          document.byId(_selectedComponentId!) == null) {
        _selectedComponentId = null;
      }

      _lastReport = CircuitScriptRunReport(
        succeeded: true,
        printedLines: List<String>.from(result.printedLines),
        elapsedMs: sw.elapsedMilliseconds,
      );
      notifyListeners();
      return _lastReport;
    } finally {
      _inScriptRun = false;
      await session.dispose();
    }
  }

  /// Runs a fresh transient simulation manually (e.g., from Scope tab toolbar).
  void runTransientNow({double duration = 0.4, int steps = 200}) {
    _solveTransientInternal(duration: duration, steps: steps);
    notifyListeners();
  }

  /// Runs a parameter sweep manually on [componentId].
  void runSweepNow(
    String componentId, {
    required double from,
    required double to,
    int steps = 25,
    String? probeId,
  }) {
    final sw = _solver.sweepParameter(
      document,
      componentId: componentId,
      from: from,
      to: to,
      steps: steps,
      probeId: probeId,
    );
    _sweepResult = sw;
    if (_lastSweepHandle != null) _kernel.handles.release(_lastSweepHandle);
    _lastSweepHandle = _kernel.handles.put<CircuitSweepResult>(
      'CircuitSweep',
      sw,
      meta: {
        'componentId': componentId,
        'probeId': sw.probeId,
        'steps': sw.parameterValues.length,
      },
    );
    notifyListeners();
  }

  void _solveDcInternal() {
    _dcResult = _solver.solveDc(document);
    if (_lastDcHandle != null) _kernel.handles.release(_lastDcHandle);
    _lastDcHandle = _kernel.handles.put<CircuitDcResult>(
      'CircuitDcResult',
      _dcResult,
      meta: {
        'totalCurrent': _dcResult.totalCurrent,
        'totalPower': _dcResult.totalPower,
        'converged': _dcResult.converged,
      },
    );
  }

  void _solveTransientInternal({double duration = 0.4, int steps = 200}) {
    final tr = _solver.solveTransient(
      document,
      duration: duration,
      steps: steps,
    );
    _transientResult = tr;
    if (_lastTransientHandle != null) {
      _kernel.handles.release(_lastTransientHandle);
    }
    _lastTransientHandle = _kernel.handles.put<CircuitTransientResult>(
      'CircuitTransient',
      tr,
      meta: {
        'duration': tr.duration,
        'samples': tr.sampleCount,
      },
    );
  }

  void _solveTransientInternalIfRelevant() {
    final hasDynamic = document.components.any(
      (c) =>
          c.type == CircuitComponentType.acSource ||
          c.type == CircuitComponentType.capacitor ||
          c.type == CircuitComponentType.inductor,
    );
    _solveTransientInternal(
      duration: hasDynamic ? 0.45 : 0.2,
      steps: hasDynamic ? 200 : 100,
    );
  }

  // --- Standalone QudsKernel Definition ---

  QudsKernel _buildKernel() {
    final b = QudsKernelBuilder(
      'quds_circuit_lab',
      version: '1.0.0',
      description:
          'Standalone electrical circuit SPICE/MNA simulation & interactive schematic workbench kernel for Quds.',
    );

    b.capability(
      'circuit.sim',
      apiVersion: 1,
      description: 'Construct, modify, and simulate electrical circuits.',
    );

    b.defineModule(
      'host:circuit',
      (mod, ctx) {
        GridPoint requirePoint(Object? raw, String fnName, String argName) {
          final pt = document.resolveNode(raw);
          if (pt == null) {
            throw ArgumentError(
              '$fnName(): invalid schematic point for `$argName`: $raw. '
              'Pass a named node ("Top") or [x, y] grid coordinates.',
            );
          }
          return pt;
        }

        double asDouble(Object? v, double fallback) =>
            v is num ? v.toDouble() : fallback;

        int asInt(Object? v, int fallback) => v is num ? v.toInt() : fallback;

        String addTwoTerminal(
          CircuitComponentType type,
          List<Object?> pos,
          Map<String, Object?> named, {
          required String valueKey,
          double? defaultVal,
        }) {
          final id =
              '${named['id'] ?? (pos.isNotEmpty ? pos[0] : document.nextIdFor(type))}';
          final p1 = requirePoint(
            named['from'] ?? (pos.length > 1 ? pos[1] : null),
            type.codeName,
            'from',
          );
          final p2 = requirePoint(
            named['to'] ?? (pos.length > 2 ? pos[2] : null),
            type.codeName,
            'to',
          );
          final val = asDouble(
            named[valueKey] ??
                named['value'] ??
                (pos.length > 3 ? pos[3] : null),
            defaultVal ?? type.defaultValue,
          );
          final comp = CircuitComponent(
            id: id,
            type: type,
            p1: p1,
            p2: p2,
            value: val,
            frequency: asDouble(named['freq'] ?? named['frequency'], 5.0),
            phaseDeg: asDouble(named['phase'], 0.0),
            closed: named['closed'] != false,
            label: '${named['label'] ?? ''}',
            colorHex: '${named['color'] ?? type.defaultColorHex}',
            probed: named['probed'] == true,
          );
          document.upsert(comp);
          return id;
        }

        mod.function(
          'clear',
          (_, __, ___) {
            document.clear();
            return true;
          },
          capability: 'circuit.sim',
          signature: 'clear() -> bool',
          documentation:
              'Clears all components and named nodes from the schematic.',
        );

        mod.function(
          'title',
          (pos, named, _) {
            document.title =
                '${named['title'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            if (named['subtitle'] != null) {
              document.subtitle = '${named['subtitle']}';
            }
            return true;
          },
          signature: 'title(title: String, {subtitle?: String}) -> bool',
          documentation:
              'Sets the schematic title and optional subtitle banner.',
        );

        mod.function(
          'node',
          (pos, named, _) {
            final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final x = asInt(named['x'] ?? (pos.length > 1 ? pos[1] : 0), 0);
            final y = asInt(named['y'] ?? (pos.length > 2 ? pos[2] : 0), 0);
            document.defineNamedNode(name, GridPoint(x, y));
            return name;
          },
          capability: 'circuit.sim',
          signature: 'node(name: String, x: int, y: int) -> String',
          documentation:
              'Defines a named schematic grid point usable as `from`/`to` endpoints.',
        );

        mod.function(
          'battery',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.dcSource,
            pos,
            named,
            valueKey: 'voltage',
          ),
          capability: 'circuit.sim',
          signature:
              'battery(id: String, from: any, to: any, {voltage?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation: 'Adds a DC voltage source (`from` = `+`, `to` = `-`).',
        );

        mod.function(
          'acSource',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.acSource,
            pos,
            named,
            valueKey: 'voltage',
          ),
          capability: 'circuit.sim',
          signature:
              'acSource(id: String, from: any, to: any, {voltage?: double, freq?: double, phase?: double, color?: String, probed?: bool}) -> String',
          documentation: 'Adds an AC sinusoidal voltage source.',
        );

        mod.function(
          'currentSource',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.currentSource,
            pos,
            named,
            valueKey: 'current',
          ),
          capability: 'circuit.sim',
          signature:
              'currentSource(id: String, from: any, to: any, {current?: double, color?: String}) -> String',
          documentation:
              'Adds a DC current source driving current from `from` to `to`.',
        );

        mod.function(
          'resistor',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.resistor,
            pos,
            named,
            valueKey: 'ohms',
          ),
          capability: 'circuit.sim',
          signature:
              'resistor(id: String, from: any, to: any, {ohms?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation: 'Adds a resistor with resistance in Ohms.',
        );

        mod.function(
          'capacitor',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.capacitor,
            pos,
            named,
            valueKey: 'uF',
          ),
          capability: 'circuit.sim',
          signature:
              'capacitor(id: String, from: any, to: any, {uF?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation:
              'Adds a capacitor with capacitance in microfarads (µF).',
        );

        mod.function(
          'inductor',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.inductor,
            pos,
            named,
            valueKey: 'mH',
          ),
          capability: 'circuit.sim',
          signature:
              'inductor(id: String, from: any, to: any, {mH?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation:
              'Adds an inductor with inductance in millihenrys (mH).',
        );

        mod.function(
          'diode',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.diode,
            pos,
            named,
            valueKey: 'vf',
          ),
          capability: 'circuit.sim',
          signature:
              'diode(id: String, from: any, to: any, {vf?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation:
              'Adds a nonlinear silicon/ideal diode (`from` = anode, `to` = cathode).',
        );

        mod.function(
          'led',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.led,
            pos,
            named,
            valueKey: 'vf',
          ),
          capability: 'circuit.sim',
          signature:
              'led(id: String, from: any, to: any, {vf?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation:
              'Adds an interactive Light-Emitting Diode whose brightness scales with current.',
        );

        mod.function(
          'switchComp',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.switchComp,
            pos,
            named,
            valueKey: 'value',
          ),
          capability: 'circuit.sim',
          signature:
              'switchComp(id: String, from: any, to: any, {closed?: bool, label?: String, color?: String}) -> String',
          documentation: 'Adds an interactive SPST switch.',
        );

        mod.function(
          'lamp',
          (pos, named, _) => addTwoTerminal(
            CircuitComponentType.lamp,
            pos,
            named,
            valueKey: 'ohms',
          ),
          capability: 'circuit.sim',
          signature:
              'lamp(id: String, from: any, to: any, {ohms?: double, label?: String, color?: String, probed?: bool}) -> String',
          documentation:
              'Adds an incandescent lamp load whose thermal glow scales with power.',
        );

        mod.function(
          'wire',
          (pos, named, _) {
            final p1 = requirePoint(
              named['from'] ?? (pos.isNotEmpty ? pos[0] : null),
              'wire',
              'from',
            );
            final p2 = requirePoint(
              named['to'] ?? (pos.length > 1 ? pos[1] : null),
              'wire',
              'to',
            );
            final id =
                '${named['id'] ?? document.nextIdFor(CircuitComponentType.wire)}';
            document.upsert(CircuitComponent(
              id: id,
              type: CircuitComponentType.wire,
              p1: p1,
              p2: p2,
              value: 0.0,
              colorHex:
                  '${named['color'] ?? CircuitComponentType.wire.defaultColorHex}',
            ));
            return id;
          },
          capability: 'circuit.sim',
          signature:
              'wire(from: any, to: any, {id?: String, color?: String}) -> String',
          documentation:
              'Connects two schematic points with a low-resistance wire carrying animated current.',
        );

        mod.function(
          'ground',
          (pos, named, _) {
            final pt = requirePoint(
              named['at'] ?? (pos.isNotEmpty ? pos[0] : null),
              'ground',
              'at',
            );
            final id =
                '${named['id'] ?? document.nextIdFor(CircuitComponentType.ground)}';
            document.upsert(CircuitComponent(
              id: id,
              type: CircuitComponentType.ground,
              p1: pt,
              p2: pt,
              value: 0.0,
              colorHex: CircuitComponentType.ground.defaultColorHex,
            ));
            return id;
          },
          capability: 'circuit.sim',
          signature: 'ground(at: any, {id?: String}) -> String',
          documentation:
              'Places a 0V ground reference node at the specified point.',
        );

        mod.function(
          'setParam',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final val =
                asDouble(named['value'] ?? (pos.length > 1 ? pos[1] : 0), 0);
            final existing = document.byId(id);
            if (existing == null) return false;
            document.upsert(existing.copyWith(value: val));
            _notifyExternalMutation(syncCode: true);
            return true;
          },
          capability: 'circuit.sim',
          signature: 'setParam(id: String, value: double) -> bool',
          documentation:
              'Updates a component\'s primary value (Ohms, Volts, µF, mH).',
        );

        mod.function(
          'scaleSources',
          (pos, named, _) {
            final factor = asDouble(
                named['factor'] ?? (pos.isNotEmpty ? pos[0] : 1.0), 1.0);
            for (final c in document.components) {
              if (c.type == CircuitComponentType.dcSource ||
                  c.type == CircuitComponentType.acSource) {
                document.upsert(
                    c.copyWith(value: (c.value * factor).clamp(0.5, 240.0)));
              }
            }
            _notifyExternalMutation(syncCode: true);
            return true;
          },
          capability: 'circuit.sim',
          signature: 'scaleSources(factor: double) -> bool',
          documentation:
              'Scales all voltage sources in the active circuit by `factor`.',
        );

        mod.function(
          'toggleSwitch',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final existing = document.byId(id);
            if (existing == null ||
                existing.type != CircuitComponentType.switchComp) {
              return false;
            }
            document.upsert(existing.copyWith(closed: !existing.closed));
            _notifyExternalMutation(syncCode: true);
            return !existing.closed;
          },
          capability: 'circuit.sim',
          signature: 'toggleSwitch(id: String) -> bool',
          documentation:
              'Toggles an SPST switch open/closed and returns its new state.',
        );

        mod.function(
          'remove',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final removed = document.remove(id);
            if (removed) _notifyExternalMutation(syncCode: true);
            return removed;
          },
          capability: 'circuit.sim',
          signature: 'remove(id: String) -> bool',
          documentation: 'Removes a component by ID.',
        );

        mod.function(
          'solve',
          (_, __, ___) {
            _solveDcInternal();
            final summary = _dcResult.toQudsSummaryMap();
            summary['handle'] = _lastDcHandle;
            return summary;
          },
          capability: 'circuit.sim',
          signature: 'solve() -> Map',
          documentation:
              'Runs the MNA + nonlinear diode DC solver, stores a zero-copy handle, and returns totalCurrent, req, totalPower, nodes, and branches.',
        );

        mod.function(
          'currentOf',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final v = _dcResult.branch(id)?.current.abs() ?? 0.0;
            return double.parse(v.toStringAsFixed(4));
          },
          signature: 'currentOf(id: String) -> double',
          documentation:
              'Returns the magnitude of current (Amps) through component `id`.',
        );

        mod.function(
          'voltageOf',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final v = _dcResult.branch(id)?.voltageDrop ?? 0.0;
            return double.parse(v.toStringAsFixed(4));
          },
          signature: 'voltageOf(id: String) -> double',
          documentation:
              'Returns the voltage drop (Volts) across component `id`.',
        );

        mod.function(
          'powerOf',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final v = _dcResult.branch(id)?.power.abs() ?? 0.0;
            return double.parse(v.toStringAsFixed(4));
          },
          signature: 'powerOf(id: String) -> double',
          documentation:
              'Returns the power (Watts) dissipated/delivered by component `id`.',
        );

        mod.function(
          'nodeVoltage',
          (pos, named, _) {
            final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final v = _dcResult.nodeVoltages[name] ?? 0.0;
            return double.parse(v.toStringAsFixed(4));
          },
          signature: 'nodeVoltage(name: String) -> double',
          documentation:
              'Returns the solved potential (Volts) of a named node.',
        );

        mod.function(
          'simulateTransient',
          (pos, named, _) {
            final duration = asDouble(
              named['duration'] ?? (pos.isNotEmpty ? pos[0] : null),
              0.4,
            );
            final steps = asInt(
              named['steps'] ?? (pos.length > 1 ? pos[1] : null),
              200,
            );
            _solveTransientInternal(duration: duration, steps: steps);
            _notifyExternalMutation();
            return _lastTransientHandle;
          },
          capability: 'circuit.sim',
          signature:
              'simulateTransient({duration?: double, steps?: int}) -> Handle',
          documentation:
              'Runs a Backward-Euler time-domain simulation and returns a zero-copy Float64List waveform handle.',
        );

        mod.function(
          'sweep',
          (pos, named, _) {
            final id = '${named['id'] ?? (pos.isNotEmpty ? pos[0] : '')}';
            final from = asDouble(named['from'], 1.0);
            final to = asDouble(named['to'], 20.0);
            final steps = asInt(named['steps'], 20);
            final probeId = named['probeId'] as String?;
            final sw = _solver.sweepParameter(
              document,
              componentId: id,
              from: from,
              to: to,
              steps: steps,
              probeId: probeId,
            );
            _sweepResult = sw;
            if (_lastSweepHandle != null) {
              ctx.handles.release(_lastSweepHandle);
            }
            _lastSweepHandle = ctx.handles.put<CircuitSweepResult>(
              'CircuitSweep',
              sw,
              meta: {'componentId': id, 'steps': sw.parameterValues.length},
            );
            return <Object?, Object?>{
              'handle': _lastSweepHandle,
              'componentId': id,
              'steps': sw.parameterValues.length,
              'values': sw.parameterValues.toList(),
              'currents': sw.probeCurrents.toList(),
              'powers': sw.totalPowers.toList(),
            };
          },
          capability: 'circuit.sim',
          signature:
              'sweep(id: String, {from?: double, to?: double, steps?: int, probeId?: String}) -> Map',
          documentation:
              'Sweeps a component value across [from..to] and stores a zero-copy sweep curve handle.',
        );
      },
      description:
          'Interactive SPICE/MNA electrical circuit construction, DC/Transient solving, and parameter sweeps.',
    );

    b.defineModule(
      'host:circuit_ui',
      (mod, _) {
        mod.function(
          'board',
          (_, named, __) => <Object?, Object?>{
            'type': 'custom',
            'name': 'circuit:board',
            'props': <Object?, Object?>{
              'interactive': named['interactive'] != false,
              'height': named['height'] ?? 320.0,
            },
            'fallback': <Object?, Object?>{
              'type': 'card',
              'title': 'Circuit Schematic',
              'subtitle':
                  'Native circuit:board widget requires Quds Circuit Lab.',
            },
          },
          signature: 'board({interactive?: bool, height?: double}) -> Map',
          documentation:
              'Embeds the native interactive schematic canvas widget.',
        );

        mod.function(
          'scope',
          (_, named, __) => <Object?, Object?>{
            'type': 'custom',
            'name': 'circuit:scope',
            'props': <Object?, Object?>{
              'waveform': named['waveform'] ?? _lastTransientHandle,
              'sweep': named['sweep'] ?? _lastSweepHandle,
              'title': '${named['title'] ?? 'Oscilloscope'}',
              'height': named['height'] ?? 200.0,
            },
            'fallback': <Object?, Object?>{
              'type': 'card',
              'title': '${named['title'] ?? 'Oscilloscope'}',
              'subtitle':
                  'Native circuit:scope widget requires Quds Circuit Lab.',
            },
          },
          signature:
              'scope({waveform?: Handle, sweep?: Handle, title?: String, height?: double}) -> Map',
          documentation:
              'Embeds the zero-copy native oscilloscope reading Float64List waveforms directly from QudsKernel memory.',
        );

        mod.function(
          'equations',
          (_, named, __) => <Object?, Object?>{
            'type': 'custom',
            'name': 'circuit:equations',
            'props': <Object?, Object?>{
              'title': '${named['title'] ?? 'Calculation Steps'}',
            },
            'fallback': <Object?, Object?>{
              'type': 'card',
              'title': 'Calculation Steps',
              'subtitle': 'KCL / Ohm derivation panel.',
            },
          },
          signature: 'equations({title?: String}) -> Map',
          documentation:
              'Embeds the live step-by-step KCL & Ohm\'s law equation panel.',
        );
      },
      description:
          'Declarative UI builders for native Quds Circuit Lab Flutter widgets.',
    );

    b.widgetDescriptor(
      const QudsWidgetDescriptor(
        name: 'circuit:board',
        description:
            'Interactive drag-and-drop electrical schematic board with 60 FPS animated electron/current flow.',
        props: [
          QudsWidgetPropSpec(
              name: 'interactive', type: 'bool', defaultValue: true),
          QudsWidgetPropSpec(
              name: 'height', type: 'double', defaultValue: 320.0),
        ],
      ),
    );
    b.widgetDescriptor(
      const QudsWidgetDescriptor(
        name: 'circuit:scope',
        description:
            'Zero-copy multi-channel oscilloscope & parameter sweep plotter reading Float64List handles from QudsKernel.',
        props: [
          QudsWidgetPropSpec(
              name: 'waveform', type: 'Handle<CircuitTransient>'),
          QudsWidgetPropSpec(name: 'sweep', type: 'Handle<CircuitSweep>'),
          QudsWidgetPropSpec(
              name: 'title', type: 'String', defaultValue: 'Oscilloscope'),
          QudsWidgetPropSpec(
              name: 'height', type: 'double', defaultValue: 200.0),
        ],
      ),
    );
    b.widgetDescriptor(
      const QudsWidgetDescriptor(
        name: 'circuit:equations',
        description:
            'Step-by-step KCL, Node Voltage, Ohm\'s law, and Power calculation panel.',
        props: [
          QudsWidgetPropSpec(name: 'title', type: 'String'),
        ],
      ),
    );

    return b.build();
  }

  @override
  void dispose() {
    _kernel.dispose();
    super.dispose();
  }
}
