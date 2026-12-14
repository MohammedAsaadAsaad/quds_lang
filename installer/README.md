# Quds Desktop Installer (`quds_installer` v2.3.0)

Cross-platform desktop installer, environment analyzer, and **complete Quds Developer Tools Suite bundler** for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)**.

## Bundled Quds Developer Tools Suite (v2.3.0)

Every single-file desktop installer detects, installs, updates, and configures OS shortcuts & CLI launchers for the entire Quds 1.4 (`0.3.0`) ecosystem — **zero Flutter SDK required on the user's machine**:

| Tool | Bundled Version | CLI Launcher | What It Provides |
|---|---|---|---|
| **Native AOT Quds CLI & Quds Web** | `0.3.0` (`quds` AOT + `qweb`) | `quds`, `qweb` | Precompiled native AOT `quds` CLI (~25ms startup, self-updatable via SHA-256 `quds update`), Quds 1.4 (`QUDS-140`–`QUDS-159`), `quds:isolate`, Extensible Host Kernels, `quds profile` HTML flamegraphs, native stepping DAP `quds debug --vm`, `quds test --html --watch --doc`, `quds compile exe\|wasm --html`, `quds lint --fix`, `quds audit`, `quds.lock`, policy-gated `quds:ffi`, Register VM, and `qweb` production server |
| **Quds IDE** (`tools/quds_ide`) | `v3.7.7` | `quds-ide` | Official standalone development environment for Quds 1.4 — decorator-aware diagnostics & live docked Quick Fix panel, true inline code folding for all block types, pixel-exact Word Wrap, AST refactoring, inline test coverage, live app/web preview with hot reload, visual & time-travel debugger, embedded REPL, 14 templates (incl. Flutter Native AOT), one-click Run in Quds Player, `pub.dev` integration, and signed `.qapp`/`.qpkg` export |
| **Quds Player** (`runtime/quds_player`) | `v2.4.0` | `quds-player` | Universal `.qapp` runtime and launcher — Ed25519 signature verification, `targetKernel` routing, 28-capability sandbox with 2-stage OS permissions & leases, interactive package-icon notifications, draggable/swipeable tabs, cinematic transitions, `ui.formula`/`ui.ticker`/`drawFlow`, pure-Quds `ui.defineWidget` custom widgets, session checkpoints, background services, `quds:channels` shims, GPU 2D/3D rendering, and OS `.qapp` file association |
| **Quds Web Control** (`tools/quds_control`) | `v4.0.0` | `quds-web-control` | Cross-platform server administration app for starting, configuring, editing, syncing, and monitoring local or remote Quds Web (`qweb`) servers over HTTPS/TLS with Ed25519 pairing, RBAC permissions, package management, and live host telemetry |
| **Quds Studio** (`tools/quds_studio`) *(Optional)* | `v7.5.0` | `quds-studio` | Interactive learning and prototyping playground for Quds 1.4 bundling 347 scientific/algorithmic presets, 72 playable 2D/3D games, 9 local Quds Web demos, a multi-language editor, an AST debugger, and runtime policy controls |
| **8 Editor & AI Extensions** | `0.2.0` | `quds install` | Quds 1.4 & `.qhtml` grammar, LSP intelligence (`inlayHint`, `references`, Call Hierarchy), formatting, `lint --fix`, `audit`, and `profile` for VS Code, Cursor, Antigravity IDE, Windsurf, VSCodium, VS Code Insiders, Android Studio / JetBrains, and Claude Code |

## What's New in v2.3.0 (for Quds `0.3.0`)

- **Native AOT `quds` CLI `0.3.0` Bundled (`quds_cli_aot_bundle`):** Installs the precompiled Quds 1.4 native CLI directly into `~/.quds/bin/quds` (or `%LOCALAPPDATA%\Quds\bin\quds.exe`) with **~25ms startup** and in-place SHA-256 self-updates via `quds update`.
- **Quds IDE `v3.7.7` & Quds Player `v2.4.0` & Quds Studio `v7.5.0` Bundled:** Updated standalone tools with full Quds 1.4 (`bijection`, `flags`, literal unions, units, `regex"..."`, `dec"..."`, base 2–36 literals, `:name` shorthand, `await race`/`settled`/`isolate`), Extensible Host Kernels, pure-Quds `ui.defineWidget`, true inline folding, pixel-exact Word Wrap, and live docked Quick Fixes.
- **Full Quds `0.3.0` Toolchain Ready Out of the Box:** Ships `quds profile`, `quds debug --vm`, `quds test --coverage --html --watch --doc`, `quds build --jobs=auto`, `quds compile exe` & `wasm --html`, `quds lint --fix`, `quds doc --serve`, `quds audit`, and `quds lock`.
- **One-Click Full Dev Suite Setup & Automatic `.qapp` File Association:** Scans existing developer tools and available updates, installs the entire suite or individual tools, registers OS shortcuts and `.qapp` MIME handling, and lets you launch any installed tool immediately upon completion.

## Features

- **Bilingual Setup Wizard:** Full Arabic (RTL) and English (LTR) guided installation with no console windows or manual archive extraction.
- **System & Prerequisite Analysis:** Detects OS, Dart SDK (`>=3.3.0 <4.0.0`), Git, Flutter SDK (optional), Quds CLI (`quds` & `qweb`, plus legacy `quds_lang`), all 4 Developer Tools with live update checks, `pub-cache/bin` on `PATH`, and 8 editors/IDEs.
- **Single-File Distribution:**
  - **Windows (x64):** `Quds-Installer-Windows-x64.exe`
  - **Linux (x64):** `Quds-Installer-Linux-x64`
  - **macOS:** `Quds-Installer-macOS.dmg`

## Developing & Testing Locally

```bash
cd installer
flutter pub get
flutter analyze
flutter test

cd launcher
go test ./...
```

Prebuilt single-file installers plus standalone `Quds IDE`, `Quds Player`, `Quds Studio`, and `Quds Web Control` desktop archives for Windows, macOS, and Linux are built automatically by [`.github/workflows/installer-release.yml`](../.github/workflows/installer-release.yml) and published to [GitHub Releases](https://github.com/MohammedAsaadAsaad/quds_lang/releases).
