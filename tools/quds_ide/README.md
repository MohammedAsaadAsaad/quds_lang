# Quds IDE (`v2.6.0`)

The official cross-platform development environment for **Quds 1.2** — **100% written in Quds** (`tools/quds_ide/lib/*.quds`) and bundled inside the **Quds Desktop Installer (`v2.1.0`)**.

## Key Features (`v2.5` + `v2.6`)

### Authentic VS Code-Class Editor & Workbench
- **Themes & Layout:** VS Code Dark+, Quds Midnight, and VS Code Light+; Vertical Activity Bar with live badges; Breadcrumbs; Interactive Status Bar; Resizable Splitters.
- **Unified Command Palette:** `Ctrl+Shift+P` / `F1` (Commands), `Ctrl+P` (Quick Open File), `Ctrl+G` (Go to Line `:line:col`).
- **Split Editor (`Ctrl+\`):** Side-by-side secondary editor pane for multi-file workflows.
- **Interactive Lossless Code Folding:** Clickable gutter fold chevrons + `Fold All` / `Unfold All` (always unfolded losslessly on save, analyze, format, and run).
- **Rainbow Bracket Pair Colorization:** Nesting-depth colorization for `()`, `[]`, and `{}`.
- **Inlay Type Hints & Inline Lightbulb (`Ctrl+.`):** Subtle inferred type pills (`: int`, `: String`, `: double`, `: bool`, `: List`) and one-click Quick Fixes / Refactoring menu.
- **Multi-Occurrence Batch Edit (`Ctrl+D`):** Incrementally select and batch-edit matching symbols.
- **Workspace Rename Symbol (`F2`) & Global Search/Replace (`Ctrl+Shift+F` / `Ctrl+Shift+H`).**
- **Interactive Minimap, Indent Guides, Find & Replace (`Ctrl+F`/`Ctrl+H`), Hover Docs (`Ctrl+K`), Go to Definition (`F12`), Auto-Closing Pairs, Line Operations (`Alt+Up/Down`, `Alt+Shift+Up/Down`, `Ctrl+Shift+K`, `Ctrl+L`), and Zoom (`Ctrl++`/`-`/`0`).**

### Live Preview, Visual Debugger, REPL & Profiler
- **Side-by-Side Live Preview (`Ctrl+Shift+V`):** Auto-reloading `quds:ui` / `ui.canvas` / `ui.viewport3d` preview with mobile/desktop toggle plus live HTTP Web API tester.
- **Interactive Visual Debugger (`Run & Debug`):** Cross-file Breakpoints, Watch Expressions, Live Variables, Call Stack, yellow paused-line sync, and Floating Debug Toolbar (`F5` / `F10` / `F11`).
- **Interactive Quds REPL & CLI Terminal:** Evaluate live Quds expressions directly inside the session plus `:check`, `:format`, `:vars`, `:files`, `:clear`, `:help`.
- **Live Profiler & Capability Audit Log:** Real-time `QudsProfiler` hotspot heat bars + `QudsCapabilityAuditLog` `ALLOW`/`DENY` trail.

### Workspace Power, Source Control Diff & 3D Asset Inspector
- **File Tree Context Menu:** Open to the Side, Rename, Duplicate, Copy Path, Delete, New File, New Folder, and **Open External Folder** with **Recent Projects** & **Persistent Settings** (`ide_settings.json`).
- **Source Control & Git Diff Viewer:** Unified & Side-by-Side LCS diff view, Revert File, and Checkpoint Commits.
- **3D `.obj` & Image Asset Inspector:** Drag-to-orbit interactive 3D Shaded / Wireframe / UV-Check viewer (`parseObjModel3D`) and zoomable image inspector.
- **12 Quds Smart Snippets:** Ready-to-insert templates for `quds:ui`, `ui.canvas`, `ui.viewport3d`, UV Shader `.obj`, `quds:web`, `quds:mcp`, `quds:table`, `quds:workers`, classes, and tests.
- **13 Project Templates, 4-Tier Live `pub.dev` Explorer & Signed `.qapp`/`.qpkg` Export.**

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
