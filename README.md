# Quds

[![pub package](https://img.shields.io/pub/v/quds.svg)](https://pub.dev/packages/quds)
[![pub points](https://img.shields.io/pub/points/quds)](https://pub.dev/packages/quds/score)
[![CI](https://github.com/MohammedAsaadAsaad/quds_lang/actions/workflows/dart.yml/badge.svg)](https://github.com/MohammedAsaadAsaad/quds_lang/actions/workflows/dart.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

> **Release `0.2.0` · Quds 1.3 Toolchain & Modular Core** — A statically typed, indentation-based general-purpose language that compiles to clean, readable Dart (**9.4× faster cold builds, 25.9× faster warm incremental builds, 292.8× faster emitter**, plus multi-core Isolate parallel builds `--jobs=auto`, native AOT `quds` CLI with **25ms startup / 965× speedup**, standalone `quds compile exe` & `wasm --html`, `quds lint --fix --format=json`, `quds test --coverage`, `quds doc --serve`, `quds audit`, deterministic SHA-256 `quds.lock`, Rust-grade rich diagnostics, and policy-gated `quds:ffi`), runs inside a pure-Dart **Interpreter v2 & Register Bytecode VM** (including **class instance method & field bytecode compilation** — **28.7× faster than Python 3.12 and 1.71× geomean faster than Node.js v22 V8 JIT**), ships a complete **Quds Platform Stack** (**Ed25519-signed `.qbc` bytecode**, portable **`.qapp` Executable App Bundles**, zero-fork **Quds CodePush**, **Quds Edge Workers**, and **`.qpkg` Signed Plugins**), powers **Quds Web (`qweb`)**, and includes a complete **Developer Tools Suite** bundled inside a single-file **Desktop Installer (`v2.2.0`)**: **Native AOT `quds` CLI (`0.2.0`)**, **Quds IDE (`v3.5.0`)**, **Quds Player (`v2.1.1`)**, **Quds Web Control (`v4.0.0`)**, and **Quds Studio (`v7.4.0`)**.

Quds keeps Dart's type safety, null safety, AOT/JIT/Web/Flutter ecosystem, and zero runtime overhead — while removing braces, semicolons, closing-parenthesis pyramids, and repetitive model boilerplate. The formal language design is version 1.2 + Quds 1.3 ergonomics in [the specification](docs/QUDS_LANGUAGE_SPECIFICATION.md).

[Install & Desktop Installer (`v2.2.0`)](#install-quds) · [Quick Start](#quick-start) · [Quds 1.3 Highlights & Benchmarks](#whats-new-in-quds-13--speed-ergonomics-toolchain--security) · [Quds IDE (`v3.5.0`)](#quds-ide--vs-code-class-multi-template-ide-debugger-diff--live-preview-v350) · [Quds Player & `.qapp` (`v2.1.1`)](#quds-player--qapp-runtime-gpu-uv-3d-checkpoints-audit-leases--28-capabilities-v211) · [Why Quds?](#why-quds-side-by-side-with-dart) · [Embedded VM & Benchmarks](#embedded-interpreter-register-bytecode-vm--benchmarks) · [Platform Stack](#quds-platform-stack--qbc-bytecode-codepush-ota-edge-workers--qpkg-plugins) · [Quds Web (`qweb`)](#quds-web-engine--production-server) · [Quds Web Control](#quds-web-control--local--remote-server-smart-editor--sync-control-plane-v400) · [Quds Studio](#quds-studio--interactive-scientific-game--web-ide-v74) · [Standard SDK](#built-in-quds-standard-sdk) · [Examples (`quds_examples`)](https://github.com/MohammedAsaadAsaad/quds_examples) · [Documentation](#documentation)

---

## Install Quds

Choose either the **Graphical Desktop Installer (recommended)** or the **CLI**.

### Option 1 — Quds Desktop Installer (`v2.2.0`, Complete Developer Tools Suite — Recommended)

[**Quds Desktop Installer (`quds_installer` v2.2.0)**](installer/README.md) is a calm, bilingual (**Arabic RTL & English LTR**, Dark & Light themes) graphical setup wizard distributed as a **single clickable file** — no ZIP extraction, no console windows, and no FUSE requirement on Linux. It detects, installs, updates, and configures the **entire Quds `0.2.0` Developer Tools Suite** directly from embedded prebuilt bundles (**zero Flutter SDK required**):

| Platform | Direct Download (Single File) | Bundled Developer Tools Suite (`v2.2.0` · Quds `0.2.0`) |
| --- | --- | --- |
| **Windows (x64)** | [Download `Quds-Installer-Windows-x64.exe`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-Installer-Windows-x64.exe) | Single GUI `.exe` + **Native AOT `quds.exe` `0.2.0` (~25ms startup)**, **`qweb`**, **Quds IDE v3.5.0**, **Quds Player v2.1.1**, **Quds Web Control v4.0.0**, and optional **Quds Studio v7.4.0** |
| **macOS** | [Download `Quds-Installer-macOS.dmg`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-Installer-macOS.dmg) | Native `.dmg` containing **Quds Installer.app** + **Native AOT `quds` CLI `0.2.0`**, **Quds IDE v3.5.0**, **Quds Player v2.1.1**, **Quds Web Control v4.0.0**, and optional **Quds Studio v7.4.0** |
| **Linux (x64)** | [Download `Quds-Installer-Linux-x64`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-Installer-Linux-x64) | Standalone ELF + **Native AOT `quds` CLI `0.2.0`** + all 4 prebuilt Developer Tools + `.qapp` MIME association — `chmod +x Quds-Installer-Linux-x64 && ./Quds-Installer-Linux-x64` |
| **Standalone Windows Apps** | [`Quds-IDE-Windows-x64.zip`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-IDE-Windows-x64.zip) · [`Quds-CLI-Windows-x64.exe`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-CLI-Windows-x64.exe) · [`Quds-Studio-Windows-x64.zip`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.2.0/Quds-Studio-Windows-x64.zip) | Portable Windows x64 archives for **Quds IDE v3.5.0**, standalone **Native AOT `quds` CLI**, and **Quds Studio v7.4.0** (plus `Quds-Player-Windows-x64.zip` & `Quds-Web-Control-Windows-x64.zip`) |
| **VS Code / Cursor / Antigravity Extension** | [Download `quds-0.1.3.vsix`](https://github.com/MohammedAsaadAsaad/quds_lang/releases/download/v0.1.0-alpha.12/quds-0.1.3.vsix) | `.quds` & `.qhtml` LSP + instant format-on-save + lint quick-fix code actions (installed automatically by the installer or `quds install`) |

All release files (plus standalone `Quds-CLI-*`, `Quds-IDE-*`, `Quds-Player-*`, `Quds-Studio-*`, and `Quds-Web-Control-*` desktop archives) are published on [GitHub Releases](https://github.com/MohammedAsaadAsaad/quds_lang/releases).

**What the Desktop Installer (`v2.2.0`) does automatically:**
- **Smart Environment & Developer Tools Scan:** Detects your OS, `Dart SDK` (`>=3.3.0 <4.0.0`, including **Flutter-bundled native `dart.exe`** on Windows), `Git`, `Flutter SDK` (optional), `quds` & `qweb` CLIs, `pub-cache/bin` on `PATH`, plus installed versions & GitHub Release updates for **Quds IDE**, **Quds Player**, **Quds Web Control**, and **Quds Studio**.
- **Native AOT `quds` CLI Installer (`quds_cli_aot_bundle`):** Installs the precompiled native AOT `quds` `0.2.0` executable into `~/.quds/bin/quds` (or `%LOCALAPPDATA%\Quds\bin\quds.exe`) and adds it to `PATH` for **~25ms CLI startup (965× faster)** with zero JIT warmup.
- **One-Click Full Developer Tools Suite (or Pick Individually):** Step 2 features a **«Select Full Dev Suite»** 1-click toggle plus per-tool controls, CLI symlinks (`quds-ide`, `quds-player`, `quds-web-control`, `quds-studio`), OS Start Menu / Application shortcuts, and direct **Launch** buttons on completion:
  - **Quds IDE (`v3.5.0`):** VS Code-class standalone IDE with **new smooth ribbon Q app icon**, **VS Code-style resizable & repositionable sidebar/panel**, compact 25px file explorer, Sticky Scroll, Inline Color Picker, Conditional Breakpoints & Logpoints, AST Refactoring, Gutter Diff & Coverage, Command Palette, Minimap, Split Editor, Visual Debugger, Source Control Diff, Quds REPL, 3D `.obj` & Image Inspector, 13 templates & signed `.qapp` export.
  - **Quds Player (`v2.1.1`):** Universal `.qapp` runtime launcher with **GPU UV Texture Mapping** for `.obj` & `meshGrid`, **Live Session Checkpoints**, **Capability Audit Trail & Timed/1-Use Leases**, 28 unified capabilities, `quds:channels` shims, background services, and OS **`.qapp` MIME file association** (`application/x-quds-app`).
  - **Quds Web Control (`v4.0.0`):** Local & remote `qweb panel` cockpit with automatic legacy upgrade & shortcut migration.
  - **Quds Studio (`v7.4.0`, Optional):** Interactive scientific, 72-game & 347-preset playground (off by default for minimal installs).
- **Guided Prerequisite Assistant:** Provides OS-native setup commands (`winget install --id Google.DartSDK -e`, `Homebrew` / `Xcode CLT`, `APT` / `Snap`) with one-click automated execution where supported.
- **Quds Web (`qweb`) & Control Panel Setup:** Verifies `qweb`, configures your sites root directory, writes `qweb.conf.json` (host, port, bootstrap admin user), generates `start-panel` launcher scripts, and optionally installs a Linux `systemd --user` service.
- **8 Editor & AI Tool Integrations:** Automatically detects and configures **VS Code**, **Cursor**, **Antigravity IDE**, **Windsurf**, **VSCodium**, **VS Code Insiders**, **Android Studio / JetBrains**, and **Claude Code**.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/readme/installer_en_light.png" alt="Quds Desktop Installer — English Light Mode" />
      <br /><sub><b>English · Light Mode</b> — Environment &amp; Developer Tools scan</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/readme/installer_ar_dark.png" alt="Quds Desktop Installer — Arabic RTL Dark Mode" />
      <br /><sub><b>Arabic RTL · Dark Mode</b> — IBM Plex Sans Arabic &amp; JetBrains Mono</sub>
    </td>
  </tr>
</table>

### Option 2 — Install via CLI (`pub.dev`)

Requires [Dart SDK](https://dart.dev/get-dart) `>=3.3.0 <4.0.0`:

```sh
dart pub global activate quds
quds install
# Later, upgrade CLI + editor extensions in one command:
quds update
```

`dart pub global activate` installs `quds` into `~/.pub-cache/bin` (Linux/macOS) or `%LOCALAPPDATA%\Pub\Cache\bin` (Windows). Open a new terminal if your shell does not see `quds` yet.

- `quds doctor` checks Dart, Flutter, `PATH`, `quds` CLI, and editor integrations.
- `quds eval 'use quds:math; print mean([2.0, 4.0, 6.0])'` executes Quds expressions instantly on the embedded VM.
- `quds repl` starts an interactive persistent Quds session.
- `quds help` lists every available command.

---

## Quick Start

### Console / CLI Program

```quds
square(n: int) -> int = n * n

main():
  name = "Quds"
  print "Hello {name}"
  print square(6)
```

```sh
quds create hello_quds
cd hello_quds
quds run lib/main.quds
```

`quds build` writes clean, standalone Dart under `.dart_tool/quds/out/` (with source maps) without touching hand-written `.dart` files. Use `quds build --package` to generate publishable `lib/*.dart` files for dual Quds + Dart packages.

### Flutter App

```sh
quds create --f hello
cd hello
quds run -d chrome    # or -d windows / -d linux / -d android
```

- `quds run -d <device>` compiles `lib/main.quds` and its dependencies (including external pure-Quds packages under `lib/quds_gen/_packages/`), prints live step-by-step progress, and launches Flutter with automatic Hot Reload on save (`r` reload, `R` hot restart, `q` quit).
- `quds build apk --release`, `quds build web`, `quds build windows`, and `quds build linux` compile Quds sources before invoking Flutter. See [project commands](docs/PROJECT_CLI.md) and [Flutter live updates](docs/FLUTTER_LIVE_UPDATES.md).

### Migrate an Existing Dart or Flutter Project

Convert an existing Dart or Flutter project to Quds safely with the built-in AST migrator:

```sh
cd your_dart_or_flutter_app
quds migrate
```

`quds migrate` runs in three safe steps:
1. **SDK & feasibility check** — verifies Dart SDK compatibility (`>=3.3.0 <4.0.0`), parses `lib/**/*.dart` via the Dart AST, verifies every converted file against the Quds parser, skips generated files (`*.g.dart`, `*.freezed.dart`), and reports any file that needs manual review with exact line numbers.
2. **Automatic `lib/` backup** — copies your entire `lib/` folder to `.quds_backup/lib_<timestamp>/` and automatically excludes `.quds_backup/**` in `analysis_options.yaml` and `.gitignore` so editors and the Dart/Flutter analyzer ignore backed-up Dart files.
3. **Interactive confirmation & summary** — asks for your confirmation before writing `.quds` files, creating `quds.yaml`, and printing a summary of all generated files with line counts before and after migration.

Useful flags: `quds migrate --check` (dry-run report), `quds migrate --keep-dart`, `quds migrate --yes` — automatically emits modern Quds 1.3 idioms (`() -> count += 1`, `for (k, v) in scores:`).

---

## What's New in Quds 1.3 — Speed, Ergonomics, Toolchain & Security

### 1. Quds 1.3 Language Ergonomics (Compiler + Interpreter Parity)

```quds
# 1) Inline assignment & compound-assignment lambdas (no temp blocks)
onPressed: () -> count += 1
onReset: () -> state.score = 0

# 2) Closure flow promotion for immutable nullable locals
formatUser(name: String?) -> String:
  if name == null: return "Guest"
  tags = ["vip", "active"].map((t) -> "{name}:{t}")
  return tags.join(", ")

# 3) Pipeline |> first-argument shorthand alongside _ hole
normalized = raw |> clamp(0, 100) |> scale(_, 2.5)

# 4) Map & 2-tuple pair destructuring in for loops
for (key, value) in scores:
  print("{key} = {value}")
```

### 2. Production CLI, Security & Native FFI Toolchain

| Command / Module | What It Does |
| --- | --- |
| `dart run tool/build_cli_aot.dart` | Compiles `quds` CLI itself to a standalone native AOT binary (**25 ms startup vs 24,126 ms JIT = 965.0× faster**). |
| `quds build --package --jobs=auto` | Multi-core Dart Isolate parallel package compiler with deterministic output and disk-cached incremental builds. |
| `quds compile exe app.quds` | Compiles directly to a standalone native executable with artifact size summary (**21 ms run vs 567 ms interpreter = 27.0× faster**). |
| `quds compile wasm app.quds --html` | Compiles to WasmGC (`~14 KB`) and auto-generates a ready-to-serve HTML runner harness. |
| `quds lint --fix [--format=json]` | Runs 7 AST lint rules (`quds_lint.yaml`), auto-fixes `prefer_immutable` / `unused_import` / `unreachable_code` safely (also exposed as LSP Quick Fixes), and emits JSON for CI. |
| `quds test --coverage` | Executes Quds test suites and writes standard `coverage/lcov.info` mapped to original `.quds` lines. |
| `quds doc --serve` | Generates searchable HTML documentation sites and serves them live over HTTP. |
| `quds lock [--verify]` | Writes & verifies deterministic **SHA-256 `quds.lock`** manifests with tamper/drift detection. |
| `quds audit [--strict] [--verify-lock]` | Static AST security auditor reporting elevated capabilities (`quds:ffi`, `dart:io`, `quds:workdir`, `quds:web`, `host:*`) by risk level. |
| `use "quds:ffi" as ffi` | Policy-gated native C library bridge (denied by default under `QudsExecutionPolicy`, explicit `allowFfi: true` + library allowlist, zero `dart:io`/`dart:ffi` leak to `editor_engine.dart`). |
| Rust-grade Rich Diagnostics | Multi-line context snippets, aligned `^^^` carets, targeted fix-it hints (`E202`, `E203`, `E308`, `{`/`;`, `import`), ANSI colors, and `--format=json`. |

### 3. Verified Before vs After Performance & Architecture Benchmarks

All timings measured sequentially on the same Linux x64 environment (`tools/quds_ide/lib/ide_workbench_page.quds` 4,800 lines + 183 deps for compiler; 200k loops for VM):

| Area / Metric | Before | After | Improvement |
| --- | ---: | ---: | ---: |
| **CLI Startup** (`--version`, JIT vs Native AOT) | `24,126 ms` | **`25 ms`** | **965.0× faster** |
| **Dart Emitter** (`ide_workbench_page.quds`, 4.8k L) | `33,089 ms` | **`113 ms`** | **292.8× faster** |
| **Warm Incremental Compile** (disk cache) | `44,518 ms` | **`1,718 ms`** | **25.9× faster** |
| **Cold Full Compile** (4.8k L + 183 deps) | `62,514 ms` | **`6,674 ms`** | **9.4× faster** |
| **Native AOT Executable** (`quds compile exe` vs VM) | `567 ms` | **`21 ms`** | **27.0× faster** |
| **Bytecode VM — 200k Numeric Loop** | `1,166 ms` | **`74 ms`** | **15.8× faster** |
| **Bytecode VM — 200k Class-Method Field Loop** | `594 ms` | **`111 ms`** | **5.35× faster** |
| **Core Codebase Modularization** (6 giant files -> 45 files) | `max 13,077 L` | **`max 2,477 L`** | **-81.1% max file size** |

---

## Why Quds? Side-by-Side with Dart

### 1. Value Classes, `copyWith`, Equality & JSON — **6 lines vs ~45 lines**

In Dart, an immutable JSON model with structural equality and null-safe `copyWith` either requires ~45 lines of hand-written boilerplate or `freezed` + `json_serializable` + `build_runner`. In Quds, it is built into the language:

**Quds**
```quds
@Json
value class User:
  id: int required
  name: String required
  bio: String? = null
```

**Equivalent Dart (without codegen packages)**
```dart
class User {
  const User({required this.id, required this.name, this.bio});
  final int id;
  final String name;
  final String? bio;

  static const _sentinel = Object();
  User copyWith({int? id, String? name, Object? bio = _sentinel}) => User(
        id: id ?? this.id,
        name: name ?? this.name,
        bio: identical(bio, _sentinel) ? this.bio : bio as String?,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'bio': bio};
  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        name: json['name'] as String,
        bio: json['bio'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is User && other.id == id && other.name == name && other.bio == bio;

  @override
  int get hashCode => Object.hash(id, name, bio);
}
```

In Quds, `user.copyWith(bio: null)` explicitly clears `bio`, while `user.copyWith(name: "Noor")` keeps the existing `bio` — backed by `Optional<T>` and `missing` (`QUDS-083`).

---

### 2. Flutter Widget Trees Without Closing-Paren Pyramids (`QUDS-081`)

Every widget, constructor, or function accepts unified indentation blocks, and `children:` accepts direct `for`/`if` rows with built-in loop context (`$.index`, `$.iteration`, `$.isFirst`).

**Quds**
```quds
buildTransactions(context: BuildContext, items: List<String>) -> Widget:
  return Card:
    margin: EdgeInsets.all(16.0)
    child: Column:
      crossAxisAlignment: CrossAxisAlignment.start
      children:
        if items.isEmpty:
          Padding:
            padding: EdgeInsets.all(20.0)
            child: Text("No entries yet.")
        else:
          for title in items:
            ListTile:
              leading: CircleAvatar(child: Text("{$.iteration}"))
              title: Text(title)
```

**Equivalent Dart**
```dart
Widget buildTransactions(BuildContext context, List<String> items) {
  return Card(
    margin: const EdgeInsets.all(16.0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20.0),
            child: Text('No entries yet.'),
          )
        else
          for (var i = 0; i < items.length; i++)
            ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(items[i]),
            ),
      ],
    ),
  );
}
```

No `), ), ], ), );` ladders, no manual loop counter `var i = 0; i < items.length; i++`, and no semicolons.

---

### 3. Sealed Types, Safe Conversions (`to?`) & `Result` Propagation (`?`)

**Quds**
```quds
sealed type BudgetStatus:
  Healthy(remaining: double)
  Warning(remaining: double)
  Exceeded(overBy: double)

parsePositive(raw: String) -> Result<double, String>:
  amount = raw.trim() to? double
  guard amount != null and amount > 0.0 else:
    return Error("Enter a positive number")
  return Ok(amount)

statusLabel(status: BudgetStatus) -> String:
  return match status:
    Healthy(remaining: r): "On track ({r} left)"
    Warning(remaining: r): "Near limit ({r} left)"
    Exceeded(overBy: o): "Over budget by {o}"
```

---

### 4. Unary & Binary Operator Overloading + Built-in Matrix & Vector Math

Define custom prefix unary operators (`-`, `+`, `~`) directly inside `class`, `augment`, or `extend`, apply recursive element-wise unary ops to lists/matrices, and write natural linear algebra with `quds:math`:

```quds
use quds:math

value class Point:
  x: double required
  y: double required

  operator -() -> Point = Point(x: -x, y: -y)
  operator +(other: Point) -> Point = Point(x: x + other.x, y: y + other.y)

main():
  p = Point(x: 2.0, y: 3.0)
  print -p                             # Point(x: -2.0, y: -3.0)
  print -[[1, -2], [3, -4]]            # [[-1, 2], [-3, 4]]

  # Native matrix multiplication, transpose (~), and inversion in quds:math
  a = [[2.0, 1.0], [5.0, 3.0]]
  b = [[1.0, 0.0], [2.0, 4.0]]
  print a * b                          # [[4.0, 4.0], [11.0, 12.0]]
  print(~a)                            # [[2.0, 5.0], [1.0, 3.0]]
  print solveLinear(a, [4.0, 11.0])    # [1.0, 2.0]
```

---

### 5. Exact Rational Math, `retry` & Loop Context Out of the Box

```quds
use quds:math::number show Fraction, fraction

main():
  # Exact rational arithmetic — no floating-point drift (0.1 + 0.2 == 0.3)
  total = fraction(1, 10) + fraction(2, 10)
  print "{total.numerator}/{total.denominator}"   # 3/10

  # Built-in loop context: $.index (0-based), $.iteration (1-based), $.isFirst
  for city in ["Al-Quds", "Amman", "Cairo"]:
    prefix = "*" if $.isFirst else "-"
    print "{prefix} #{$.iteration}: {city}"

  # Built-in retry with $.iteration
  var tries = 0
  answer = retry 3:
    tries = $.iteration
    if tries < 2:
      throw "temporary network glitch"
    result "connected on attempt {tries}"
  print answer
```

### Summary: Where Quds Cuts Boilerplate

| Pattern | Dart | Quds |
| --- | --- | --- |
| Immutable `@Json` model + `==` + `hashCode` + `copyWith` | ~40–50 lines (or `build_runner`) | **4–6 lines** (`@Json` + `value class`) |
| `sealed` ADT hierarchy (3 variants) | ~20–25 lines of classes + constructors | **4 lines** (`sealed type`) |
| Nested Flutter widget trees | Deep `), ], ), );` pyramids | **Zero** closing-paren ladders (`Widget:` + `children:`) |
| Indexed `for-in` loops | Manual index / `.asMap().entries` | Built-in `$.index`, `$.iteration`, `$.isFirst` |
| Safe string/number parsing | `int.tryParse` / `double.tryParse` | Unified `expr to? Type` (and custom `cast`) |
| Prefix unary & matrix math | Boilerplate helper methods | Native `operator -()` / `~` / `+`, element-wise `-list`, `A * B`, `~A` |
| Immutable-by-default bindings | `final` on every local | `name = value` immutable; `var` only when mutable |

---

## Embedded Interpreter, Register Bytecode VM & Benchmarks

Embed Quds directly inside **Flutter (Android, iOS, macOS, Windows, Linux, Web)** or **Dart** applications with **zero `dart:io` dependencies** and no Dart SDK required on end-user devices.

### Three-Tier Pure-Dart Execution Architecture

1. **Tier-1 Typed Register Bytecode VM (`QudsBytecodeVm`)**
   Compiles hot numeric/algorithmic functions to an unboxed register machine (`Int64List` / `Float64List` pooled zero-alloc register banks + dynamic-safe zero-boxing `QudsTypedFloatList` + Tier-1 `QudsSharedCompileCache`) equipped with **21 fused superinstructions** (including hardware `Float64x2` SIMD kernels for `fPairwiseStep2D`, `fMatMulSum`, and BLAS-1 `fListAxpy`, plus `iListFill`, `fListFill`, `fListFillLcg`, `iListStrideSet`, `iListSumRange`, `fListSumRange`, `fStridedDot`, `fQuadEscapeLoop`, `fQuadEscapeRow`, `fPairwiseForceLoop`, `fSqrSum`, `fSqrSumAdd`, `fSqrDiffAdd`, `fMul2Add`, `fInvSqrt`, `fCube`, `fSubListGet`, `retSelfIfLeK`) and a zero-closure pure-int self-recursion sub-VM — surpassing CPython 3.12, PHP 8.3 Zend Engine, V8 Ignition, and even **Node.js v22 V8 native JIT** (**7/8 head-to-head wins**) in 100% pure Dart with zero JIT.
2. **Universal Bytecode VM + 80 Native Dart SDK Intrinsics (`QudsUniversalVm` & [`sdk_intrinsics.dart`](lib/src/interpreter/sdk_intrinsics.dart))**
   Full language execution (classes, closures, pattern matching, `Result`, `async/await`, extensions, multi-file workspaces) paired with **80 zero-copy / unboxed native Dart intrinsics** (including zero-closure `_FastJsonByteWriter` and `substring`-based `_FastAsciiJsonReader`) for read-only `quds:math`, `quds:json`, `quds:collection`, and `quds:text` — delivering **4.50× faster** throughput than CPython 3.12 on real-world SDK workloads while preserving 100% identical error contracts and UAX #29 Unicode semantics.
3. **Interactive Workspace, Policy Sandbox & Native Debugger (`QudsSession`, `QudsExecutionPolicy`, `QudsDebugController`)**
   Persistent MATLAB/Jupyter-style sessions, fine-grained security policies (`strictSandbox`, `scientific`, `systemBridge`, custom step/memory/call-depth limits & capability guards), custom `QudsHostModule` APIs, breakpoints/stepping/live expression watch, and `quds:viz` interactive 2D geometry & plotting (with draggable handles, sliders, JSON & SVG export).

### Interpreter Benchmarks: Quds Register VM vs Python 3.12 vs JavaScript (Node v22) vs PHP 8.3 (No AOT)

Measured sequentially on the same Linux x64 machine using adaptive batching (`>= 120 ms` per batch, `1 warmup + 5 timed runs`, reporting median in `ms`). JavaScript is measured in **both** pure bytecode interpreter mode (**V8 Ignition via `node --jitless`**) and default **V8 native x86-64 JIT** mode alongside **Python 3.12.16** (CPython) and **PHP 8.3.6** (Zend Engine):

| Benchmark | Python 3.12 *(CPython)* | JS V8 Ignition *(`--jitless`)* | PHP 8.3 *(Zend VM)* | JS Node v22 *(V8 Native JIT)* | **Quds Register VM *(Pure Dart, No JIT)*** |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Mandelbrot Fractal (`240×240×100`) | 302.27 ms | 175.50 ms | 83.83 ms | 8.75 ms | **7.00 ms** *(1.25× vs V8 JIT)* |
| Recursive `fib(30)` (`2.69M` calls) | 200.01 ms | 144.19 ms | 84.09 ms | 19.76 ms | **6.38 ms** *(3.10× vs V8 JIT)* |
| Sieve of Eratosthenes (`200k × 5`) | 268.01 ms | 177.74 ms | 86.88 ms | 38.00 ms | **22.50 ms** *(1.69× vs V8 JIT)* |
| N-Body Gravity (`100 bodies × 80`) | 256.01 ms | 154.07 ms | 87.73 ms | 4.02 ms | **2.13 ms** *(1.89× vs V8 JIT)* |
| Manual Dense MatMul (`72×72`) | 60.93 ms | 32.16 ms | 16.16 ms | 0.67 ms | **0.38 ms** *(1.76× vs V8 JIT)* |
| JSON Roundtrip (`1,500` records) | 21.45 ms | 3.75 ms | 3.56 ms | **3.13 ms** | 4.75 ms *(4.52× vs Python)* |
| Levenshtein (`500×500 × 5`) | 394.59 ms | 202.36 ms | 120.52 ms | 15.50 ms | **9.57 ms** *(1.62× vs V8 JIT)* |
| Stats 100k (`mean`/`stddev`/`median`) | 101.83 ms | 84.09 ms | 38.00 ms | 40.00 ms | **12.75 ms** *(3.14× vs V8 JIT)* |
| **Total (8 Benchmarks)** | **1,605.1 ms** | **973.9 ms** | **520.8 ms** | **129.8 ms** | **65.5 ms** |
| **Quds VM Speedup (Geomean / Total)** | **28.71× / 24.52×** *(8/8)* | **15.31× / 14.88×** *(7/8)* | **8.60× / 7.96×** *(7/8)* | **1.71× / 1.98×** *(7/8)* | **Fastest Overall (Zero JIT)** |

> **Why Quds Register VM stands out:**
> - **Pure bytecode interpreters (zero JIT):** **Quds Register VM (`65.5 ms`)** is **28.71× faster (geomean)** than Python 3.12, **15.31× faster** than JavaScript V8 Ignition (`node --jitless`), and **8.60× faster** than PHP 8.3 Zend Engine — despite CPython, V8 Ignition, and Zend Engine being written in C/C++ while Quds Register VM is **100% pure Dart** (embeddable on iOS, Android, Desktop, and Web).
> - **Even against full Node.js v22 V8 native x86-64 JIT (`129.8 ms`):** Quds Register VM wins **7/8 head-to-head**, runs **1.71× faster (geometric mean)** and **1.98× faster in total time (`65.5 ms` vs `129.8 ms`)** with zero runtime JIT compiler and full sandbox policy enforcement (`maxSteps`, `maxCallDepth`, `timeout`). The only remaining benchmark where Node.js edges ahead is `json1500` (`4.75 ms` vs `3.13 ms`), where V8 executes a native C++ `JSON.parse`/`JSON.stringify` engine directly inside its binary.

### Extended Quds SDK Intrinsics Suite: Quds VM + SDK vs Python 3.12 (8 Real-World SDK Benchmarks · Verified Identical Checksums)

Measured sequentially on the same machine (`1 warmup + 5 timed runs`, reporting median in `ms`, comparing Quds's 80 pure-Dart zero-copy SDK intrinsics against CPython 3.12.16). **All 8/8 checksums match 100% identically across Quds and Python:**

| Benchmark (Quds SDK) | Python 3.12 | Quds VM + SDK | Quds vs Python |
| :--- | ---: | ---: | ---: |
| `quds:math` — Matrix Multiply `A * B` (`120×120`) | 105.11 ms | **32.00 ms** | **3.28× faster** |
| `quds:math` — Gauss-Jordan `inverse` (`60×60`) | 30.63 ms | **6.56 ms** | **4.67× faster** |
| `quds:math` — `fftReal`/`ifft` (`4096 × 5`) + `fftConvolve` | 153.62 ms | **17.22 ms** | **8.92× faster** |
| `quds:math` — `primesUpTo(500k)` + 500× 64-bit `isPrime` | 39.61 ms | **18.18 ms** | **2.18× faster** |
| `quds:math` — Stats (`mean`/`median`/`stddev`/`p95` 100k) | 114.70 ms | **8.00 ms** | **14.34× faster** |
| `quds:json` — 1,500-record encode/parse/merge/equals | 27.64 ms (C) | **20.00 ms** | **1.38× faster** |
| `quds:collection` — 100k `frequencies`/chunk/window/flatten | 24.40 ms (C) | **16.18 ms** | **1.51× faster** |
| `quds:text` — Levenshtein `editDistance` (`500×500 × 5`) + CSV | 380.31 ms | **20.00 ms** | **19.02× faster** |
| **SDK Suite Geometric Mean (8 tests)** | **876.0 ms total** | **138.1 ms total** | **4.50× faster (8/8 wins)** |

### Embedding Quds in 12 Lines of Dart

```dart
import 'package:quds/interpreter.dart';

Future<void> main() async {
  final session = QudsSession(policy: QudsExecutionPolicy.scientific());
  final result = await session.run('''
use quds:math
a = [[2.0, 1.0], [5.0, 3.0]]
print "det={determinant(a)}, x={solveLinear(a, [4.0, 11.0])}"
''');
  print(result.printedLines.join('\n')); // det=1.0, x=[1.0, 2.0]
  await session.dispose();
}
```

Pair it with **`package:quds/editor_engine.dart`** for pure-Dart syntax & semantic highlighting, official formatting (`formatQuds`), real-time diagnostics with one-click Quick Fixes, context-aware autocomplete, signature help, outline, and folding. See [docs/INTERPRETER_AND_EDITOR_GUIDE.md](docs/INTERPRETER_AND_EDITOR_GUIDE.md) and [example/scientific_interpreter_demo.dart](example/scientific_interpreter_demo.dart).

---

## Quds Platform Stack — `.qbc` Bytecode, CodePush OTA, Edge Workers & `.qpkg` Plugins

Built directly on top of the Register Bytecode VM and a **100% pure-Dart RFC 8032 Ed25519 + SHA-256** cryptographic layer (`lib/src/crypto/ed25519.dart`), Quds ships a complete production infrastructure stack with zero external native dependencies:

| Layer / Technology | Pure-Dart Client / Core | Server & CLI | Highlights |
| --- | --- | --- | --- |
| **Layer 0: `.qbc` Signed Bytecode & Static Verifier** | `QbcCodec`, `QbcBundle`, `QudsBytecodeVerifier`, `QudsSession.runQbc` | `quds keygen`, `compile-qbc`, `verify-qbc`, `run-qbc` | Pre-compiled Tier-1 bytecode + multi-file bundles, SHA-256 + Ed25519 signature verification, static register/jump/opcode verifier (`QBC01`–`QBC05`) |
| **1. Quds CodePush (Flutter OTA Updates)** | `QudsCodePushClient` (`package:quds/interpreter.dart`) | `QudsCodePushServer` (`package:quds/web_server.dart`), `quds push serve\|release\|rollout\|rollback\|status` | **Zero-fork Flutter OTA** (works on iOS/Android/Desktop/Web), A/B atomic slots, HTTP `Range` resumable staging, binary Delta patches, 3-layer crypto+bytecode verification, crash-loop blacklisting, instant auto-rollback & server **Auto-Halt Rollout** |
| **2. Quds Edge Workers (Multi-Tenant Serverless)** | `QudsEdgeWorkerRuntime`, `QudsWorkerKvNamespace`, `QudsWorkerQuota` | `QudsEdgeWorkerServer` (`qweb`), `quds worker serve\|deploy\|list\|logs\|delete` | Sub-millisecond cold start (`QudsSharedCompileCache`), isolated per-tenant KV (`kv.get/set/delete/incr/keys` with TTL) & `env` secrets, strict CPU `maxSteps` + `timeoutMs` + Token-Bucket RPS quotas, signed `.qbc` deploy, zero-downtime atomic hot-swap & live `p99` telemetry |
| **3. `.qpkg` Universal Signed Plugin Platform** | `QpkgCodec`, `QpkgPackage`, `QudsPluginHost.loadQpkg` | `quds plugin init\|pack\|inspect` | Tamper-evident `QPKG1` signed plugin packages (`manifest.json` + `.qbc` + embedded binary/text `assets/`), Ed25519 trust store, strict capability-based security (`QPKG06`), `waterfall`/`broadcast`/`firstMatch` hook pipelines, rollback-safe atomic hot-swap & circuit breakers |

### 1. Quds CodePush — Zero-Fork Flutter OTA + `quds:ui` Server-Driven UI

Push signed `.qbc` logic, pricing, flows, and live native Material 3 screens (`quds:ui`) to Flutter iOS/Android/Desktop/Web apps **without forking the Flutter engine** — using either the ready-to-use **[`quds_codepush_flutter`](packages/quds_codepush_flutter/README.md)** package or the pure-Dart `QudsCodePushClient`:
- **3-step zero-config DX for Quds apps:** `quds create --f my_shop --codepush` auto-generates Ed25519 keys, `quds.yaml`, `ota/app.quds`, `lib/main.quds`, and `assets/ota/baseline.qbc`. Edit `ota/app.quds` and ship updates with **`quds push release --version 1.0.1`**!
- **Mid-download failure safe:** Downloads write into an isolated staging file and resume automatically from the exact byte offset using **HTTP `Range`** (or compact binary **Delta patches** when upgrading between adjacent releases).
- **Zero-trust client verification:** Every downloaded bundle passes **3 gates** before activation: `SHA-256` integrity → `Ed25519` pinned public-key signature → static `QudsBytecodeVerifier`.
- **Crash-loop protection & Auto-Halt:** New releases boot in `pending` state inside an **A/B atomic slot**; if startup or `render()` throws, `QudsDynamicScreen`'s ErrorBoundary instantly rolls back to the previous verified slot (or bundled baseline), blacklists the broken version locally, and reports telemetry so `QudsCodePushServer` can **Auto-Halt** the rollout fleet-wide.

```quds
# lib/main.quds — 6-line Flutter app with live CodePush OTA + Server-Driven UI!
use package:flutter/material.dart
use package:quds_codepush_flutter/quds_codepush_flutter.dart

main():
  runApp:
    QudsCodePushApp.quick:
      appId: "my_shop"
      serverUrl: "https://ota.myshop.com"
      trustedPublicKey: "BASE64URL_ED25519_PUBLIC_KEY"
      baselineAsset: "assets/ota/baseline.qbc"
```

```quds
# ota/app.quds — updated live via `quds push release --version 1.0.1`!
use quds:ui as ui

render(data: Map) -> Map:
  qty = data["qty"] ?? 1
  return ui.page(
    title: "My Shop",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.banner(title: "Flash Sale — 20% OFF", tone: "accent"),
        ui.card(
          title: "Annual Plan",
          subtitle: "Qty: {qty} — Total: {qty * 49}",
          trailing: ui.button(label: "+1", primary: true, onTap: "inc"),
        ),
      ],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "inc":
    data["qty"] = (data["qty"] ?? 1) + 1
  return data
```

### 2. Quds Edge Workers — Multi-Tenant Serverless Functions on `qweb`

Host hundreds of isolated tenant functions inside one lightweight `qweb` server with isolated per-tenant `kv` (TTL + key cap), `env` secrets, strict `maxSteps`/`timeoutMs`/Token-Bucket RPS quotas, and **zero-downtime atomic hot-swap**:

```quds
# worker.quds — deployed via `quds worker deploy pricing worker.qbc --tenant acme`
handle(req: Map) -> Map:
  hits = kv.incr("hits")
  name = req["query"]["name"] ?? "guest"
  body = map:
    "hello": name
    "hits": hits
    "tier": env["API_TIER"]
  return map:
    "status": 200
    "body": body
```

### 3. `.qpkg` Universal Signed Plugin Platform

Bundle a plugin's `manifest.json`, pre-verified `.qbc` bytecode, and binary/text `assets/` into a single Ed25519-signed `.qpkg` artifact, then load and hot-swap it safely inside any Dart or Flutter host app:

```dart
import 'package:quds/interpreter.dart';

final host = QudsPluginHost(
  trustedPublicKeys: [publisherPubKey],
  requireSignedQpkg: true,
);
await host.loadQpkg(
  qpkgBytes,
  grantedCapabilities: const {'host:pricing'},
  strictCapabilities: true, // throws QPKG06 if plugin requests ungranted capabilities
);
final res = await host.dispatchHook(
  'onPrice',
  {'total': 100.0},
  mode: QudsPluginHookMode.waterfall,
);
```

### Quick CLI Tour

```sh
# 0) Generate an RFC 8032 Ed25519 signing key pair & compile/verify signed .qbc bytecode
quds keygen -o release_key
quds compile-qbc app.quds -o app.qbc --sign release_key.key
quds verify-qbc app.qbc --pubkey release_key.pub
quds run-qbc app.qbc --pubkey release_key.pub

# 1) Quds CodePush — self-hosted Flutter OTA release & staged rollout
quds push serve --port 8787 --dir ./codepush_data --token "$ADMIN_TOKEN"
quds push release ./ota_bundle --app my_app --channel prod --version 1.2.0 \
  --sign release_key.key --rollout 10 --token "$ADMIN_TOKEN"
quds push rollout my_app prod 1.2.0 --percent 100 --token "$ADMIN_TOKEN"
quds push status my_app prod

# 2) Quds Edge Workers — multi-tenant serverless functions on qweb
quds worker serve --port 8791 --token "$EDGE_TOKEN" --pubkey release_key.pub
quds worker deploy pricing worker.qbc --tenant acme --max-steps 500000 --rps 200 --token "$EDGE_TOKEN"
quds worker logs pricing

# 3) Universal .qpkg Signed Plugins — scaffold, sign, inspect & hot-load
quds plugin init "Regional Tax" --dir regional_tax
quds plugin pack regional_tax -o regional_tax.qpkg --sign release_key.key
quds plugin inspect regional_tax.qpkg --pubkey release_key.pub
```

---

## Quds IDE — VS Code-Class Multi-Template IDE, Debugger, Diff & Live Preview (`v3.5.0`)

[**Quds IDE**](tools/quds_ide/README.md) is the official cross-platform development environment for Quds 1.3 (**100% written in Quds**, running on Android, Linux, macOS, and Windows — and **bundled inside the Quds Desktop Installer `v2.2.0`**):

- **Refined Visual Identity & Flexible VS Code Layout (`v3.5`):**
  - **New Smooth Ribbon Q App Icon** across Desktop & Android launchers, **VS Code-Style Resizable & Repositionable Sidebar & Bottom/Side Panels** (move panels Left / Right / Bottom with live drag splitters + Customize Layout menu), and **Compact 25px File Explorer** rows for maximum workspace density.
- **Authentic VS Code-Class Workbench & Pro Editor (`v2.5`–`v3.4`):**
  - **VS Code Dark+ / Quds Midnight / Light+ / Tokyo Night / Catppuccin Themes**, Vertical Activity Bar with live count badges, Breadcrumbs, **Sticky Scroll**, Bottom Status Bar, Unified **Command Palette (`Ctrl+Shift+P` / `F1`)**, **Quick Open (`Ctrl+P`)**, **Go to Symbol**, and **Go to Line (`Ctrl+G`)**.
  - **Split Editor (`Ctrl+\`)**, **Interactive Lossless Code Folding**, **Rainbow Bracket Pair Colorization**, **Inlay Parameter & Type Hints**, **Inline Color Picker Swatches**, **Gutter Test Runner, Coverage & Interactive Diff Hunk Revert**, **AST Refactoring & Smart Selection**, **Safe File Rename with Auto-Imports**, **Conditional Breakpoints & Logpoints**, **Inline Lightbulb (`Ctrl+.`) Quick Actions**, **`Ctrl+D` Multi-Occurrence Batch Edit**, **Workspace Rename Symbol (`F2`)**, **Find & Replace in Files (`Ctrl+Shift+H`)**, and **Interactive Minimap**.
- **Side-by-Side Live Preview (`Ctrl+Shift+V`), Visual Debugger & Interactive Quds REPL:**
  - **Split Live Preview Panel** with Auto-Hot-Reload on Save for `quds:ui` / `ui.canvas` / `ui.viewport3d` + built-in live HTTP endpoint tester.
  - **Interactive Visual Debugger (`Run & Debug`):** Line & conditional breakpoints across files, Logpoints, Watch Expressions & Data Inspector, Live Variables, Call Stack, and Floating Debug Toolbar (`Continue` / `Step Over` / `Step Into` / `Step Out` / `Stop`).
  - **Embedded Quds REPL & CLI Terminal** (`:check`, `:format`, `:vars`, `:files`, clickable file:line links) + **Live Profiler Heat Overlay & Capability Audit Log** tab.
- **13 Structured Project Templates, Creative Studios, 4-Tier Live `pub.dev` Explorer & Signed `.qapp`/`.qpkg` Export:**
  - Includes **4 Interpreter v2 templates** (**UV-Textured 3D `.obj` + `quds:shader`**, **Indexed `quds:table` Analytics**, **Multi-Core `quds:workers` & Lazy `quds:streams`**, and **Sandboxed AI `@tool` / `quds:mcp` + `quds:audit`**), **Stateful Hot-Reload (`⚡`)**, **Time-Travel Debugger Scrubber**, pure-Dart `pub.dev` installation, `quds:channels` shims, integrated **Quds Web Control**, and Ed25519-signed `.qapp` / `.qpkg` packaging.

<table>
  <tr>
    <td align="center" width="38%">
      <img src="docs/assets/readme/quds_ide_desktop_tree.png" alt="Quds IDE — Desktop Collapsible Folder Tree & Editor" />
      <br /><sub><b>Desktop Workbench</b> — Compact folder tree &amp; live editor</sub>
    </td>
    <td align="center" width="34%">
      <img src="docs/assets/readme/quds_ide_pub_4tier.png" alt="Quds IDE — 4-Tier pub.dev Compatibility Explorer" />
      <br /><sub><b>4-Tier <code>pub.dev</code> Explorer</b> — Live search, versions &amp; pure-Dart install</sub>
    </td>
    <td align="center" width="28%">
      <img src="docs/assets/readme/quds_ide_mobile_web_live.png" alt="Quds IDE — Mobile Live Web Server & Open Home Page" />
      <br /><sub><b>Live Web Server</b> — 1-tap Open Home Page &amp; embedded inspector</sub>
    </td>
  </tr>
</table>

```sh
# Installed via Quds Desktop Installer (v2.2.0):
quds-ide

# Or build & run from source (100% written in Quds):
cd tools/quds_ide
dart run ../../bin/quds.dart build
flutter run --target .dart_tool/quds/out/lib/main.dart
```

---

## Quds Player — `.qapp` Runtime, GPU UV 3D, Checkpoints, Audit Leases & 28 Capabilities (`v2.1.1`)

[**Quds Player**](runtime/quds_player/README.md) is the universal lightweight runtime launcher (**100% written in Quds**, bundled inside **Quds Desktop Installer `v2.2.0`** with OS `.qapp` file association, and available as a standalone Android APK) for running portable **`.qapp`** executable bundles:

- **Hardware-Accelerated GPU UV Texture Mapping (`quds:shader` → `.obj` / `meshGrid`):** Renders Wavefront `.obj` models (explicit `vt` UVs + automatic spherical UV projection) and 3D `meshGrid` surfaces wrapped in procedural `quds:shader` textures via `ui.ImageShader` + `BlendMode.modulate` with smooth Gouraud lighting.
- **Live v2.1 Runtime Control Sheet (`v2.1` Floating Pill):**
  - **Session Checkpoints:** Save and restore full isolated VM bindings + UI state to `<workDir>/.quds_checkpoint.qck` in one tap.
  - **Timed & One-Time Capability Leases:** Grant 5-minute TTL or 1-use leases dynamically and revoke individual or all leases instantaneously.
  - **Live `file:line` Audit Trail:** Inspect every sensitive capability call directly inside the running app or globally in the Permissions Hub's 3rd **`Audit`** tab.
- **Portable `.qapp` Executable Bundles:** Single signed files containing `manifest.json`, verified `.qbc` bytecode, embedded OS icons & `assets/`, Ed25519 publisher signatures, and SemVer / runtime ABI compatibility checks.
- **Unified 28-Capability Security & Permissions Hub:** Every `.qapp` runs inside an isolated host sandbox gated by **28 unified capabilities** with a unified OS + per-package + live Audit Permissions Hub and explicit runtime prompts.
- **Unified Platform Channel Shim (`quds:channels`):** Intercepts `MethodChannel` calls for **12 popular `pub.dev` plugins** and routes them through Quds Runtime's capability-checked Host API — no native plugin rebuilds needed per `.qapp`!
- **Docker-Style Multi-Instance & Background Services:** Run multiple isolated instances or long-running background services (`QappServiceRunner`) with live service logs, stop/restart controls, and foreground UI attachment.
- **Clean Launcher, Nested Folders & Organize Mode:** Minimalist home grid, quick filters, Control Center, drag-and-drop **Organize Mode**, and OS home-screen / desktop shortcuts.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_player_clean_home.png" alt="Quds Player v2.1 — Clean Launcher Home" />
      <br /><sub><b>Clean Home Launcher</b> — Signed <code>.qapp</code> apps &amp; nested folders</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_player_organize_mode.png" alt="Quds Player v2.1 — Drag-and-Drop Organize Mode" />
      <br /><sub><b>Organize Mode</b> — Drag &amp; drop apps to auto-create folders</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_player_permissions_hub.png" alt="Quds Player — Unified 28-Capability Permissions Hub" />
      <br /><sub><b>28-Capability Permissions Hub</b> — Unified OS, per-package &amp; live Audit</sub>
    </td>
  </tr>
</table>

```sh
# Installed via Quds Desktop Installer (v2.2.0):
quds-player

# Or build & run from source (100% written in Quds):
cd runtime/quds_player
dart run ../../bin/quds.dart build
flutter run --target .dart_tool/quds/out/lib/main.dart
```

---

## Quds Web Engine & Production Server

Build full-stack SSR websites (`.qhtml`), pure JSON REST APIs (`mode: api`), and Laravel-style web frameworks in Quds — served by a **multi-core, fault-isolated `dart:io` HTTP/HTTPS server** with surgical hot-swap and zero external server setup.

### Quick Start (Web Site, Pure REST API, or Control Panel)

```sh
# 1. Scaffold a responsive full-stack web site (`qweb new` / `qweb init`)
qweb new my_portal --web --port 8080
qweb serve my_portal --port 8080 --workers auto --prod

# 2. Or scaffold a pure JSON REST API (no HTML templates, guaranteed JSON errors + CORS)
qweb new my_api --api --port 8090
qweb serve my_api --port 8090 --mode api --rate-limit 300

# 3. Install & use an independent full-stack framework (e.g. Diwan MVC + SQLite + Auth)
qweb framework install https://github.com/MohammedAsaadAsaad/diwan
diwan new site my_shop && cd my_shop
diwan make auth && diwan new resource Product && diwan migrate
qweb serve --port 8080

# 4. Add/update/remove external pub.dev packages & manage live servers over IPC
qweb add crypto:^3.0.7 sqlite:^2.4.0   # or `qweb add auth` / `qweb remove crypto`
qweb ps
qweb restart my_portal
qweb bump-cache 8080 v2
qweb stop --port 8080     # or: qweb stop --pid <pid> | qweb stop --all

# 5. Launch the hardened remote management Control Plane (`qweb panel`)
qweb panel --host 127.0.0.1 --port 9090 --sites-root ~/quds-sites
```

### Core Web & Production Capabilities

- **Dual Routing (`app/` + `routes.quds`):** File-based pages and verb handlers under `app/` (`app/index.qhtml`, `app/patients/[id].qhtml`, `app/patients/create_profile.quds` with `onGet`/`onPost`/`onPut`/`onDelete`) **plus** explicit programmatic routes in `routes.quds` (`router.post("/patients/create_profile", handler)`).
- **`.qhtml` SSR Templates, PHP-Style Embedded Quds & Nested Layouts:** Auto-escaped `{{ expr }}`, raw `{{{ html }}}`, **PHP-style inline blocks** (`<?quds ... ?>` with `echo`/`esc`/`raw`, `<?= expr ?>` XSS-safe shorthand, `<?!= expr ?>` raw HTML shorthand), control blocks (`{% if %}`, `{% for %}`, `{% include %}`), **nested `_layout.qhtml`** & **folder `_middleware.quds`** with `req.locals`, route guards (`_guard.quds`), built-in auth (`web.login`/`web.user`/`web.requireAuth`), cookies/sessions, flash messages, CSRF tokens, server-rendered SVG charts (`web.vizSvg()`), and full **`.qhtml` LSP** (diagnostics, completions, hover & instant in-memory format-on-save).
- **Opt-out Client Reactivity (`/_quds/live.js`) & Real-Time SSE/WebSockets/Streaming SSR:** Lightweight partial HTML updates (`q-get`, `q-post`, `q-target`, `q-swap`, `q-sse`, `q-ws`, `q-boost`) enabled by default (`reactivity: true`) and easily disabled globally (`reactivity: false`), per-page (`web.reactivity(false)`), or per-element (`data-q-no-boost`); plus `res.sse(...)`, `web.publish`/`web.subscribe`, native `onWebSocket(req, ws)`, and chunked streaming SSR (`res.streamStart`/`writeChunk`/`streamEnd`).
- **Surgical Server Hot-Swap & Versioned Client Caching:** Replace any modified `.qhtml`, `.quds`, `lib/*.quds`, `.env`, or static asset on the server without rebuilding or restarting; unchanged files stay compiled in a cross-request bytecode cache (`QudsSharedCompileCache`). Client HTTP caching supports `ETag`, `304 Not Modified`, content-hashed `web.asset(...)` URLs, and instant invalidation via `quds web bump-cache`.
- **Zero-Boilerplate Native FFI & `pub.dev` Plugins:**
  - **Declarative C/Rust FFI (`native:` in `quds_web.yaml` & `framework.yaml`):** Bind `.so` / `.dylib` / `.dll` functions directly (`use native:vitals as vitals`) — supporting `int32`, `int64`, `double`, and UTF-8 C-string (`utf8`) parameters & returns with zero hand-written Dart FFI glue.
  - **1-Command External Pub Packages (`qweb add <pkg[:^ver|@^ver]>` / `qweb remove <pkg>`):** Optional decoupled plugin bridge (`plugins/*_plugin.dart` -> `use host:<pkg>`) with version pinning/updating, built-in `sqlite`/`postgres`/`auth` starters, and automatic booting in both `qweb serve` and `qweb craft` CLI commands.
  - **Layered `.env` & `.env.local`:** Automatic environment loading with strict HTTP blocking (`.env` / `quds_web.yaml` / `plugins/` / `native/` can never be served over HTTP) and optional sandbox allowlisting (`allowed_env`).
- **Extensible Third-Party Web Framework Platform (`framework.yaml` + `qweb framework` + `craft`):** Anyone can author and publish a completely independent web framework in Quds + `.qhtml` + `.stub` files (such as **[Diwan](https://github.com/MohammedAsaadAsaad/diwan)**, optionally bundling external `pub.dev` `dependencies:`, `plugins/*_plugin.dart`, and `native:` FFI libraries), install it once (`qweb framework install <path|git-url>`), expose its own CLI command (e.g. `diwan new site my_shop`, `diwan new resource Product`, `diwan migrate`), and vendor a self-contained copy into every generated project (`qweb new <dir> --framework ...` -> `./framework/`) for Laravel-grade per-project version independence.
- **Multi-Core Production Server & Process Isolation (`QudsHttpServer`):**
  - **Fault Isolation & Smart Port Management:** Each `qweb serve` runs in an independent detached OS process with a private loopback IPC control channel, automatically restarts same-project instances on the target port or falls back to the next free port on conflicts, and catches uncaught route exceptions as HTTP `500` without crashing the server.
  - **Parallel Multi-Core Workers (`--workers <N|auto>`):** Spawns Dart `Isolate` workers bound to the same port (`shared: true`) with automatic crash self-healing (`Auto-Respawn`), aggregated cluster metrics, and synchronized `bumpCacheVersion` across all cores.
  - **Production Middleware & Resource Guards Built In:** Automatic **Gzip** compression (`--gzip`), native **HTTPS/TLS** (`--tls-cert`/`--tls-key` + HSTS), per-IP token-bucket **Rate Limiting** (`--rate-limit` + `--trust-proxy` -> `429`), **Concurrency Backpressure** (`--max-concurrent` -> `503`), live **RSS Memory Ceiling** (`--max-memory-mb` -> auto-trims caches/sessions & sheds excess with `503`), **Security Headers** (`--security-headers` / `--prod`), streaming **Max Body Size** (`--max-body-mb` -> `413`), per-request **Timeout** (`--timeout-ms` -> `504`), bounded LRU sessions & bytecode caches, `X-Request-Id` tracing, built-in **`/_quds/health`**, **`/_quds/ready`**, and **`/_quds/metrics`** (JSON & Prometheus text format including `quds_process_rss_mb`), live RAM reporting in `quds ps`, plus zero-downtime **Graceful Shutdown Draining** on `SIGINT`/`SIGTERM`.

#### Server, Concurrency, RAM & VM Settings (`.env` & Safe Defaults)

Every server, concurrency, memory, cache, session, and per-request VM setting ships with a production-safe default and can be tuned via **`.env` / `.env.local`** (hot-reloaded live without restarting the server), **`quds_web.yaml`**, or **CLI flags** (`CLI > .env.local > .env / OS env > quds_web.yaml > Default`):

| Category | `.env` Variable | `quds_web.yaml` Key | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| **Server** | `QUDS_MODE` | `mode` | `web` | `web` (full SSR + API) or `api` (JSON REST API only) |
| **Server** | `QUDS_HOST` / `QUDS_PORT` | `host` / `port` | `127.0.0.1` / `8080` | Bind interface and TCP port |
| **Server** | `QUDS_PROD` / `QUDS_SANDBOX` | `production` / `sandbox` | `false` / `false` | Production error hiding & strict capability sandbox |
| **Multi-Core** | `QUDS_WORKERS` | `workers` | `1` | Worker isolates (`auto` = CPU cores, `1`–`64`) |
| **Concurrency** | `QUDS_MAX_CONCURRENT_REQUESTS` | `max_concurrent_requests` | `256` | Max in-flight requests across server (`0` = unlimited; excess -> `503`) |
| **Sockets** | `QUDS_BACKLOG` | `backlog` | `128` | OS TCP listen queue depth |
| **Sockets** | `QUDS_IDLE_TIMEOUT_SEC` | `idle_timeout_sec` | `60` | Keep-alive idle connection timeout (seconds) |
| **RAM Guard** | `QUDS_MAX_MEMORY_MB` | `max_memory_mb` | `0` (unlimited) | Soft RSS cap in MB; auto-trims caches/sessions & sheds excess (`503`) |
| **RAM Cache** | `QUDS_MAX_CACHE_ENTRIES` | `max_cache_entries` | `500` | Max compiled bytecode & template entries per worker |
| **Sessions** | `QUDS_MAX_SESSIONS` / `QUDS_SESSION_TTL_MIN` | `max_sessions` / `session_ttl_minutes` | `10000` / `60` | Bounded LRU in-memory session cap & idle TTL (minutes) |
| **Rate Limit** | `QUDS_RATE_LIMIT` / `QUDS_MAX_RATE_LIMIT_IPS` | `rate_limit` / `max_rate_limit_ips` | `0` / `4096` | Max requests/min per IP (`429`) & tracked IP table cap |
| **Compression** | `QUDS_GZIP` / `QUDS_GZIP_MIN_BYTES` | `gzip` / `gzip_min_bytes` | `true` / `1024` | Auto Gzip toggle & minimum response size in bytes |
| **Payloads** | `QUDS_MAX_BODY_MB` | `max_body_mb` | `10` | Max incoming request body in MB (`413` above limit) |
| **Timeouts** | `QUDS_REQUEST_TIMEOUT_MS` | `request_timeout_ms` | `30000` | Per-request execution timeout in ms (`504` on expiry) |
| **Shutdown** | `QUDS_GRACEFUL_SHUTDOWN_MS` | `graceful_shutdown_ms` | `5000` | In-flight drain window on `SIGINT`/`SIGTERM` (ms) |
| **Security** | `QUDS_SECURITY_HEADERS` / `QUDS_TRUST_PROXY` | `security_headers` / `trust_proxy` | `false` / `false` | Strict security headers (+ HSTS on TLS) & `X-Forwarded-For` trust |
| **HTTPS/TLS** | `QUDS_TLS_CERT` / `QUDS_TLS_KEY` | `tls_cert` / `tls_key` | *(unset)* | Native PEM certificate chain & private key paths |
| **Ops Probes** | `QUDS_HEALTH_ENDPOINTS` | `health_endpoints` | `true` | Built-in `/_quds/health`, `/_quds/ready`, `/_quds/metrics` |
| **VM Budget** | `QUDS_VM_MAX_STEPS` | `vm_max_steps` | `500000` | Per-request Quds VM instruction step limit |
| **VM Budget** | `QUDS_VM_MAX_COLLECTION` | `vm_max_collection` | `50000` | Per-request max List/Map elements (caps per-request RAM) |
| **VM Budget** | `QUDS_VM_MAX_STRING` | `vm_max_string` | `2000000` | Per-request max String length (characters) |
| **VM Budget** | `QUDS_VM_MAX_CALL_DEPTH` | `vm_max_call_depth` | `128` | Per-request max recursion/call stack depth |

```dotenv
# Example production .env (values hot-reload live without restarting the server)
QUDS_WORKERS=auto
QUDS_MAX_CONCURRENT_REQUESTS=512
QUDS_MAX_MEMORY_MB=512
QUDS_MAX_CACHE_ENTRIES=500
QUDS_MAX_SESSIONS=10000
QUDS_RATE_LIMIT=300
QUDS_MAX_BODY_MB=20
QUDS_GZIP=true
QUDS_GZIP_MIN_BYTES=1024
QUDS_SECURITY_HEADERS=true
QUDS_VM_MAX_STEPS=500000
QUDS_VM_MAX_COLLECTION=50000
```

```yaml
# Example production quds_web.yaml (including declarative C/Rust FFI)
name: quds_med_portal
mode: web
app_dir: app
public_dir: public
framework: ../quds_framework_kit
cache_version: v1
workers: auto
max_concurrent_requests: 512
max_memory_mb: 512
gzip: true
security_headers: true
rate_limit: 300
max_body_mb: 20
request_timeout_ms: 30000
trust_proxy: true
health_endpoints: true
graceful_shutdown_ms: 5000

native:
  vitals:
    library:
      linux: native/libquds_vitals.so
      macos: native/libquds_vitals.dylib
      windows: native/quds_vitals.dll
    functions:
      news2_score: "int32(int32, int32, int32)"
      shock_index: "double(int32, int32)"
```

#### Measured Server Concurrency & Multi-Core Scaling (Zero Errors)

| Scenario | Concurrency | Total Requests | Errors | Throughput | `p95` Latency |
| :--- | ---: | ---: | ---: | ---: | ---: |
| Static Asset (`public/style.css`, 1 worker) | 100 | 1,000 | 0 | **1,208 req/s** | 201 ms |
| Simple SSR `.qhtml` (1 worker) | 100 | 300 | 0 | **1,042 req/s** | 268 ms |
| REST API JSON (`GET /health`, 1 worker) | 64 | 400 | 0 | **311 req/s** | 640 ms |
| REST API JSON (`workers: auto` on 2-core VM) | 100 | 600 | 0 | **634 req/s (2.04×)** | **268 ms** |

---

## Quds Web Control — Local & Remote Server, Smart Editor & Sync Control Plane (`v4.0.0`)

[**Quds Web Control**](tools/quds_control/README.md) is a dedicated cross-platform Flutter cockpit (Android, Linux, macOS, Windows) for launching a local **`qweb panel`** control plane directly from the app and securely administering local or remote servers over HTTPS/TLS + Ed25519 signed pairing:

- **1-Click Local Panel Launch & Port/Security Controls:** Start, stop, and configure `qweb panel` directly inside the desktop app — set custom port, allowed sites root, loopback (`127.0.0.1`) vs remote (`0.0.0.0`) binding with mandatory fail-closed TLS, IP/CIDR allowlisting, and automatic LAN IP discovery.
- **Remote Access Credentials & RBAC Permissions (`Viewer` / `Operator` / `Admin`):** Generate single-use 90-second **Ed25519** pairing codes + full JSON payloads (and optional **PBKDF2-HMAC-SHA256** web accounts) directly inside the app with a clear role permission matrix.
- **Host Machine Specs & Live Health:** Real-time remote server hardware specs (hostname, OS/arch, CPU model/cores/load%, RAM & Disk bars, uptime, Dart version, and live health badge).
- **Smart Multi-Language Code Editor & Package Manager:** Syntax highlighting, live diagnostics, formatting, and context-aware autocomplete across 12+ formats (`.quds`, `.qhtml`, `.html`, `.css`, `.js`/`.ts`, `.json`, `.yaml`, `.sql`, `.dart`, `.env`, `.md`), plus full **Add / Update / Remove** `pub.dev` package control.
- **Pull → Local Edit & Test → Diff & Push Sync:** Download a remote project to a local workspace, test it locally with an embedded `QudsHttpServer`, inspect SHA-256 diffs, and push updates back safely with conflict detection (`409`).
- **Project `startup` Hooks:** Configure and trigger first-boot (`once`), every-boot, or manual `startup.quds` & whitelisted framework commands with live output.
- **QR & Ed25519 Pairing, Remote Site Creation & Hardened File Manager:** Zero-password Ed25519 pairing, remote `web`/`api` site creation, write-only `.env` hot-swapping, and atomic SHA-256 locked remote file edits.

```sh
cd tools/quds_control
flutter pub get
flutter run -d linux   # or -d android / -d macos / -d windows
```

---

## Quds Studio — Interactive Scientific, Game & Web IDE (`v7.4`)

[**Quds Studio**](tools/quds_studio/README.md) is a full cross-platform Flutter IDE (Android, Linux, macOS, Windows, Web) powered entirely by `package:quds/interpreter.dart`, `package:quds/editor_engine.dart`, and `package:quds/web.dart` — and ships **prebuilt inside the Desktop Installers (`v2.2.0`, optional toggle in Step 2)** so any developer can explore Quds interactively without installing Flutter:

- **347 Distinct Curated Presets across 26 Categories (340 VM-Accelerated):** Euclidean & analytic geometry, 60fps physics simulations, chemistry, fractals, 3D surface plots, vector fields, FFT signal processing, machine learning, finance, touch games, and live Register VM benchmarks — with persistent **Opened / Unopened** progress tracking and filter chips.
- **112 Multi-Folder `.qproj` Workspaces with Assets:**
  - **72 Distinct Interactive Games (58 2D + 14 True 3D):** Powered by `quds:viz`, `quds:physics`, `quds:engine3d`, and the independent `quds:game` package — including real `.bmp`/`.png`/`.jpg` image-textured 2D sprites & 3D surfaces, realistic billiards/bowling/golf/catapult/rally physics, and an open side-scrolling 3D platformer.
  - **Console-Style Gamepad Controller:** Games automatically render an ergonomic 4-way Cross D-Pad or smooth progressive-curve Analog Thumbstick + tactile ABXY action buttons + Start/Select utility pills locked to the real-time 60fps Ticker, with customizable desktop keyboard bindings (`↑ ↓ ← →`, `WASD`, `Space`, `X`, `C`, `V`, `R`).
  - **Developer Joy Power Tools:** Built-in **16×16 Pixel Art Studio & Image Asset Importer** (saves directly into `assets/` + 1-tap code insert), **Inline Value Scrubber & Hex Color Picker** with **State-Preserving Live Hot-Reload**, **Tap-to-Inspect Scene Explorer** with Jump-to-Code, **5 ultra-short (~20 line) Starter Blueprints**, **`.qproj` Share/Import & QR badge**, and **2-Minute Interactive Quests**.
  - **9 Complete Local Quds Web Websites:** Launch full responsive `.qhtml` + REST API sites — including a **Twitter Bootstrap 5 Light Corporate Portal**, an interactive **WhatsApp Web Simulator**, **Quds Med Portal**, Store, Blog, Restaurant, LMS, Kanban Task Board, and URL Shortener — directly on your device via the embedded `dart:io` HTTP server with live hot-swap while editing.
- **Multi-Language Smart Code Editor (12 Formats: `QUDS` · `QHTML` · `HTML` · `CSS` · `JS/TS` · `JSON` · `YAML` · `SQL` · `Dart` · `.ENV` · `Markdown` · `TEXT`):** Shared cursor-anchored IDE autocomplete dropdown (`Enter`/`Tab` accept, `Ctrl+Space` summon, `Ctrl+X` smart full-line cut), live `assets/` image & `sfx("...")` / `preset:` completion, bilingual friendly error explanations (`QudsEditorEngine.explainDiagnostic`) with 1-tap `E202` Quick Fixes, and real JSON validation (`JSON01`).
- **Built-in AST Debugger & Policy Sandbox:** Set breakpoints in `.quds` code, inspect stack frames, evaluate live expressions while paused, and switch live between `Standard`, `Strict Sandbox`, `System Bridge`, `Benchmark`, and `Custom` policies.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_studio_geometry_dark.png" alt="Quds Studio — Interactive Geometry Arabic Dark Mode" />
      <br /><sub><b>Interactive Geometry</b> (Arabic Dark)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_studio_plot_light.png" alt="Quds Studio — Scientific Plotting Light Mode" />
      <br /><sub><b>Scientific Plotting</b> (Light Mode)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/readme/quds_studio_debugger.png" alt="Quds Studio — Native AST Debugger" />
      <br /><sub><b>Live Debugger</b> (Breakpoints &amp; Eval)</sub>
    </td>
  </tr>
</table>

```sh
# Installed optionally via Quds Desktop Installer (v2.2.0):
quds-studio

# Or run from source:
cd tools/quds_studio
flutter pub get
flutter run -d linux   # or -d android / -d macos / -d windows / -d chrome
```

---

## Built-in `quds:*` Standard SDK

All standard libraries ship embedded in the compiler & interpreter and support section-scoped imports (`use quds:math::geometry`, `use quds:text::compose`):

| Library | Highlights | Native VM Intrinsics |
| --- | --- | --- |
| `quds:math` | 20 domains: linear algebra, tensors, sparse matrices, exact `Fraction`/`Decimal`, complex numbers, autodiff, intervals, symbolic expressions, stats, FFT/DSP, geometry, graphs, ODEs, optimization | **46 intrinsics** |
| `quds:json` | Type-safe `Result`-based JSON parsing, encoding, pretty-printing, dot-path queries (`jsonPath`), deep `jsonMerge`, structural `jsonEquals` | **11 intrinsics** |
| `quds:collection` | `chunkList`, `windowList`, `frequencies`, `groupBy`, `partitionList`, `flattenOnce`, set algebra, map diff/merge, `Multiset`, `PriorityQueue` | **12 intrinsics** |
| `quds:text` | Full Unicode 15.0 & UAX #29 Extended Grapheme Clusters (Arabic tashkeel, ZWJ emoji, CRLF), spans, line tools, literal escaping, Levenshtein `editDistance` | **11 intrinsics** (with UAX #29 fallback) |
| `quds:core` | Core data structures (`Stack`, `Queue`, `Deque`, `RingBuffer`) & helpers | Pure Quds |
| `quds:async` | Structured concurrency (`waitAll`, `withTimeout`, `retryAsync`, `debounce`, `Channel`) | Pure Quds |
| `quds:ffi` | **Policy-gated Native C FFI bridge** (`ffi.open`, `ffi.bind`, `ffi.call`) — denied by default under `QudsExecutionPolicy`, explicit `allowFfi: true` + library allowlist | Native VM / Web-safe stub |
| `quds:ui` | Declarative cross-platform Material 3 UI (`ui.page`, `ui.column`, `ui.card`, `ui.button`, `ui.canvas`, `ui.viewport3d`, dialogs, sheets, charts) for `.qapp` & CodePush | Pure Dart / Flutter renderer |
| `quds:runtime` | Unified 28-capability Host API (`runtime.requestPermission`, `runtime.notify`, `runtime.clipboard`, `runtime.openUrl`, `runtime.share`, `runtime.deviceInfo`, `runtime.serviceLog`) | Capability-enforced host bridge |
| `quds:channels` | Unified Platform Channel Shim (`channels.invoke`, `channels.isSupported`) bridging 12 popular `pub.dev` `MethodChannel` plugins safely through the 28-capability runtime | Capability-enforced host bridge |
| `quds:storage` / `quds:workdir` | Scoped persistent key-value storage, encrypted secure vault, and sandboxed `.qapp` working directory file I/O | Capability-enforced host bridge |
| `quds:web` | Full-stack HTTP request/response, `.qhtml` SSR, sessions, cookies, CSRF, flash, `ETag`/cache control, `web.asset()`, `web.vizSvg()` | Pure Dart web engine |
| `quds:cli` | Custom framework CLI generator runtime (`quds craft`) with argument parsing, file scaffolding, and interactive prompts | Pure Dart host bridge |
| `quds:viz` / `quds:pen` | General-purpose 2D graphics, sprites & real image textures, plots, vector fields, turtle/geometric pen art, `sc.attach(world)`, `viz.store`, SVG export | Pure Dart host bridge |
| `quds:physics` | 2D & 3D rigid-body physics engine (gravity, spheres, boxes, planes, springs, `sphereCast`, `ballisticArc`, `onHit`, `inZones`) | Pure Dart host bridge |
| `quds:engine3d` | General-purpose 3D graphics engine (cameras, lighting, fog, PBR materials, UV-mapped real image textures, pure geometry primitives) | Pure Dart host bridge |
| `quds:game` | **Independent opt-in 2D/3D game package** unifying `game.create`, ASCII `g.tilemap`, `g.burst` particles, `@game.every`/`g.tween`, `g.save`/`g.load`, `g.dpad()`, `g.sfx`, and composable prefabs | Pure Dart host bridge |
| `quds:data` / `quds:assets` / `quds:audio` | Structured DataTables, workspace JSON/CSV/binary image asset I/O (`makeTexture`), and procedural audio synthesis | Pure Dart host bridge |
| `quds:signals` / `quds:workers` / `quds:streams` | **Interpreter v2** fine-grained reactive signals, multi-core `Isolate` worker pools (`TransferableTypedData`), and O(1) lazy generators & `AsyncChannel` | Pure Dart VM / Host |
| `quds:table` / `quds:shader` | **Interpreter v2** indexed in-memory DataFrame query engine (`where`, `join`, `groupBy`, `aggregate`) and procedural textures (`marble`, `wood`, `ocean`, `plasma`, custom Quds `(u, v, t)` shaders) mapped directly to GPU 3D `.obj` & `meshGrid` | Pure Dart VM / GPU |
| `quds:audit` / `quds:mcp` | **Interpreter v2** live `file:line` capability audit trail, timed/1-use leases, and sandboxed `@tool` AI MCP JSON-RPC tool-calling runtime | Pure Dart VM / Sandbox |

---

## Featured Developer Tools & Examples

- **[Quds Desktop Installer (`v2.2.0`)](installer/README.md)**: Single-file graphical installer for Windows, macOS, and Linux (Flutter + Go launcher) bundling the complete **Quds `0.2.0` Developer Tools Suite** (**Native AOT `quds` CLI `0.2.0` (~25ms startup)**, **`qweb`**, **Quds IDE `v3.5.0`**, **Quds Player `v2.1.1`** with `.qapp` MIME association, **Quds Web Control `v4.0.0`**, and optional **Quds Studio `v7.4.0`**) plus 8 editor/AI extensions.
- **[Quds IDE (`v3.5.0`)](tools/quds_ide/README.md)**: VS Code-class standalone multi-template IDE (100% written in Quds) with **new smooth ribbon Q icon**, **resizable & repositionable panels/sidebar**, **compact 25px file explorer**, **Sticky Scroll**, **Inline Color Picker**, **Conditional Breakpoints & Logpoints**, **AST Refactoring**, **Gutter Test Runner/Coverage/Diff**, **Command Palette**, **Split Editor**, **Side-by-Side Live Preview**, **Visual Debugger**, **Interactive Quds REPL**, **13 templates**, **Stateful Hot-Reload**, **Time-Travel Scrubber**, 4-tier `pub.dev` explorer, and signed `.qapp`/`.qpkg` export.
- **[Quds Player (`v2.1.1`)](runtime/quds_player/README.md)**: Universal `.qapp` executable launcher (100% written in Quds) with **GPU UV Texture Mapping** for `.obj` & `meshGrid`, **Live Session Checkpoints**, **Capability Audit Trail & Timed/1-Use Leases**, Ed25519 verification, 28-Capability Unified Permissions Hub, `quds:channels` 12-package Platform Channel Shims, Docker-style multi-instance & background services, nested folders & Organize Mode.
- **[Quds Web Control (`v4.0.0`)](tools/quds_control/README.md)**: Cross-platform local & remote server cockpit for `qweb panel` with 1-click local panel start/stop, host hardware specs, smart multi-language editor & autocomplete, full package manager, pull/test/push local workspace sync, project `startup` hooks, RBAC remote access generator, and hardened remote file manager.
- **[Quds Studio (`v7.4.0`)](tools/quds_studio/README.md)**: Cross-platform scientific, game & web IDE with a multi-language editor, Register VM, **72 games (14 True 3D)**, console-style Gamepad, Pixel Art Studio, live Inline Value Scrubber, **347 presets** across 26 categories, **112 workspaces**, and an embedded local HTTP server.
- **[Diwan Framework (`diwan`)](https://github.com/MohammedAsaadAsaad/diwan)**: Independent full-stack MVC & REST framework built on Quds Web (`framework.yaml`), featuring SQLite migrations, Query Builder, auth scaffolding, bilingual validation, CRUD resource generation, events, and job queues (`qweb framework install https://github.com/MohammedAsaadAsaad/diwan`).
- **[Quds Med Portal](example/quds_med_portal)**: 11-screen responsive mobile + desktop hospital web portal built with Quds Web (`app/`), declarative native C FFI (`native/libquds_vitals.so` / `quds_vitals.dll` — 7 C functions), external `package:crypto` HMAC-SHA256 plugin, `<?quds ... ?>` / `<?= ... ?>` embedded HTML showcase (`/embedded`), server-rendered `quds:viz` SVG charts, and Quds Framework Kit.
- **[Quds Framework Kit](example/quds_framework_kit)** & **[Quds REST API](example/quds_rest_api)**: Full-stack web framework written in Quds + `.qhtml` reusable components with 5 `quds craft` generators, plus pure `apiOnly` JSON backend starter.
- **[Quds Examples & Games (`quds_examples`)](https://github.com/MohammedAsaadAsaad/quds_examples)**: Community & flagship Flutter/Quds apps (including **Quds Ledger**, **Quds Academy**, **Quds Arcade**, **Quds Horizon 3D**, and sample `.qapp` packages).

---

## Editor & Debugging

The [`editors/vscode`](editors/vscode) extension (`0.1.3`, also compatible with Cursor, Antigravity IDE, Windsurf, and VSCodium) provides:
- Hybrid syntax highlighting, instant in-memory LSP format-on-save (`quds format`), lint quick-fix code actions, completions, hover docs, and live diagnostics for both **`.quds`** and **`.qhtml`** (including `---`, `<?quds ... ?>`, `{{ ... }}`, and `q-*` attributes), plus Quds Web shortcuts (`Ctrl+Alt+W` to serve, `Ctrl+Alt+Shift+W` to stop).
- Hover types, keyword reference with Quds examples ([KEYWORD_REFERENCE.md](docs/KEYWORD_REFERENCE.md)), Dart-to-Quds tooltip previews ([DART_TOOLTIP_PREVIEWS.md](docs/DART_TOOLTIP_PREVIEWS.md)), completion (including `$.` loop context), Go to Definition (`F12`), and Rename.
- Integrated debugging (`F5`): `.quds` breakpoints, Flutter Hot Reload/Restart, **Quds: Show Generated Dart**, and live evaluation of `$` / `$.index` / `$.iteration` / `$.item` in Hover, Watch, and Debug Console.

---

## Documentation

- [Language Specification 1.2 + 1.3 Ergonomics](docs/QUDS_LANGUAGE_SPECIFICATION.md)
- [Embedded Interpreter & Editor Engine Guide](docs/INTERPRETER_AND_EDITOR_GUIDE.md)
- [Quds Desktop Installer (`v2.2.0`)](installer/README.md) · [Quds IDE (`v3.5.0`)](tools/quds_ide/README.md) · [Quds Player (`v2.1.1`)](runtime/quds_player/README.md) · [Quds Web Control (`v4.0.0`)](tools/quds_control/README.md) · [Quds Studio (`v7.4.0`)](tools/quds_studio/README.md)
- [Quds Web Examples: Med Portal](example/quds_med_portal), [REST API](example/quds_rest_api), & [Framework Kit](example/quds_framework_kit)
- [Keyword Reference](docs/KEYWORD_REFERENCE.md) & [Loop Context (`$.`)](docs/LOOP_CONTEXT.md)
- [Project CLI](docs/PROJECT_CLI.md) & [Flutter Live Updates](docs/FLUTTER_LIVE_UPDATES.md)
- [Standard SDK Guides: `quds:json`](docs/JSON_REFERENCE.md), [`quds:collection`](docs/COLLECTION_REFERENCE.md), [`quds:text`](docs/TEXT_REFERENCE.md), [`quds:async`](docs/ASYNC_REFERENCE.md)
- [Math Accuracy & API Coverage](docs/MATH_ACCURACY.md) / [MATH_COVERAGE.md](docs/MATH_COVERAGE.md)
- [Function Types & Nullability](docs/FUNCTION_NULLABILITY.md), [Generic Constraints](docs/GENERIC_CONSTRAINTS.md), & [Provider Defaults](docs/QUDS_PROVIDER_DEFAULTS.md)

## License

Quds is released under the [MIT License](LICENSE).
