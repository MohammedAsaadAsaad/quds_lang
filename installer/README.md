# Quds Desktop Installer (`quds_installer` v1.3.0)

Cross-platform desktop installer, environment analyzer, and setup wizard for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)** — with **optional prebuilt Quds Studio (`v7.2`)** and **prebuilt Quds Web Control (`v4.0.0`)** embedded inside.

## What's New in v1.3.0

- **Optional Prebuilt `Quds Studio` Inside Single-File Installers (Off by Default):** Ships a prebuilt **Quds Studio (`v7.2`)** desktop app directly inside the single-file installers (`quds_studio_bundle`). Installation is **strictly optional** (toggle ON in Step 2) so developers who want to explore Quds interactively — with 72 2D/3D games, 347 examples, console-style Gamepad, Pixel Art Studio, and live code editing — can launch it in seconds without needing Flutter SDK, while CLI-only users keep a minimal install.
- **Automatic `Quds Web Control` Update & Legacy Migration:** Detects both **`Quds Web Control`** and legacy **`Quds Control`** installations, compares installed semantic versions against the latest GitHub Release, downloads & upgrades automatically (or installs the bundled copy with **zero Flutter SDK required**), and migrates desktop shortcuts.
- **Windows Flutter-Bundled Dart SDK Detection & Fixes:** Skips extensionless Unix bash shims on Windows, detects Flutter's native `dart.exe`, uses `Google.DartSDK` winget ID, detects **Antigravity IDE**, and picks the latest editor extension version.
- **Quds Web (`qweb`) & `qweb panel` Automated Setup:** Verifies/installs the `qweb` CLI, initializes your sites root directory, writes `qweb.conf.json`, generates ready-to-run `start-panel` launcher scripts, and optionally installs a Linux `systemd --user` service unit.

## Features

- **Professional Typography & Low-Noise UI**: Bundled `IBM Plex Sans Arabic` (Arabic RTL + English LTR) and `JetBrains Mono` fonts with calm dark and light themes.
- **System & Prerequisite Analysis**: Detects your OS, Dart SDK (`>=3.3.0 <4.0.0`), Git, Flutter SDK (optional), Quds CLI (`quds` & `qweb`, plus legacy `quds_lang`), `Quds Studio` (optional), `Quds Web Control` (with live update check), `pub-cache/bin` on `PATH`, and 8 editors/IDEs.
- **Single-File Distribution**:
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

Prebuilt single-file installers plus standalone `Quds Studio` and `Quds Web Control` desktop archives for Windows, macOS, and Linux are built automatically by `.github/workflows/installer-release.yml` and published to [GitHub Releases](https://github.com/MohammedAsaadAsaad/quds_lang/releases).
