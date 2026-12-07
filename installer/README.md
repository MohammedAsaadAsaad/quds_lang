# Quds Desktop Installer (`quds_installer` v2.2.0)

Cross-platform desktop installer, environment analyzer, and **complete Quds Developer Tools Suite bundler** for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)**.

## Bundled Quds Developer Tools Suite (v2.2.0)

Every single-file desktop installer detects, installs, updates, and configures OS shortcuts & CLI launchers for the entire Quds 1.3 ecosystem — **zero Flutter SDK required on the user's machine**:

| Tool | Bundled Version | CLI Launcher | What It Provides |
|---|---|---|---|
| **Native AOT Quds CLI & Quds Web** | `0.2.0` (`quds` AOT + `qweb`) | `quds`, `qweb` | **Precompiled native AOT `quds` binary (~25ms startup, 965× faster)**, 9.4×–25.9× faster incremental compiler, multi-core `quds build --jobs=auto`, `quds compile exe` & `wasm --html`, `quds lint --fix`, `quds test --coverage`, `quds doc --serve`, `quds audit`, `quds lock`, Rust-style rich diagnostics (`--format=json`), safe policy-gated `quds:ffi`, Interpreter v2 + class-method Bytecode VM, and `qweb serve` / `qweb panel` |
| **Quds IDE** (`tools/quds_ide`) | `v3.5.0` | `quds-ide` | Standalone VS Code-class Quds IDE (written 100% in Quds) with **new smooth ribbon Q app icon**, **VS Code-style resizable & repositionable sidebar/panel**, compact 25px file explorer, Sticky Scroll, Inline Color Picker, Conditional Breakpoints & Logpoints, AST Refactoring, Gutter Diff & Coverage, 13 templates, **Stateful Hot-Reload**, **Time-Travel Scrubber**, **Smart Diagnostics**, 4-tier `pub.dev` Explorer, GPU 2D/3D & web preview, and signed `.qapp` export |
| **Quds Player** (`runtime/quds_player`) | `v2.1.1` | `quds-player` | Universal `.qapp` executable runtime launcher (written 100% in Quds) with **GPU UV Texture Mapping** for `.obj` & `meshGrid`, **Live Session Checkpoints**, **Capability Audit Trail & Timed/1-Use Leases**, 28-Capability Permissions Hub, `quds:channels` shims, background services, and OS `.qapp` MIME file association |
| **Quds Web Control** (`tools/quds_control`) | `v4.0.0` | `quds-web-control` | Hardened desktop cockpit for local & remote `qweb panel` servers (smart multi-language editor, package manager, workspace sync, startup hooks, and host telemetry) |
| **Quds Studio** (`tools/quds_studio`) *(Optional)* | `v7.4.0` | `quds-studio` | Interactive playground with 72 2D/3D games, 347 live examples, AST debugger, Pixel Art studio, and scientific geometry/plot canvas |
| **8 Editor & AI Extensions** | Latest | `quds install` | VS Code, Cursor, Antigravity IDE, Windsurf, VSCodium, VS Code Insiders, Android Studio / JetBrains, and Claude Code |

## What's New in v2.2.0 (for Quds `0.2.0`)

- **Native AOT `quds` CLI `0.2.0` Bundled (`quds_cli_aot_bundle`):** Installs a precompiled native executable directly into `~/.quds/bin/quds` (or `%LOCALAPPDATA%\Quds\bin\quds.exe`) and adds it to `PATH`, cutting CLI startup from `~24s` (JIT cold run) down to **~25ms (965× faster)**.
- **Quds IDE `v3.5.0` Bundled:** Includes the new smooth ribbon Q app icon, flexible VS Code-style resizable/repositionable panels & sidebar, compact explorer, and full Quds 1.3 ergonomics + lint auto-fix support.
- **Full Quds `0.2.0` (1.3 Spec) Toolchain Ready Out of the Box:** Ships `quds build --jobs=auto`, `quds compile exe` & `wasm --html`, `quds lint --fix`, `quds test --coverage`, `quds doc --serve`, `quds audit`, `quds lock`, and Rust-style diagnostics (`--format=json`).
- **One-Click Full Dev Suite Selector & Automatic `.qapp` MIME Association:** Step 1 checks all 4 Developer Tools + Native AOT CLI; Step 2 provides a 1-click **"Select Full Dev Suite"** toggle plus per-tool & AOT CLI toggles; Step 4 adds direct **Launch** buttons for every installed tool.

## Features

- **Professional Typography & Low-Noise UI:** Bundled `IBM Plex Sans Arabic` (Arabic RTL + English LTR) and `JetBrains Mono` fonts with calm dark and light themes.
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
