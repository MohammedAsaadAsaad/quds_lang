# Quds IDE (`v3.7.7`)

The official standalone development environment for **Quds 1.4 (`0.3.0`)** — **100% written in Quds** (`tools/quds_ide/lib/*.quds`) and bundled inside the **Quds Desktop Installer (`v2.3.0`)**.

## What Quds IDE Does

- **Quds 1.4 Editing, True Folding, Word Wrap & Live Diagnostics:** Real-time syntax and decorator-aware semantic diagnostics (including canonical `quds:*` auto-imports and `quds_kernel.json` custom kernel completions), a live docked Diagnostics & Quick Fix panel that stays open while applying fixes, true inline code folding across all multi-line block types (`:`, `()`, `[]`, `{}`, `"""`, `/* */` + JSON/Dart/JS/CSS/HTML/YAML), pixel-exact Word Wrap with synchronized gutters, instant `quds format` and lint auto-fixes, AST refactoring, inlay type & parameter hints, inline test runner with line coverage, Git diff & hunk revert, and zero-freeze mobile editing/resume stability.
- **Native AOT, One-Click Player & Portable Bytecode Building (Build Dropdown Menu):**
  - **Native AOT Compilation (`quds` / `dart` / `flutter`):** Compile Quds projects directly to standalone **Native AOT Executables (`exe`)**, **WebAssembly (`wasm --html`)**, **Flutter Desktop AOT (`linux` / `windows` / `macos`)**, and **Flutter Android APK (`apk --release`)** from a compact Build dropdown menu with automatic toolchain detection and one-click binary test execution.
  - **One-Click Run in Quds Player & Portable Bytecode Packaging (`.qapp` / `.qpkg`):** Launch apps directly inside Quds Player or export Ed25519-signed `.qapp` applications and `.qpkg` plugins with automatic `pub.dev` dependency bundling and OS icons.
- **Live App & Web Preview with Stateful Hot Reload & Android Keep-Alive:** Run `quds:ui` apps, 2D/3D scenes (`ui.canvas`, `ui.viewport3d`, `quds:viz`, `.obj` models, `quds:shader`), and embedded `QudsHttpServer` web servers alongside your code with automatic hot reload on save and an Android Foreground Service (`QudsWebForegroundService`) + partial wake lock keeping local servers responsive while browsing in Chrome.
- **Interactive Debugger, Time-Travel & Embedded REPL:** Set line breakpoints, conditional breakpoints, and logpoints across files; inspect live variables, watch expressions, and call stacks; scrub execution history with the Time-Travel Debugger; evaluate code in the embedded Quds REPL; and inspect performance profiles and live capability audit logs.
- **14 Project Templates & `pub.dev` Integration:** Start from ready-to-run templates (including **Flutter Desktop/Android Native AOT**, UI apps, web sites, REST APIs, CLI tools, 2D/3D games, UV 3D shaders, indexed `quds:table` analytics, multi-core `quds:workers` & `quds:streams`, and sandboxed AI `@tool` / `quds:mcp`), install compatible pure-Dart `pub.dev` packages, and manage servers with integrated Quds Web Control.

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
