# Quds Desktop Installer (`quds_installer` v1.2.0)

Cross-platform desktop installer, environment analyzer, and server/client setup wizard for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)** — with **prebuilt Quds Web Control** embedded inside and automatic version upgrade detection.

## What's New in v1.2.0

- **Automatic `Quds Web Control` Update & Legacy Migration:** Detects both **`Quds Web Control`** and legacy **`Quds Control`** installations, compares installed semantic versions against the latest GitHub Release, automatically enables upgrading when a newer version is available, downloads & extracts the latest release binary for your OS (or installs the prebuilt bundle embedded directly inside the single-file installer with **zero Flutter SDK required**), writes `quds_web_control_version.json`, and cleanly migrates desktop shortcuts.
- **Windows Flutter-Bundled Dart SDK Detection & Fixes:** Correctly skips extensionless Unix bash shims on Windows, detects Flutter's native `dart.exe`, uses the valid `Google.DartSDK` winget ID, detects **Antigravity IDE**, renders RTL versions cleanly, and picks the latest installed editor extension version.
- **Quds Web (`qweb`) & `qweb panel` Automated Setup:** Verifies/installs the `qweb` CLI, initializes your sites root directory, writes `qweb.conf.json`, generates ready-to-run `start-panel` launcher scripts, and optionally installs a Linux `systemd --user` service unit.

## Features

- **Professional Typography & Low-Noise UI**: Bundled `IBM Plex Sans Arabic` (Arabic RTL + English LTR) and `JetBrains Mono` fonts with calm dark and light themes.
- **System & Prerequisite Analysis**: Detects your OS, Dart SDK (`>=3.3.0 <4.0.0`), Git, Flutter SDK (optional), Quds CLI (`quds` & `qweb`, plus legacy `quds_lang`), `Quds Web Control` (with live update check), `pub-cache/bin` on `PATH`, and 8 editors/IDEs.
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

Prebuilt single-file installers and `Quds Web Control` desktop archives for Windows, macOS, and Linux are built automatically by `.github/workflows/installer-release.yml` and published to [GitHub Releases](https://github.com/MohammedAsaadAsaad/quds_lang/releases).
