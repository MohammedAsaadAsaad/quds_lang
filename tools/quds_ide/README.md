# Quds IDE (`v2.9.0`)

The official cross-platform development environment for **Quds 1.2** — **100% written in Quds** (`tools/quds_ide/lib/*.quds`) and bundled inside the **Quds Desktop Installer (`v2.1.0`)**.

## Key Features (`v2.5` + `v2.6` + `v2.7` + `v2.8`)

### Next-Gen Visual Builders, Data/API Studios & Live Delivery (`v2.8`)
- **Visual `quds:ui` Layout Builder:** Drag-and-drop / click-to-compose `ui.card`, `ui.stat`, `ui.chart`, `ui.button`, and `ui.input` screens with Mobile/Desktop preview frame, live Property Inspector, and synced Quds 1.2 code generation.
- **Visual 3D Scene & Level Editor (`quds:engine3d`):** Multi-object 3D viewport with floor grid, XYZ gizmo, Scene Hierarchy, live Position/Scale sliders, and `.quds` scene export.
- **Live Data & Table Studio (`quds:table` / CSV):** Interactive sortable/filterable DataGrid with instant bar chart visualization and CSV export.
- **API Collections & Live REST Studio:** Auto-discovers `@web.get`/`@web.post` routes across the workspace with JSON request/response tester and latency telemetry.
- **Smart Refactoring Engine (`Ctrl+.` & `Shift+Alt+O`):** Extract Function, Extract Variable, and Organize Imports (`use quds:*` / `package:*` / local).
- **Interactive Quds 1.2 Docs & Live Playground:** Searchable syntax & SDK encyclopedia with 1-click live execution inside `QudsSession`.
- **Git Branches & 3-Way Merge Conflict Resolver:** Branch switching/creation plus visual `<<<<<<< / ======= / >>>>>>>` hunk resolver (*Accept Current / Incoming / Both*).
- **Deterministic `.qreplay` Replay Studio:** Frame-by-frame timeline scrubber, Frame A vs Frame B state diffing, and `.qreplay` export.
- **One-Click LAN QR Deploy (Quds Player) & CodePush OTA:** Instant QR code for Android Quds Player + Ed25519-signed CodePush OTA release panel.
- **Zen Mode (`Ctrl+Shift+Z`), 4 Saved Workspace Layouts & Searchable Keybindings Editor.**

### Authentic VS Code-Class Editor, Real Git, Test Explorer, Shader Lab & AI Copilot (`v2.5`–`v2.7`)
- **6 Pro Themes & Visual Settings UI (`Ctrl+,`):** VS Code Dark+, Quds Midnight, VS Code Light+, Tokyo Night, Catppuccin Mocha, High Contrast; Command Palette (`Ctrl+Shift+P`/`F1`); Peek Definition & References (`Alt+F12`); Back/Forward Nav (`Alt+←`/`→`); Bookmarks (`Ctrl+Alt+K`), `TODO/FIXME` Scanner & Overview Ruler; Tab Pinning & Context Actions; Split Editor (`Ctrl+\`), Lossless Folding, Rainbow Brackets, Inlay Hints, Lightbulb (`Ctrl+.`), Multi-Occurrence (`Ctrl+D`), Rename (`F2`), and Global Search/Replace.
- **Real Git + LCS Diff Viewer, Interactive Test Explorer, Integrated Shell & Tasks Runner, Side-by-Side Live Preview (`Ctrl+Shift+V`), Visual Debugger, Quds REPL, Live Shader & UV Material Lab, Qapp Studio & Manifest Inspector, Dependency Graph, Quds AI Copilot, 3D `.obj` & Image Inspector, Profiler & Capability Audit Log, and 13 Templates.**

## Build & Run

```sh
cd tools/quds_ide
dart run ../../bin/quds.dart build
flutter run --target .dart_tool/quds/out/lib/main.dart
```

## Run Tests

```sh
cd tools/quds_ide
flutter test
```
