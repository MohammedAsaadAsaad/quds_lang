# Quds Desktop Installer (`quds_installer` v1.1.0)

Cross-platform desktop installer, environment analyzer, and server/client setup wizard for the **Quds programming language**, distributed as a **single clickable file** for **Windows (`.exe`), macOS (`.dmg`), and Linux (standalone binary)**.

## What's New in v1.1.0

- **Quds Web (`qweb`) & `qweb panel` Automated Setup:** Verifies/installs the `qweb` CLI, initializes your sites root directory, writes `qweb.conf.json` (bind host, port, bootstrap admin username, allowed sites root), generates ready-to-run `start-panel` launcher scripts, and optionally installs a Linux `systemd --user` service unit.
- **One-Click Quds Control Desktop Installation:** Optional step to build/install the **Quds Control** desktop cockpit for managing remote `qweb panel` servers (QR / Ed25519 pairing, live SSE logs, remote site creation, and hardened remote file manager) with OS-native desktop/application shortcuts.

## Features

- **Professional Typography & Low-Noise UI**: Bundled `IBM Plex Sans Arabic` (Arabic RTL + English LTR) and `JetBrains Mono` fonts with calm dark and light themes.
- **System & Prerequisite Analysis**: Detects your OS, Dart SDK (`>=3.3.0 <4.0.0`), Git, Flutter SDK (optional), Quds CLI (`quds` & `qweb`, plus legacy `quds_lang`), `Quds Control`, `pub-cache/bin` on `PATH`, and 7 editors/IDEs (`VS Code`, `Cursor`, `Windsurf`, `VSCodium`, `VS Code Insiders`, `Android Studio / JetBrains`, and `Claude Code`).
- **Guided Prerequisite Assistant**: OS-specific commands (`winget`, `Homebrew` / `Xcode CLT`, `APT` / `Snap`) with one-click automated execution where supported, copyable commands, and official setup links.
- **Single-File Distribution**:
  - **Windows (x64):** `Quds-Installer-Windows-x64.exe` (single GUI `.exe` with embedded Quds icon — no extraction folder or console window).
  - **Linux (x64):** `Quds-Installer-Linux-x64` (single standalone ELF executable — no FUSE dependency required).
  - **macOS:** `Quds-Installer-macOS.dmg` (native single-file disk image containing `Quds Installer.app`).

## Developing & Testing Locally

```bash
cd installer
flutter pub get
flutter analyze
flutter test

cd launcher
go test ./...
```

Prebuilt single-file installers for Windows, macOS, and Linux are built automatically by `.github/workflows/installer-release.yml` and published to [GitHub Releases](https://github.com/MohammedAsaadAsaad/quds_lang/releases).
