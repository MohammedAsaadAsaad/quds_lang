# Quds Web Control (`v4.0.0`) — Local & Remote Server, Smart Editor & Sync Control Plane

Cross-platform Flutter cockpit (Android, Linux, macOS, Windows) for launching a local **`qweb panel`** control plane directly inside the app and securely administering local or remote servers over HTTPS / TLS + Ed25519 signed pairing.

## Features

- **1-Click Local Panel Start / Stop & Security Controls:** Start, stop, and configure `qweb panel` directly inside the desktop app (no manual terminal commands) — customize port, allowed sites root, loopback (`127.0.0.1`) vs remote (`0.0.0.0`) binding with mandatory fail-closed TLS (1-click self-signed cert via OpenSSL or behind HTTPS reverse proxy/tunnel), IP/CIDR allowlisting, and automatic LAN IP discovery.
- **Remote Access Credentials & RBAC Permissions (`Viewer` / `Operator` / `Admin`):** Generate single-use 90-second **Ed25519** pairing codes + full JSON payloads (for both local & remote admin nodes) and optional **PBKDF2-HMAC-SHA256** web accounts with a clear visual permission matrix.
- **Server Host Hardware Specs & Live Health:** Real-time remote host machine specifications (`GET /api/host/specs` & SSE overview) including hostname, OS/architecture, CPU model/cores/load%, RAM usage bar, Disk storage usage bar, uptime, Dart runtime version, and health status (`HEALTHY` / `ELEVATED` / `CRITICAL`).
- **Smart Multi-Language Code Editor:** Recognizes 12+ file formats (`.quds`, `.qhtml`, `.html`, `.css`, `.js`/`.ts`, `.json`, `.yaml`, `.sql`, `.dart`, `.env`, `.md`, `.txt`) with syntax highlighting, live diagnostics (`QudsEditorEngine`, `qhtmlDiagnostics`, JSON/YAML validators), context-aware autocomplete (including `quds:web`, `framework.*`, `q-*` reactivity, `quds_web.yaml` schema), formatter, dynamic line-number gutter, and language-adaptive quick keys.
- **Full Project Package Manager:** Search `pub.dev`, **Add**, **Update / Upgrade**, and **Remove** project packages (`pubspec.yaml` + `dart pub get/upgrade`) and inspect active frameworks, `plugins/`, and `native:` FFI libraries directly from the editor or project files tab.
- **Pull → Local Edit & Test → Diff & Push Workspace:** Pull an entire remote project into a local workspace (automatically excluding `.env` secrets and production databases), edit offline with the Smart Editor & Package Manager, test locally with an embedded `QudsHttpServer` right inside the app, review SHA-256 diffs, and push changes back safely with conflict detection (`409`).
- **Project `startup` Hooks:** Configure and trigger first-boot (`once`), every-boot (`every_boot`), or on-demand (`manual`) project startup scripts (`startup.quds` and whitelisted `craft` / framework CLI commands) with live output viewing.
- **QR / Ed25519 Secure Pairing, Remote Site Creation & Hardened File Manager:** Zero-password RFC 8032 Ed25519 device keys, remote `web`/`api` scaffolding, write-only `.env` secret hot-swapping, and atomic SHA-256 locked remote file edits with canonicalized path-traversal & symlink escape protection.

## Run & Test

```bash
cd examples/flutter_app/quds_control
flutter pub get
flutter analyze
flutter test
flutter run -d linux   # or -d android / -d macos / -d windows
```
