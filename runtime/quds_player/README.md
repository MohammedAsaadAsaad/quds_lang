# Quds Player (`v2.4.0`)

The universal `.qapp` runtime and sandboxed application launcher for **Quds 1.4 (`0.3.0`)** — **100% written in Quds** (`runtime/quds_player/lib/*.quds`) for Windows, macOS, Linux, and Android, and bundled inside the **Quds Desktop Installer (`v2.3.0`)** with OS `.qapp` file association (`application/x-quds-app`).

## Highlights

- **Portable Single-File Execution (`.qapp`) & Host Kernel Routing:** Installs and runs self-contained `.qapp` packages containing a manifest, verified `.qbc` bytecode, and embedded assets — enforcing Ed25519 publisher signature verification, SemVer / runtime ABI compatibility, and `targetKernel` / `minKernelVersion` host targeting.
- **28-Capability Permission Sandbox & 2-Stage OS Permissions:** Isolates every `.qapp` under 28 granular capabilities with automatic 2-stage OS permission escalation, permanent or timed/one-time leases, instant revocation, a live `file:line` audit log, and package-icon rich notifications with interactive action buttons routed back to the app.
- **Rich UI, Pure-Quds Custom Widgets & 60 FPS Canvas:** Renders declarative Material 3 UIs with draggable/swipeable tabs, cinematic page transitions, 1:1 QR canvas, `ui.formula` math rendering, `ui.ticker`, 60 FPS animated `drawFlow`/`drawArrow`/`drawBadge` canvas primitives, Wavefront `.obj` 3D meshes, procedural `quds:shader` UV textures, and pure-Quds `ui.defineWidget` / `ui.widget` custom display widgets.
- **Session Checkpoints, Multi-Instance, Background Services & `quds:channels`:** Saves/restores full VM + UI state (`.quds_checkpoint.qck`), runs multiple isolated instances simultaneously, manages long-running background services (`QappServiceRunner`), and bridges 12 popular `pub.dev` plugins through capability-checked host channels.

## Build & Run

```sh
cd runtime/quds_player
flutter pub get
dart run ../../bin/quds.dart build
flutter run --target .dart_tool/quds/out/lib/main.dart
```

## Run Tests

```sh
cd runtime/quds_player
dart run ../../bin/quds.dart build
flutter analyze
flutter test
```
