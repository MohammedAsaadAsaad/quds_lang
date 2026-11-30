# Quds Studio (`v6.5.1`) — Interactive Scientific, Game & Web IDE

Cross-platform Flutter IDE (Android, Linux, macOS, Windows, Web) powered entirely by `package:quds/interpreter.dart`, `package:quds/editor_engine.dart`, and `package:quds/web.dart` — zero external Dart SDK required on end-user devices.

## Highlights

- **346 Curated Distinct Presets across 26 Categories (339 VM-Accelerated):** Interactive Euclidean & analytic geometry, 60fps physics, chemistry, fractals, 3D surfaces, vector fields, FFT/DSP, machine learning, finance, benchmarks, and more — with persistent **Opened / Unopened** progress tracking and filter chips.
- **47 Multi-Folder `.qproj` Projects with Assets:**
  - **10 Distinct Touch-Playable Arcade & Puzzle Games:** Tic-Tac-Toe (XO with Alpha-Beta Minimax), Tetris, Neon Brick Breaker, Car Race, 2048, Minesweeper, Snake, Memory Match, Sudoku, and Sliding 15-Puzzle.
  - **7 Complete Local Quds Web Websites:** Run full responsive `.qhtml` + REST API websites (Medical Portal, Store, Blog, Restaurant, LMS, Task Board, Booking) right on your phone via the embedded on-device `dart:io` HTTP server (`http://127.0.0.1:8787` + Wi-Fi LAN URL) with live hot-swap and Android Foreground Service support.
  - **Platform Pillars, Medical Simulations & AI Agent Sandbox:** Multi-screen apps, ICU/ER medical sims, Chart Studio, and sandboxed AI CodeAct.
- **Multi-Language Code Editor (`QUDS` · `JSON` · `QHTML` · `CSS` · `YAML` · `.ENV` · `CSV` · `TEXT`):** Automatic file-type detection with colored language badges, dedicated syntax highlighting per language (zero false Quds underlines on `{}` / HTML / CSS), real JSON validation (`JSON01`) and pretty-formatting, plus full `quds:web` and `host:*` web workspace import analysis.
- **Native AST Debugger & Policy Sandbox:** Breakpoints, stepping, stack & locals inspector, live paused-frame evaluation, and switchable execution policies (`Standard`, `Strict Sandbox`, `System Bridge`, `Benchmark`, `Custom`).

## Run & Test

```bash
cd examples/flutter_app/quds_studio
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d linux   # or -d android / -d macos / -d windows / -d chrome
```
