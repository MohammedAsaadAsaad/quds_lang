# Quds Studio (`v7.5.0`) — Interactive Scientific, Game & Web IDE

Cross-platform Flutter IDE (Android, Linux, macOS, Windows, Web) powered entirely by `package:quds/interpreter.dart`, `package:quds/editor_engine.dart`, and `package:quds/web.dart` — zero external Dart SDK required on end-user devices, supporting **Quds 1.4 (`QUDS-140`–`QUDS-159`)** on the pure-Dart **Quds Register Bytecode VM (`65.5 ms` across 8 core benchmarks — 28.7× faster than Python 3.12, 15.3× faster than JS V8 Ignition, 8.6× faster than PHP 8.3, and 1.71× geomean / 1.98× total faster than Node.js v22 V8 JIT, winning 7/8 benchmarks with zero JIT)**.

## Highlights

- **347 Curated Distinct Presets across 26 Categories (340 VM-Accelerated):** Interactive Euclidean & analytic geometry, 60fps physics, chemistry, fractals, 3D surfaces, vector fields, FFT/DSP, machine learning, finance, benchmarks, and more — with persistent **Opened / Unopened** progress tracking and filter chips.
- **112 Multi-Folder `.qproj` Workspaces with Assets:**
  - **72 Distinct Interactive Games (58 2D + 14 True 3D):** Powered by `quds:viz`, `quds:physics`, `quds:engine3d`, and the independent `quds:game` package — including real `.bmp`/`.png`/`.jpg` image-textured 2D sprites & 3D surfaces, realistic billiards/bowling/golf/catapult/rally physics, and an open side-scrolling 3D platformer.
  - **Console-Style Gamepad Controller:** Ergonomic 4-way Cross D-Pad or smooth progressive-curve Analog Thumbstick + ABXY action buttons locked to the real-time 60fps Ticker, with customizable desktop keyboard bindings (`↑ ↓ ← →`, `WASD`, `Space`, `X`, `C`, `V`, `R`).
  - **9 Complete Local Quds Web Websites:** Run full responsive `.qhtml` + REST API websites — including a **Twitter Bootstrap 5 Light Corporate Portal**, an interactive **WhatsApp Web Simulator**, **Quds Med Portal**, Store, Blog, Restaurant, LMS, Kanban Task Board, and URL Shortener — right on your phone or desktop via the embedded `dart:io` HTTP server (`http://127.0.0.1:8787` + Wi-Fi LAN URL) with live hot-swap and Android Foreground Service support.
  - **Developer Joy Power Tools:** Built-in **16×16 Pixel Art Studio & Image Asset Importer**, **Inline Value Scrubber & Hex Color Picker** with State-Preserving Live Hot-Reload, **Tap-to-Inspect Scene Explorer**, **Starter Blueprints**, **`.qproj` Share/Import**, and **2-Minute Interactive Quests**.
- **Multi-Language Smart Code Editor (12 Formats: `QUDS` · `QHTML` · `HTML` · `CSS` · `JS/TS` · `JSON` · `YAML` · `SQL` · `Dart` · `.ENV` · `Markdown` · `TEXT`):** Cursor-anchored IDE autocomplete popup (`Enter`/`Tab` accept, `Ctrl+Space` summon, `Ctrl+X` smart full-line cut, exact `::section` & `.member` prefix preservation), live `assets/` image & `sfx("...")` / `preset:` completion, dedicated syntax highlighting per format, real JSON validation (`JSON01`), and bilingual friendly error explanations with 1-tap Quick Fixes.
- **Native AST Debugger & Policy Sandbox:** Breakpoints, stepping, stack & locals inspector, live paused-frame evaluation, and switchable execution policies (`Standard`, `Strict Sandbox`, `System Bridge`, `Benchmark`, `Custom`).

## Run & Test

```sh
cd tools/quds_studio
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run -d linux   # or -d android / -d macos / -d windows / -d chrome
```
