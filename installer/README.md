# Quds Desktop Installer (`quds_installer` v2.2.0)

Cross-platform desktop installer, environment analyzer, and **complete Quds Developer Tools Suite bundler** for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)**.

## Bundled Quds Developer Tools Suite (v2.2.0)

Every single-file desktop installer detects, installs, updates, and configures OS shortcuts & CLI launchers for the entire Quds 1.3 ecosystem — **zero Flutter SDK required on the user's machine**:

| Tool | Bundled Version | CLI Launcher | What It Provides |
|---|---|---|---|
| **Native AOT Quds CLI & Quds Web** | `0.2.0` (`quds` AOT + `qweb`) | `quds`, `qweb` | Precompiled native AOT `quds` CLI (~25ms startup), incremental & multi-core compiler (`--jobs=auto`), standalone native/WasmGC compilation (`quds compile exe\|wasm`), `quds lint --fix`, `quds test --coverage`, `quds doc --serve`, `quds audit`, deterministic SHA-256 `quds.lock`, policy-gated `quds:ffi`, embedded Bytecode VM, and `qweb` web server / control panel |
| **Quds IDE** (`tools/quds_ide`) | `v3.5.0` | `quds-ide` | Official standalone development environment for writing, testing, debugging, and shipping Quds apps — includes static diagnostics & lint quick fixes, AST refactoring, inline test coverage, live side-by-side app/web preview with hot reload, visual & time-travel debugger, embedded REPL, 13 project templates, `pub.dev` package installation, and a unified Build dropdown for **Native AOT** (`exe`, `wasm --html`, Flutter Desktop/APK) and signed `.qapp`/`.qpkg` export |
| **Quds Player** (`runtime/quds_player`) | `v2.1.1` | `quds-player` | Universal runtime and application launcher for running portable `.qapp` apps on desktop and Android without Dart/Flutter — enforces Ed25519 signature verification and a 28-capability permission sandbox (with timed/one-use leases & live audit trail), session checkpoints, multi-instance & background services, `quds:channels` plugin shims, GPU 2D/3D rendering, and OS `.qapp` file association |
| **Quds Web Control** (`tools/quds_control`) | `v4.0.0` | `quds-web-control` | Cross-platform server administration app for starting, configuring, editing, syncing, and monitoring local or remote Quds Web (`qweb`) servers over HTTPS/TLS with Ed25519 pairing, RBAC permissions, package management, and live host telemetry |
| **Quds Studio** (`tools/quds_studio`) *(Optional)* | `v7.4.0` | `quds-studio` | Interactive learning and prototyping playground bundling 347 scientific/algorithmic presets, 72 playable 2D/3D games, 9 local Quds Web demos, a multi-language editor, an AST debugger, and runtime policy controls |
| **8 Editor & AI Extensions** | Latest | `quds install` | Language support, LSP diagnostics, formatting, and quick fixes for VS Code, Cursor, Antigravity IDE, Windsurf, VSCodium, VS Code Insiders, Android Studio / JetBrains, and Claude Code |

## What's New in v2.2.0 (for Quds `0.2.0`)

- **Native AOT `quds` CLI `0.2.0` Bundled (`quds_cli_aot_bundle`):** Installs a precompiled native executable directly into `~/.quds/bin/quds` (or `%LOCALAPPDATA%\Quds\bin\quds.exe`) and adds it to `PATH`, cutting CLI startup from `~24s` (JIT cold run) down to **~25ms (965× faster)**.
- **Quds IDE `v3.5.0` Bundled:** Updated standalone Quds development environment with full Quds 1.3 syntax support, lint auto-fixes, AST refactoring, live preview, debugging, and signed `.qapp`/`.qpkg` export.
- **Full Quds `0.2.0` (1.3 Spec) Toolchain Ready Out of the Box:** Ships `quds build --jobs=auto`, `quds compile exe` & `wasm --html`, `quds lint --fix`, `quds test --coverage`, `quds doc --serve`, `quds audit`, `quds lock`, and Rust-style diagnostics (`--format=json`).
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
