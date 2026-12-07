# Quds IDE (`v3.5.0`)

The official standalone development environment for **Quds 1.3** — **100% written in Quds** (`tools/quds_ide/lib/*.quds`) and bundled inside the **Quds Desktop Installer (`v2.2.0`)**.

## What Quds IDE Does

- **Full Quds Editing, Static Analysis & Refactoring:** Real-time syntax and semantic diagnostics, instant `quds format` and lint auto-fixes, AST refactoring (workspace symbol rename, safe file rename with automatic import updates, extract/smart selection), inlay type & parameter hints, inline test runner with line coverage, Git diff & hunk revert, and project-wide search & replace.
- **Native AOT & Portable Bytecode Building (Build Dropdown Menu):**
  - **Native AOT Compilation (`quds` / `dart` / `flutter`):** Compile Quds projects directly to standalone **Native AOT Executables (`exe`)**, **WebAssembly (`wasm --html`)**, **Flutter Desktop AOT (`linux` / `windows` / `macos`)**, and **Flutter Android APK (`apk --release`)** from a compact Build dropdown menu with automatic toolchain detection and one-click binary test execution.
  - **Portable Bytecode Packaging (`.qapp` / `.qpkg`):** Export Ed25519-signed `.qapp` applications (for Quds Player) and `.qpkg` plugins with automatic `pub.dev` dependency bundling and OS icons.
- **Live App & Web Preview with Stateful Hot Reload:** Run `quds:ui` apps, 2D/3D scenes (`ui.canvas`, `ui.viewport3d`, `.obj` models, `quds:shader`), and embedded Quds Web servers alongside your code with automatic hot reload on save.
- **Interactive Debugger, Time-Travel & Embedded REPL:** Set line breakpoints, conditional breakpoints, and logpoints across files; inspect live variables, watch expressions, and call stacks; scrub execution history with the Time-Travel Debugger; evaluate code in the embedded Quds REPL; and inspect performance profiles and live capability audit logs.
- **13 Project Templates & `pub.dev` Integration:** Start from ready-to-run templates (UI apps, web sites, REST APIs, CLI tools, 2D/3D games, UV 3D shaders, indexed `quds:table` analytics, multi-core `quds:workers` & `quds:streams`, and sandboxed AI `@tool` / `quds:mcp`), install compatible pure-Dart `pub.dev` packages, and manage servers with integrated Quds Web Control.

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
