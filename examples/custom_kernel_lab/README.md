# Quds Signal Lab — Standalone Extensible Host Kernel Example

This standalone reference demonstrates how specialized projects (such as a **MATLAB / Simulink workbench**, **CAD editor**, **circuit simulator**, or **medical instrumentation app**) embed Quds **without modifying Quds core, `quds:*` SDKs, or `Quds Player`**.

## Two-Level Extensibility Architecture

### Level 1 — Standalone Project Host Kernel (`QudsKernel` + `QudsFlutterKernel`)
- **`kernel/signal_kernel.dart`** builds an isolated `QudsKernel` (`quds_signal_lab` v1.0.0) with:
  - Custom domain modules (`host:signal`, `host:signal_ui`) + built-in reflection (`host:kernel`).
  - **Zero-copy opaque handles** (`QudsHostHandle` / `QudsHostHandleStore`): native `Float64List` waveforms stay in host memory and pass across Quds DSP calls and into native Flutter painters with zero JSON serialization overhead.
  - **Manifest kernel targeting**: `.qapp` packages targeting this host specify `"targetKernel": "quds_signal_lab"` and `"minKernelVersion": "1.0.0"`.
  - **Isolated `.qapp` RPC bridge**: `QappIsolatedRunner.spawn(..., kernel: myKernel)` automatically exposes every custom kernel module inside an isolated Dart `Isolate` worker with full audit logging and capability enforcement.
  - **Exportable IDE Schema (`quds_kernel.json`)**: `kernel.toSchema().toJsonString()` produces `quds_kernel.json`. Any workspace containing `quds_kernel.json` automatically gets autocomplete, hover docs, custom widget completions, and clean static analysis in `QudsEditorEngine` and **Quds IDE**.
- **`flutter_host/signal_kernel_flutter.dart`** pairs the kernel with `QudsFlutterKernel` & `QudsWidgetRegistry`:
  - Registers native Flutter widgets (`signal:scope`, `signal:split_pane`) via `QudsWidgetContext`, supporting zero-copy `ctx.resolveHandle<SignalBuffer>('signal')`, nested Quds children (`ctx.renderChildren()`), action dispatch (`ctx.dispatch(...)`), and declarative `fallback` nodes when a widget isn't available on a host.
  - Mounts scripts directly with the drop-in `QudsKernelHostView` widget.

### Level 2 — Pure-Quds Package Custom Display Widgets (`ui.defineWidget` / `ui.widget`)
- **`widgets/meter_widget.quds`** defines a reusable `"lab:meter_card"` display widget in **100% pure Quds** using `ui.defineWidget(...)`.
- **`scripts/signal_dashboard.quds`** uses BOTH levels side-by-side:
  - Native kernel widgets (`sui.oscilloscope(...)`, `sui.splitPane(...)`)
  - Pure-Quds package widgets (`ui.widget("lab:meter_card", ...)`)

## Exporting `quds_kernel.json`

```dart
final kernel = createSignalLabKernel();
final jsonText = kernel.toSchema().toJsonString();
```
