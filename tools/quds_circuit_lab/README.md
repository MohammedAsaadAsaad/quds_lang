# Quds Circuit Lab (`QudsCircuitKernel`)

A complete standalone interactive electrical circuit simulator and SPICE/MNA workbench built **100% on top of `QudsKernel`, `QudsFlutterKernel`, and `QudsEditorEngine`** — with zero modifications to Quds core, `quds:*` SDKs, or `Quds Player`.

## Highlights
- **Real MNA + Nonlinear Diode + Transient SPICE-like Solver** (`lib/kernel/circuit_solver.dart`):
  - DC Operating Point (`solveDC`): exact node voltages, branch currents, power, equivalent resistance, and auto-generated step-by-step KCL / Ohm's Law / Power derivations.
  - Nonlinear Newton-Raphson diode & LED model (forward conduction, reverse blocking, luminous glow proportional to current).
  - Backward-Euler Time-Domain Transient solver (`solveTransient`): real `Float64List` waveforms stored zero-copy inside `QudsKernel.handles` for AC sources, RC charging, RLC ringing, and diode rectifiers.
  - Parameter Sweep (`sweep`): sweeps any component value across `[from..to]` to plot current and power curves.
- **Bidirectional Visual ↔ Quds 1.2 Code Workbench**:
  - Drag-and-drop components from the palette onto the 60 FPS blueprint schematic canvas, draw wires, stretch terminal endpoints with magnetic grid snapping, toggle switches live, and edit values/colors/polarity in the live Inspector — clean Quds 1.2 code updates automatically!
  - Edit or script circuits directly in the embedded Quds Code Editor (`QudsEditorEngine.fromKernel`) with live syntax highlighting, autocomplete for `host:circuit` & `host:kernel`, diagnostics, console output, and `quds_kernel.json` schema export.
- **Two-Level Extensibility Proof**:
  - **Level 1 (Native Host Kernel Widgets)**: `circuit:board`, `circuit:scope` (zero-copy `Float64List` painter), `circuit:equations`.
  - **Level 2 (Pure-Quds Package Widgets)**: Live `QudsKernelHostView` plugin tab running `ui.defineWidget("circuit:kpi_card", ...)` side-by-side with native kernel widgets!

## Running & Testing

```bash
flutter test
flutter run
flutter build apk --release --target-platform android-arm64
```
