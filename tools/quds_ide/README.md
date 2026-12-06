# Quds IDE (`v2.7.0`)

The official cross-platform development environment for **Quds 1.2** — **100% written in Quds** (`tools/quds_ide/lib/*.quds`) and bundled inside the **Quds Desktop Installer (`v2.1.0`)**.

## Key Features (`v2.5` + `v2.6` + `v2.7`)

### Authentic VS Code-Class Editor & Workbench
- **6 Pro Themes & Visual Settings UI (`Ctrl+,`):** VS Code Dark+, Quds Midnight, VS Code Light+, Tokyo Night, Catppuccin Mocha, and High Contrast; Vertical Activity Bar with live badges; Breadcrumbs; Interactive Status Bar with Git Branch & Blame; Resizable Splitters; Searchable Visual Settings page.
- **Unified Command Palette:** `Ctrl+Shift+P` / `F1` (Commands), `Ctrl+P` (Quick Open File), `Ctrl+G` (Go to Line `:line:col`).
- **Rich Signature Help & Hover Docs (`Ctrl+K`):** Active parameter highlighting in signature bar + inline hover documentation cards.
- **Peek Definition & Find All References (`Alt+F12` / `Shift+F12`):** Inline VS Code Peek panel with live code preview + cross-file reference list and Back/Forward Navigation History (`Alt+←` / `Alt+→`).
- **Bookmarks (`Ctrl+Alt+K`), `TODO / FIXME` Scanner & Overview Ruler:** Gutter bookmark ribbons, workspace-wide `TODO`/`FIXME`/`HACK`/`NOTE` explorer, and clickable diagnostic/bookmark/modified Overview Ruler strip.
- **Advanced Tab Bar Management:** Tab Pinning, per-tab context menu (Pin/Unpin, Move Left/Right, Open to Side, Close Others, Close Saved).
- **Split Editor (`Ctrl+\`), Interactive Lossless Folding, Rainbow Brackets, Inlay Hints, Lightbulb (`Ctrl+.`), Multi-Occurrence (`Ctrl+D`), Rename (`F2`), Global Search & Replace (`Ctrl+Shift+H`), Minimap, Indent Guides, and Zoom.**

### Real Git, Test Explorer, Integrated Shell, Live Preview & Debugger
- **Real Desktop Git Integration + Local Checkpoints:** Live branch/status/stage/unstage/commit/recent commits + inline Git Blame in status bar, paired with Unified & Side-by-Side LCS Diff Viewer.
- **Interactive Test Explorer:** Automatic discovery of `test_*()` & `*_test.quds`, live execution via `QudsSession` with pass/fail/ms badges, and 1-click sample test generation.
- **Integrated Shell & Tasks Runner:** Execute real system shell commands or 1-click Quds tasks (`quds check`, `quds format`, `quds test`, `git status`) inside the bottom panel.
- **Side-by-Side Live Preview (`Ctrl+Shift+V`):** Auto-reloading `quds:ui` / `ui.canvas` / `ui.viewport3d` preview + live HTTP Web API tester.
- **Interactive Visual Debugger (`Run & Debug`), Live Quds REPL, Time-Travel Scrubber & Profiler / Capability Audit Log.**

### Quds-Exclusive Visual Studios & AI Copilot
- **Live Shader & UV Material Lab (`quds:shader`):** Interactive 3D UV viewport with 5 procedural shader presets, live UV scale/hue/metallic/light sliders, wireframe overlay, and 1-click Quds code insertion.
- **Qapp Studio & Manifest Inspector:** Visual editor for `quds_app.json` (capabilities, metadata, entry point) + `.qapp` bundle size & Ed25519 audit.
- **Project Dependency & Architecture Graph:** Interactive layered node-link visualization of App files, `quds:*` SDK imports, and `package:*` Pub packages.
- **Quds AI Copilot:** Offline built-in Quds 1.2 assistant (Explain Errors, Generate Tests, Convert Dart/Python → Quds) + configurable Ollama/OpenAI endpoint.
- **3D `.obj` & Image Asset Inspector, 12 Quds Smart Snippets, 13 Project Templates & 4-Tier `pub.dev` Explorer.**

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
