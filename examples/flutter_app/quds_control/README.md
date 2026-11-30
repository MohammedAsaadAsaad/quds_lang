# Quds Control (`v3.3.0`) — Local & Remote Server Control Plane

Cross-platform Flutter cockpit (Android, Linux, macOS, Windows) for launching a local **`qweb panel`** control plane directly inside the app and securely administering local or remote servers over HTTPS / TLS + Ed25519 signed pairing.

## Features

- **1-Click Local Panel Start / Stop & Security Controls:** Start, stop, and configure `qweb panel` directly inside the desktop app (no manual terminal commands) — customize port, allowed sites root, loopback (`127.0.0.1`) vs remote (`0.0.0.0`) binding with mandatory fail-closed TLS (1-click self-signed cert via OpenSSL or behind HTTPS reverse proxy/tunnel), IP/CIDR allowlisting, and automatic LAN IP discovery.
- **Remote Access Credentials & RBAC Permissions (`Viewer` / `Operator` / `Admin`):** Generate single-use 90-second **Ed25519** pairing codes + full JSON payloads (for both local & remote admin nodes) and optional **PBKDF2-HMAC-SHA256** web accounts with a clear visual permission matrix.
- **3-Tab Master-Detail Cockpit:** Manage multiple servers with live status badges, CPU/RAM RSS telemetry, uptime, and real-time SSE request/error log streaming.
- **QR / Ed25519 Secure Pairing:** Pair mobile or desktop clients with any `qweb panel` instance using cryptographic Ed25519 device keys, short-lived pairing tokens, and optional IP/CIDR allowlisting.
- **Remote Site Creation:** Scaffold and deploy new `web` or `api` Quds Web sites directly inside the server's configured `--sites-root` sandbox from the app (matching `qweb new` / `qweb init`).
- **Hardened Remote File Manager:**
  - Browse remote project directories with breadcrumbs and file metadata/properties (size, modified time, type, permissions).
  - View, edit, save (atomic write), upload, create, rename, and delete files on remote servers.
  - Enforced server-side security in `QudsPanelServer`: canonicalized path-traversal & symlink escape protection, sensitive file guards, binary/size checks, and CSRF/Ed25519 authentication.
- **Server Lifecycle Controls:** Start, stop, restart, inspect `/_quds/metrics`, and trigger zero-downtime `bump-cache` across multi-core worker clusters.

## Run & Test

```bash
cd examples/flutter_app/quds_control
flutter pub get
flutter analyze
flutter test
flutter run -d linux   # or -d android / -d macos / -d windows
```
