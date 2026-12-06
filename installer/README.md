# Quds Desktop Installer (`quds_installer` v2.1.0)

Cross-platform desktop installer, environment analyzer, and **complete Quds Developer Tools Suite bundler** for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)**.

## Bundled Quds Developer Tools Suite (v2.1.0)

Every single-file desktop installer accommodates, detects, installs, updates, and creates OS shortcuts & CLI launchers for the entire Quds ecosystem — **zero Flutter SDK required on the user's machine**:

| Tool | Bundled Version | CLI Launcher | What It Provides |
|---|---|---|---|
| **Quds CLI & Quds Web** | `0.1.0-alpha.13` | `quds`, `qweb` | Compiler, Interpreter v2 (15 engine upgrades), static analyzer, `quds test`, `.qapp` / `.qpkg` packager, Ed25519 signing, `qweb serve`, and `qweb panel` |
| **Quds IDE** (`tools/quds_ide`) | `v2.4.0` | `quds-ide` | Standalone Quds IDE (written 100% in Quds) with **13 project templates** (including UV 3D `.obj` + Shader, `quds:table`, `quds:workers` + `quds:streams`, AI MCP Tools), **Stateful Hot-Reload**, **Time-Travel Scrubber**, **Smart Diagnostics**, 4-tier `pub.dev` Explorer, GPU 2D/3D & web preview, and signed `.qapp` export |
| **Quds Player** (`runtime/quds_player`) | `v2.1.1` | `quds-player` | Universal `.qapp` executable runtime launcher (written 100% in Quds) with **GPU UV Texture Mapping** for `.obj` & `meshGrid`, **Live Session Checkpoints**, **Capability Audit Trail & Timed/1-Use Leases**, 28-Capability Permissions Hub, `quds:channels` shims, background services, and OS `.qapp` MIME file association |
| **Quds Web Control** (`tools/quds_control`) | `v4.0.0` | `quds-web-control` | Hardened desktop cockpit for local & remote `qweb panel` servers (smart multi-language editor, package manager, workspace sync, startup hooks, and host telemetry) |
| **Quds Studio** (`tools/quds_studio`) *(Optional)* | `v7.4.0` | `quds-studio` | Interactive playground with 72 2D/3D games, 347 live examples, AST debugger, Pixel Art studio, and scientific geometry/plot canvas |
| **8 Editor & AI Extensions** | Latest | `quds install` | VS Code, Cursor, Antigravity IDE, Windsurf, VSCodium, VS Code Insiders, Android Studio / JetBrains, and Claude Code |

## What's New in v2.1.0

- **Interpreter v2 + Visual Dev Tools Bundled:** Bundles prebuilt **Quds IDE (`v2.4.0`)**, **Quds Player (`v2.1.1`)**, **Quds Web Control (`v4.0.0`)**, and optional **Quds Studio (`v7.4.0`)** directly inside the Windows `.exe`, Linux ELF, and macOS `.dmg` payloads (`quds_ide_bundle`, `quds_player_bundle`, `quds_web_control_bundle`, `quds_studio_bundle`).
- **One-Click Full Dev Suite Selector & Individual Controls:** Step 1 presents a dedicated **Developer Tools & Runtime Suite** readiness checklist; Step 2 provides a 1-click **"Select Full Dev Suite"** toggle alongside per-tool switches and shortcut toggles; Step 4 adds direct **Launch** buttons for every installed tool.
- **Automatic `.qapp` File Association & Local Quds Source Builds:** On Linux, installing **Quds Player** registers `application/x-quds-app` (`*.qapp`) MIME metadata alongside `~/.local/bin/quds-player` and `.desktop` launchers. When building from a local repository checkout, the installer automatically runs `dart run bin/quds.dart build` before `flutter build --release --target .dart_tool/quds/out/lib/main.dart` for 100%-Quds apps (`Quds IDE` & `Quds Player`).
- **Automatic SemVer Release Upgrade Detection:** Compares per-tool JSON version stamps (`quds_ide_version.json`, `quds_player_version.json`, `quds_studio_version.json`, `quds_web_control_version.json`) against GitHub Releases and downloads newer prebuilt archives automatically.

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
