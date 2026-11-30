# Quds Control (`v3.2.0`) — Remote Server & Site Control Plane

Cross-platform Flutter cockpit (Android, Linux, macOS, Windows) for securely administering remote **`qweb panel`** (`quds web panel`) servers over HTTPS / TLS + Ed25519 signed pairing.

## Features

- **3-Tab Master-Detail Cockpit:** Manage multiple remote servers with live status badges, CPU/RAM RSS telemetry, uptime, and real-time SSE request/error log streaming.
- **QR / Ed25519 Secure Pairing:** Pair mobile or desktop clients with a remote `qweb panel` instance using cryptographic Ed25519 device keys, short-lived pairing tokens, and optional IP/CIDR allowlisting.
- **Remote Site Creation:** Scaffold and deploy new `web` or `api` Quds Web sites directly inside the server's configured `--sites-root` sandbox from the app (matching `qweb new` / `qweb init`).
- **Hardened Remote File Manager:**
  - Browse remote project directories with breadcrumbs and file metadata/properties (size, modified time, type, permissions).
  - View, edit, save (atomic write), upload, create, rename, and delete files on remote servers.
  - Enforced server-side security in `QudsPanelServer`: canonicalized path-traversal & symlink escape protection, sensitive file guards, binary/size checks, and CSRF/Ed25519 authentication.
- **Server Lifecycle Controls:** Start, stop, restart, inspect `/_quds/metrics`, and trigger zero-downtime `bump-cache` across multi-core worker clusters.

> Quds Control is a dedicated remote management client for `qweb panel` servers (local on-device website hosting lives in **Quds Studio**).

## Run & Test

```bash
cd examples/flutter_app/quds_control
flutter pub get
flutter analyze
flutter test
flutter run -d linux   # or -d android / -d macos / -d windows
```
