# Changelog

All notable changes to the Quds compiler, SDK, and CLI are documented here.

## 0.3.0

Major **Quds 1.4 Language (`QUDS-140`–`QUDS-159`), Extensible Host Kernels (`QudsKernel`/`QudsFlutterKernel`), Pure-Quds Custom Widgets, Full Profiling/DAP/LSP Toolchain, and Developer Tools Update** release:

### Quds 1.4 Language & Type System (Compiler + Interpreter Parity)
- **Compile-Time Units & Compound Dimensional Algebra (`unit Name [wraps int|double]`):** Define strongly typed units (`unit Distance`, `unit Pixel wraps int`) and derived compound units (`unit Speed = Distance / Duration`, `unit Area = Distance * Distance`) with automatic dimensional multiplication/division and `to` unit conversions.
- **Class & Wrapper `where` Invariants:** Enforce `where` invariants on `class`, `value class` (constructors, `copyWith`, deep `with:`, compile-time `const` E401), and single-line `type Port wraps int where 1 <= value <= 65535` with strict `to` and safe `to?` conversions.
- **Deep Immutable Updates (`with:` / `with?:`):** Update deeply nested `value class` trees immutably (`order with: customer.address.city = "Jerusalem"`).
- **Interface Delegation (`implements ... by`):** Primary-constructor shorthand delegation (`class CachedRepo(inner: UserRepo) implements UserRepo by inner`) with generic method forwarding, interpreter support, and augment/macro preservation.
- **Compile-Time 1-to-1 Bijections (`QUDS-150`):** `bijection HttpStatus(code: int <-> label: String):` with compile-time uniqueness verification, `.forward`/`.backward`/`.lefts`/`.rights`, and named lookup accessors (`toLabel`, `toCode`).
- **Type-Safe Bitflags (`QUDS-151`):** `flags Access:` with explicit or auto-assigned bit positions, composite masks, `|`, `&`, `~`, `^`, `in`, `.bits`, `.names`, `fromNames(...)`, and automatic `BigInt` upgrade beyond 31 base bits.
- **Literal Union Types (`QUDS-152`):** `type Env = "dev" | "staging" | "prod"` with exhaustive `match`, `is`/`is!`, strict `to` / safe `to?`, and `.values`.
- **Structured Concurrency (`QUDS-149`, `QUDS-154` & `QUDS-156`):** `await race:` (first-to-settle), `await settled:` (typed Record of `Result<T, Object>` outcomes without aborting siblings), and statically verified sendable local data passing in `await isolate:` (`E805` compile-time sendability checking lowered to non-capturing `Isolate.run` trampolines).
- **Compile-Time Validated Typed Regex (`QUDS-155`):** `regex"..."flags` validates regex syntax and flags (`i`/`m`/`s`/`u`) at compile time, caches compiled `QudsRegex<T>` instances, and infers Dart 3 typed Record fields from named capture groups `(?<name>...)`.
- **`:name` Argument & Record Shorthand (`QUDS-158`):** Pass local bindings without repetition across parenthesized calls (`User(:id, :name)`), indented blocks, records (`(:id, :name)`), and juxtaposed calls.
- **Exact `dec"..."` & Arbitrary-Base `<base>r<digits>` Literals (`QUDS-159`):** Compile-time validated exact base-10 `Decimal` literals (`dec"0.1" + dec"0.2" == dec"0.3"`) and arbitrary base `2`–`36` fractional literals (`5r12.34`, `2r1010_0101.11`, `3r0.1`, `16rA.8`) backed by upgraded `Decimal` and new `RadixNumber` in `quds:math::exact::decimal`.
- **Expressive Python-Inspired Additions (`QUDS-160`–`QUDS-171`, Compiler + Interpreter Parity):** String interpolation format specifiers (`{pi:.2f}`, `{id:04d}`, `{pi=:.2f}`), slice stride (`items[.. step -1]`), right-associative power operator `**`/`**=` (preserving mathematical `*` without list repetition), extended chained comparisons (`a == b == c`), destructuring reassignment & swap (`(a, b) = (b, a)`, `[h, ...m, t] = xs`), walrus expressions `:=` with null/type promotion, loop `else:`, multi-resource `using` + `@contextmanager`, lazy generator expressions `(x * x for x in 1..n)`, static named-record splatting `fn(...cfg)`, multidimensional & boolean mask indexing (`M[i, j]`, `M[0..2, 1..3 step 2]`, `v[v > 0]`, `M[M > 0]`), `@memoize` / `@memoize(maxSize: N)` LRU caching, and `zip`/`zipLongest`/`combinations`/`permutations`/`product` in `quds:collection`.
- **Full Dart 3 Parity & Native Interop (`QUDS-172`–`QUDS-178`, Compiler + Interpreter Parity):** Null-aware indexing, slicing & multi-indexing (`xs?[i]`, `m?["k"]`, `xs?[0..2]`, `M?[i, j]`) with short-circuit single evaluation; complete compound assignment operators (`%=`, `~/=`, `&=`, `|=`, `^=`, `<<=`, `>>=`, `>>>=`) across numbers, `BigInt`, and `flags`; `covariant` parameters/fields and `external` top-level/class declarations with direct `dart:ffi` `Struct`/`@ffi.Float()` and `dart:js_interop` annotation emission; complete `const init` / `init` constructor initializer lists lifting `this.field = expr` and `assert(...)`; anonymous `sync*` and `async*` generator lambdas; labeled `continue` between `match` arms (`label tag` + `continue tag`); and multi-variable `for`-in destructuring (`for (n, L, W, c, s) in layers:`, `for n, L, W, c, s in layers:`, `for [a, b, c] in rows:`) with fresh loop-scoped bindings.
- **Vectorized `Float64Array` Math & Upgraded `quds:pen`:** NumPy-style element-wise arithmetic & scalar broadcasting (`+`, `-`, `*`, `/`, `%`, `**`, `-arr`, `u += A * dt`), static factories (`arange`, `linspace`, `zeros`, `ones`, `full`), and vectorized `dart:math` (`sin`, `cos`, `tan`, `sqrt`, `exp`, `log`, `pow`, `atan2`) on unboxed `Float64Array`/`Float32Array`/`Int32Array`; upgraded `quds:pen` with `bgColor`, expanded CSS/neon named colors (`lime`, `magenta`, `aqua`, etc.), solid `fillColor`, glowing strokes/dots (`glow: true`), and `fps` frame-stepped animation (with runnable examples in `examples/generative_art/`).
- **Ergonomics & Loop Context:** Added `guard value is Pattern else:`, null-safe pipeline `|?>`, `String.trimIndent()`, multiline/async lambdas, flexible collection `if`/`else`, `Pattern`/`RegExp` String APIs, and `$.isLast`, `$.prev`, `$.next` loop context properties.

### Standard SDK & Extensible Host Kernel Architecture
- **New `quds:isolate` Standard Library:** Persistent `IsolateWorker` (`spawn`/`spawnAsync`/`send`/`trySend`/`sendAll` + `using` disposal), load-balanced `IsolatePool`, and zero-copy `TransferableTypedData` helpers (`packBytes`/`unpackBytes`).
- **Expanded `quds:text`, `quds:async`, `quds:json`, `quds:math`, `quds:collection` & `quds:web`:** Typed regex helpers, `await settled` utilities, exact `Decimal`/`RadixNumber`, `zip`/`zipLongest`/`combinations`/`permutations`/`product` combinatorics, declarative `@web.*` decorator recognition in live analysis (`no false W002`), canonical `quds:*` auto-imports, and automatic `web` prelude binding in `routes.quds`.
- **Two-Level Extensible Host Kernel (`QudsKernel` / `QudsFlutterKernel`):** Domain-specific apps (MATLAB/Simulink-style workbenches, circuit simulators, CAD tools) can embed Quds with isolated domain modules, zero-copy opaque host handles (`QudsHostHandle`/`QudsHostHandleStore`), isolated `.qapp` RPC bridging, `targetKernel` manifest matching, `quds_kernel.json` IDE schema autocomplete, native Flutter widget registries (`QudsWidgetRegistry`/`QudsKernelHostView`), and Level-2 pure-Quds custom display widgets (`ui.defineWidget`/`ui.widget`). Demonstrated in `examples/custom_kernel_lab` and the standalone **Quds Circuit Lab** platform.

### Compiler, VM, Toolchain, LSP, DAP & QudsPad
- **VM & Interop Upgrades:** Fused chained `List` pipelines (`map`/`where`/`fold`/`any`/`every`) into single zero-allocation VM loops, added O(1) `matchTable` jump tables, improved dynamic Dart/Flutter 3.11+ interop typing, unified `quds:ffi` VM/AOT parity, and fixed Web JS `Int64List`/shift portability.
- **Profiler, Native Debugger & Test Runner:** Added `quds profile` (JSON, folded stacks, HTML flamegraphs), native stepping DAP server (`QudsDapSession`) & `quds debug --vm` with lexical locals snapshots, `quds test --html` colorized line coverage, `--watch` mode, `--doc` doc-test runner, `quds doc` "Run in QudsPad" buttons, multi-file runtime stack trace source-map unmangling, and smart SHA-256 self-updating AOT `quds update`.
- **LSP, Linter & Migrator:** Added LSP `inlayHint`, `references`, `documentSymbol`, `workspace/symbol`, and Call Hierarchy; bool/nullable `match` exhaustiveness + `prefer_value_class`/`prefer_if_let` auto-fixers; and Dart→Quds `@Json value class` collapsing with line-reduction metrics.
- **QudsPad & VS Code Extension (`0.3.0`):** Upgraded QudsPad Web Playground with instant Dart→Quds converter tab, in-browser Profile hotspots tab, `?embed=1`/`?example=` URL mode, eager 2D/3D touch/orbit/zoom, Quds 1.4 (`QUDS-160`–`178`) showcase examples, and generative art demos (Rainbow Spiral, Lotus Bloom, 150 Double Pendulums); upgraded VS Code extension to `0.3.0` with complete `QUDS-178` & typed-array grammar and `lint --fix`/`audit`/`profile` commands.

### Developer Tools Suite Updates
- **Quds IDE (`v3.8.0`):** Full `QUDS-160`–`178` & vectorized `Float64Array` engine, Flutter Native AOT project template & one-click Run in Quds Player, true inline code folding across all block types (`:`, `()`, `[]`, `{}`, `"""`, `/* */` + JSON/Dart/JS/CSS/HTML/YAML), pixel-exact Word Wrap gutter alignment, live docked Diagnostics & Quick Fix panel, zero-freeze mobile editing/resume stability, and Android `QudsWebForegroundService` + partial wake lock keeping local `QudsHttpServer` responsive while browsing in Chrome.
- **Quds Player (`v2.5.0`):** Full `QUDS-160`–`178`, vectorized `Float64Array` & upgraded `quds:pen` runtime, general-purpose 60 FPS canvas `drawFlow`/`drawArrow`/`drawBadge`, `ui.formula` math renderer, `ui.ticker`, package-icon interactive notifications with actions, 2-stage OS permissions, draggable/swipeable tabs, cinematic transitions, 1:1 QR canvas, and `ui.defineWidget`/`targetKernel` support.
- **Quds Studio (`v7.6.0`) & Quds Web Control (`v4.0.0`):** Full `QUDS-160`–`178` engine sync, 3 new interactive generative art presets (Rainbow Hexagonal Spiral, Lotus Bloom, 150 Double Pendulums Chaos), and Android foreground service support for local workspaces.
- **Quds Desktop Installer (`v2.3.0`):** Updated single-file Windows (`.exe`), macOS (`.dmg`), and Linux (ELF) installers targeting `0.3.0` and bundling **Native AOT `quds` CLI `0.3.0`**, **Quds IDE**, **Quds Player**, **Quds Web Control `v4.0.0`**, and optional **Quds Studio**.

## 0.2.0

First non-prerelease `0.x` milestone introducing **Quds 1.3 Language Ergonomics**, a **9.4×–292.8× faster incremental compiler**, **Native AOT `quds` CLI (25 ms startup / 965× speedup)**, **class-method Bytecode VM compilation (5.35× faster)**, **multi-core Isolate builds (`--jobs=auto`)**, **first-class tooling (`lint --fix`, `test --coverage`, `doc --serve`, `compile exe/wasm --html`, `lock`, `audit`, Rust-grade rich diagnostics & `--format=json`)**, **policy-gated `quds:ffi`**, **clean modular core architecture (45 focused files)**, **Quds IDE `v3.5.0`**, and **Desktop Installer `v2.2.0`**:

### Compiler, CLI & Runtime Performance
- **Native AOT Precompiled `quds` CLI (`tool/build_cli_aot.dart`):** Compiles `quds` itself into a standalone native binary with embedded `-Dquds.version=0.2.0` — cutting CLI startup from `24,126 ms` (cold JIT) to **`25 ms` (965.0× faster)**.
- **Smart Incremental Disk Cache & Fast Emitter:** Eliminated O(N²) emitter bottlenecks and added dependency-hashed disk caching — Cold compile `62,514 ms -> 6,674 ms` (**9.4×**), Warm compile `44,518 ms -> 1,718 ms` (**25.9×**), Dart emitter `33,089 ms -> 113 ms` (**292.8×**).
- **Multi-Core Isolate Parallel Package Builder (`quds build --package --jobs=auto`):** Distributes multi-file package builds round-robin across Dart Isolates with byte-identical outputs and structured per-file error reporting.
- **Bytecode VM Upgrades:** Added fast scalar kernels (`200k` numeric loop `1,166 ms -> 74 ms` = **15.8× faster**) and **plain class instance method & field bytecode compilation** (`getThisField`, `setThisField`, `loadThis` — `200k` class-method field loop `594 ms -> 111 ms` = **5.35× faster**) while preserving `E202` immutability and subclass/closure fallbacks.
- **Standalone Native & WebAssembly Targets:** Enhanced `quds compile exe` (with artifact size summaries — `21 ms` native run vs `567 ms` interpreter = **27.0× faster**) and `quds compile wasm --html` (auto-generated WasmGC HTML runner harness).

### Quds 1.3 Language Ergonomics & Migrator
- **Inline Assignment Lambdas:** Single-statement assignment & compound-assignment lambdas (`() -> count += 1`, `() -> state.score = 0`) across compiler and interpreter.
- **Closure Flow Promotion:** Immutable nullable locals & parameters checked via early guards/null checks stay promoted inside nested closures while mutable locals remain strictly unpromoted for soundness.
- **Pipeline First-Arg Shorthand & Pair Destructuring:** `value |> clamp(0, 100)` alongside `_` hole placement, plus `for (k, v) in scores:` for Maps and 2-tuple records.
- **Quds 1.3 Dart Migrator (`quds migrate`):** Emits Quds 1.3 inline assignment lambdas and `for (k, v) in map:` / `for (a, b) in pairs:` directly without temporary `_qfn`/`_qItem` boilerplate.

### Developer Tooling, Diagnostics, Security & Native FFI
- **Linter + Auto-Fixer (`quds lint --fix [--format=json]`):** 7 AST rules (`quds_lint.yaml`), safe idempotent auto-fixing for `prefer_immutable`, `unused_import`, and `unreachable_code`, plus LSP `textDocument/codeAction` quick fixes.
- **Test Coverage & Live Docs:** `quds test --coverage` emits standard `coverage/lcov.info` mapped to original `.quds` lines; `quds doc --serve` generates searchable HTML API sites and serves them live over HTTP.
- **Rust-Grade Rich Diagnostics (`--format=json`):** Multi-line source context snippets, aligned `^^^` carets, ANSI color support, targeted fix-it hints (`E202`, `E203`, `E308`, `{`/`;`, `import`), and machine-readable JSON output.
- **Deterministic `quds.lock` & Security Auditor (`quds audit`):** SHA-256 project lockfile generation/tamper detection (`quds lock --verify`) and static AST capability scanning (`quds audit --strict --verify-lock`).
- **Safe Policy-Gated `quds:ffi`:** Native C FFI bridge denied by default under `QudsExecutionPolicy`, enabled only with explicit `allowFfi: true` and library allowlists, with conditional VM/stub backends keeping `package:quds/editor_engine.dart` 100% free of `dart:io`/`dart:ffi`.

### Modular Core Architecture, Quds IDE `v3.5.0` & Desktop Installer `v2.2.0`
- **Core Modularization:** Refactored the 6 largest monolithic files (`semantics.dart`, `emitter.dart`, `bytecode_vm.dart`, `evaluator.dart`, `parser.dart`, `bin/quds.dart`) into **45 focused single-responsibility domain files** (`-81.1%` max file size, `0` analyzer issues, `0` pub publish warnings).
- **Quds IDE (`v3.5.0`):** Ships the new smooth ribbon Q app icon, VS Code-style resizable & repositionable sidebar/panels, compact 25px file explorer, Sticky Scroll, Inline Color Picker, Conditional Breakpoints & Logpoints, AST Refactoring, and Gutter Diff/Coverage.
- **Desktop Installer (`v2.2.0`):** Single-file Windows (`.exe`), macOS (`.dmg`), and Linux (ELF) installers now bundle **Native AOT `quds` CLI (`0.2.0`)**, **Quds IDE `v3.5.0`**, **Quds Player `v2.1.1`**, **Quds Web Control `v4.0.0`**, and optional **Quds Studio `v7.4.0`**.

## 0.1.0-alpha.13

Major **Interpreter v2 (15 Engine Upgrades)**, **GPU UV Texture Mapping for `.obj` & `meshGrid`**, **Quds IDE `v2.4.0`**, **Quds Player `v2.1.1`**, and **Desktop Installer `v2.1.0`** release:

### Interpreter v2 — 15 Core VM, DX, Reactivity, Concurrency, Data, Shaders & AI Upgrades
1. **Bytecode `try`/`catch`/`finally` + Closures/Upvalues + `.qbc` Persistence:** Full exception-handler tables and live shared mutable upvalues compiled directly into `QudsFnBytecodeVm` and serialized in `.qbc` bytecode bundles.
2. **Bytecode Optimizer (`QudsFnBytecodeOptimizer`):** Constant folding, peephole optimizations, and dead-code elimination preserving exception tables.
3. **Monomorphic Inline Caching & Typed Buffers:** Hot field-read/write IC slots plus `Float32Array`, `Float64Array`, `Int32Array`, and `Uint8Array` fast typed arrays with direct VM indexing.
4. **Memory & Allocation Quotas (`maxHeapBytes`):** Strict per-session memory budgeting across typed buffers, strings, collections, and objects.
5. **Bilingual Smart Diagnostics (`formatDetailed`):** Source line snippet + `^~~~` caret pointer, Levenshtein "Did you mean...?" / "هل تقصد...؟" suggestions on variables/members/modules, and live locals snapshot.
6. **Stateful Hot-Reload (`hotPatchFunction` & `hotReloadPreservingState`):** Updates functions and live class methods without resetting runtime state.
7. **Session Checkpoints & Time-Travel Debugging:** Binary `saveCheckpoint`/`restoreCheckpoint` for VM globals, typed buffers & instances, plus `QudsDebugController(recordHistory: true)` with `scrubTo`, `diffHistory`, and timeline JSON export.
8. **Deterministic Replay & `.qreplay`:** Seeded PRNG/clock recording with bit-for-bit identical trajectory replay across `.qreplay` encode/decode.
9. **Fine-Grained Reactive Signals (`quds:signals`):** Lazy dependency-tracked signals, batched effects, and minimal UI tree diffing.
10. **Multi-Core Workers (`quds:workers`):** Parallel Dart `Isolate` worker pool (`workers.map`) with zero-copy `TransferableTypedData` for `Float32Array`.
11. **Lazy Generators & Async Streams (`quds:streams`):** O(1)-memory lazy infinite sequences (`range`, `filter`, `map`, `take`, `chunked`) plus `AsyncChannel`.
12. **In-Memory Indexed Table Engine (`quds:table`):** O(1) hash indexes, `where`, `join`, `groupBy`, `aggregate`, `orderBy`, and compact serialization.
13. **Procedural Texture & Heightmap Shaders (`quds:shader`) + GPU UV Texture Mapping:** Built-in presets (`marble`, `wood`, `ocean`, `plasma`, `checker`), custom Quds `(u, v, t)` pixel shaders, and hardware-accelerated GPU `ui.ImageShader` + `BlendMode.modulate` UV texture mapping onto Wavefront `.obj` models (explicit `vt` UVs + automatic spherical projection) and 3D `ui.meshGrid` surfaces with smooth Gouraud lighting.
14. **Live Capability Audit Trail & Timed / One-Time Leases (`quds:audit`):** Records sensitive capability invocations with exact `file:line:column` coordinates and supports TTL or use-counted leases with instant revocation.
15. **Sandboxed AI Tool-Calling & MCP Runtime (`@tool` / `quds:mcp`):** Extracts JSON Schema from `@tool`-annotated Quds functions (including Tier-1 bytecode-promoted functions), validates argument types, enforces capabilities, and dispatches sandboxed JSON-RPC calls.

### Developer Tools Suite (`v2.1.0` Desktop Installers)
- **Quds IDE (`v2.4.0`):** Added **Stateful Hot-Reload (`⚡`)**, interactive **Time-Travel Scrubber** tab (`scrubTo` + `diffHistory` variable deltas), **Smart Diagnostics** console formatting, and **4 new v2 starter templates** (total **13 templates**: UV 3D `.obj` + Shader, `quds:table`, `quds:workers` + `quds:streams`, and AI MCP Tools + Audit).
- **Quds Player (`v2.1.1`):** Added GPU UV-textured `.obj`/`meshGrid` rendering, floating RTL-aware **`v2.1` Live Runtime Tools** sheet (Save/Restore Checkpoints, Live `file:line` Audit Trail, and 5-min / 1-use Capability Leases with instant revoke), 3rd **`Audit`** tab in the Unified Permissions Hub, crisp blue `info` banners, `ui.banner(message:)` alias, and automatic unwrapping of `Flexible`/`Expanded` children inside `ui.row(wrap: true)`.
- **Desktop Installer (`v2.1.0`):** Updated Windows (`.exe`), macOS (`.dmg`), and Linux (ELF) single-file installers and standalone archives to bundle **Quds CLI `0.1.0-alpha.13`**, **Quds IDE `v2.4.0`**, **Quds Player `v2.1.1`**, **Quds Web Control `v4.0.0`**, and optional **Quds Studio `v7.4.0`**.

## 0.1.0-alpha.12

Major interactive & developer-joy release featuring the independent `quds:game` package, 6 `quds:viz` 2D code-shortening features, real 2D/3D image textures & sprites, Quds Studio (`v7.2`) with real Gamepad controls & Power Tools, and Desktop Installer (`v1.3.0`) with **optional prebuilt Quds Studio** bundled inside:

### Clean Core Graphics + Independent `quds:game` Package
- **Pure Core Graphics Modules:** Kept `quds:engine3d` and `quds:viz` strictly general-purpose primitives (`box`, `sphere`, `cylinder`, `cone`, `pyramid`, `plane`, `ring`, `rect`, `circle`, `polygon`, `line`, `sprite`, cameras, lighting, textures, HUD) with zero baked-in game entities.
- **Modular `quds:game` Package:** Added an opt-in independent game engine package (`use quds:game as game`) unifying 2D & 3D `game.create(...)`, composable prefabs built on standard primitives (`game.car`, `game.ship`, `game.hero`, `game.tree`, `game.coin`), ASCII `g.tilemap(...)` level builder, 1-line `g.burst(...)` automatic GPU particles, `@game.every(seconds)` / `g.after` / `g.tween`, `g.save`/`g.load`, `g.sfx`, `g.makeTexture`, and 1-line `g.dpad()`.
- **6 `quds:viz` 2D Ergonomics:** Added `sc.attach(world, ...)`, scene theme presets (`preset:`), reactive `viz.store` (`initOnce`/`reset`), `viz.aimControl` & `viz.moveControl`, 1-line `sc.overlay(...)` + `sc.hud`/`sc.hudBar`, and native `@viz.once`/`@viz.on`/`@viz.loop`/`@viz.state` decorators (reducing 2D physics game code by ~44–50%).
- **Real 2D & 3D Image Textures & Sprites:** Added `QudsGeoSprite`, `texture:`/`image:` + `uvScale:` support across 2D `quds:viz`, `quds:physics`, and 3D `quds:engine3d` (`assets/*.png`, `*.jpg`, `*.bmp`, or Data URIs) with cached GPU texture rendering.

### Smart Editor Engine & Quds Studio (`v7.2`)
- **Live Context Completions & Friendly Diagnostics:** Upgraded `QudsEditorEngine` with live workspace `assets/` image path autocomplete, `sfx("...")` sound catalog autocomplete, `preset: "..."` autocomplete, `@game.*`/`@viz.*`/`@e3d.*` decorator completions, and bilingual `explainDiagnostic` explanations with 1-tap `E202` Quick Fixes.
- **Console-Style Gamepad Controller:** Added `QudsGamepadController` (sculpted 4-way Cross D-Pad / smooth deadzone + progressive-curve Analog Thumbstick, tactile circular ABXY action buttons, Start/Select utility bar) wired to the real-time 60fps Ticker without extra physics steps.
- **Studio Power Tools & 72 Games / 110 Projects:** Added Inline Value Scrubber & Hex Color Picker with State-Preserving Hot-Reload, Built-in 16×16 Pixel Art Studio & Image Asset Importer, Tap-to-Inspect Scene Explorer with Jump-to-Code, 5 ultra-short (~20 line) Starter Blueprints, `.qproj` Share/Import & QR matrix modal, 2-Minute Interactive Quests, and 2 new image-textured showcase games (`game_3d_textured_craft_arena` & `game_2d_sprite_quest`).

### Desktop Installer (`v1.3.0`) with Optional Prebuilt Quds Studio
- **Prebuilt Quds Studio Embedded (Optional — Not Mandatory):** Single-file desktop installers (`Quds-Installer-Windows-x64.exe`, `Quds-Installer-macOS.dmg`, `Quds-Installer-Linux-x64`) now ship with a prebuilt **Quds Studio** desktop app embedded alongside `Quds Web Control`, exposed as an opt-in switch in Step 2 so developers can immediately explore Quds and inspect live code without needing Flutter SDK.

## 0.1.0-alpha.11

Public GitHub Release & updated README download links for single-file installers (`v1.1.1` with prebuilt Quds Control `v3.3.0`) and VS Code / Cursor / Antigravity extension (`quds-0.1.3.vsix`):
- Published public direct-download single-file installers (`Quds-Installer-Windows-x64.exe`, `Quds-Installer-macOS.dmg`, `Quds-Installer-Linux-x64`) and `quds-0.1.3.vsix` on GitHub Release `v0.1.0-alpha.11`.
- Updated `README.md` download table and CLI install snippet to point directly to `v0.1.0-alpha.11`.

## 0.1.0-alpha.10

Quds Control `v3.3.0` direct in-app local panel & RBAC remote access generator, plus Quds Desktop Installer `v1.1.1` single-file prebuilt Quds Control bundling and Windows Flutter-Dart fixes:

### Quds Control (`v3.3.0`)
- **Direct In-App Local Control Panel Start / Stop:** Replaced the static `qweb panel --port 9090` terminal hint with an interactive `LocalPanelControlCard` (`QudsLocalPanelController`) that launches `QudsPanelServer` directly inside the app and auto-pairs the local desktop cockpit via Ed25519.
- **Port, Remote (`0.0.0.0`), TLS/Proxy & IP Allowlist Controls:** Full settings dialog to customize port, allowed sites root, loopback (`127.0.0.1`) vs remote (`0.0.0.0`) binding with mandatory fail-closed security (direct PEM TLS with 1-click self-signed cert generation OR behind HTTPS reverse proxy/tunnel), IP/CIDR allowlisting, and automatic LAN IP discovery.
- **Remote Access Credentials & RBAC Permission Matrix (`Viewer` / `Operator` / `Admin`):** Generate single-use 90-second Ed25519 pairing codes + JSON payloads (for both local & remote admin nodes via `POST /api/pairing/create`) and optional PBKDF2-HMAC-SHA256 web dashboard accounts with clear visual role permissions.
- **Native Branding:** Updated window titles to `Quds Control` and generated multi-resolution emerald shield app icons across Windows (`.ico`), Linux (`.png`), and macOS (`.appiconset`).

### Quds Desktop Installer (`v1.1.1`)
- **Prebuilt Quds Control Inside Single-File Installers:** `.github/workflows/installer-release.yml` now prebuilds Quds Control for Windows, Linux, and macOS and embeds it directly inside the single-file installers (`Quds-Installer-Windows-x64.exe`, `Quds-Installer-Linux-x64`, `Quds-Installer-macOS.dmg`), installing Quds Control in seconds without requiring Flutter SDK or Git on client devices.
- **Windows Flutter-Bundled Dart SDK Detection & Prerequisite Fixes:** Fixed Windows `_findCommand` to skip extensionless Unix bash scripts (`dart`/`flutter`), automatically resolve Flutter-bundled native `dart.exe`, fixed Windows `winget` package ID to `Google.DartSDK`, added **Antigravity IDE** detection, fixed RTL version BiDi rendering, and selected the highest installed editor extension version.

## 0.1.0-alpha.9

Major platform release introducing the **Quds Web Extensible Framework Platform**, **hardened `qweb panel` Control Plane & Quds Control v3.2.0**, **up to 12.3x VM & 2.9x JSON speedups**, and **Quds Studio v6.5.1**:

### Quds Web Extensible Framework Platform (`framework.yaml` + `qweb framework`)
- Added `QudsFrameworkManifest` (`framework.yaml`) and `QudsFrameworkRegistry` (`qweb framework install|list|remove|run`) supporting standalone third-party frameworks (such as **[Diwan](https://github.com/MohammedAsaadAsaad/diwan)**) with automatic CLI shims on `PATH`, nested multi-word commands (`diwan new site`, `diwan new resource`, `diwan migrate`), per-project vendoring (`./framework/`), bundled `pub.dev` dependencies/plugins, and declarative C/Rust native FFI libraries.
- Added `qweb new <dir>` / `qweb init [dir]` project scaffolding with `--web`, `--api`, and `--framework <path|git|name>`.
- Updated `QudsEditorEngine` to recognize `quds:cli`, `native:*`, and `framework.*` imports inside framework workspaces without false diagnostics.

### Hardened Control Plane (`qweb panel`) & Quds Control v3.2.0
- Added `qweb panel` (`quds web panel`) remote control plane with Ed25519 / QR pairing, brute-force lockout protection, SSE live telemetry, embedded web dashboard, and a hardened remote project file manager (`PanelFileService`).
- Added the **Quds Control v3.2.0** cross-platform Flutter cockpit (`examples/flutter_app/quds_control/`) and updated the GUI Desktop Installer (`v1.1.0`) to configure `qweb` and Quds Control.

### VM, JSON & Quds Studio v6.5.1
- Added `QudsFnBytecodeVm` (indexed-local general-purpose function bytecode VM with zero-allocation calls), Tier-1 loop promotion (up to **12.3x faster**), `ilMove`/`flMove` fixes, and a pure-Dart `Uint8List` JSON encoder (**~2.9x faster** than `dart:convert`).
- Expanded **Quds Studio v6.5.1** to 1,072 verified examples across 26 categories, a multi-language code editor, 10 touch games/puzzles, 6 local Quds Web sites, and live `.env` resource guards.
- Hardened Windows test portability in `test/web_framework_platform_test.dart` when `gcc` is absent.

## 0.1.0-alpha.8

Instant `.qhtml` editor save performance and embedded Quds-in-HTML portal showcase:
- **Instant `.qhtml` Format-on-Save (`quds-lang.quds` 0.1.3)**: Switched `.qhtml` formatting in `editors/vscode/extension.js` from spawning a new Dart CLI process per save to using the in-memory `quds lsp` server (`textDocument/formatting`) with non-blocking cold-start and `800ms` on-save timeout guards.
- **Embedded Quds-in-HTML Showcase (`example/quds_med_portal`)**: Added `/embedded` (`app/embedded.qhtml`) and live inline diagnostics in `app/settings.qhtml` demonstrating `<?quds ... ?>`, `echo`, `esc`, `<?= ... ?>` (XSS-safe shorthand), and `<?!= ... ?>` (trusted raw HTML) with end-to-end HTTP tests.

## 0.1.0-alpha.7

Quds Web port-conflict handling, automatic same-project restart, and clean Windows CLI error exits:
- Running `qweb serve` / `quds web serve` on a project already running on the target port now gracefully stops the previous instance, waits for socket release, and starts a fresh process instead of failing with `SocketException (errno = 10048)`.
- When the default port is occupied by another Quds Web project or an external OS process (and `--port` was not explicitly pinned), `qweb serve` automatically selects the next free port and reports it clearly.
- When an explicitly requested `--port` is occupied or server startup fails, `qweb serve` now reports a concise diagnostic and exits with code `1` (never unhandled exit code `255`), preventing Windows `pub` `.bat` wrappers from re-executing the command twice.
- Added `qweb restart` / `quds web restart` subcommand alias and `QudsWebServerRegistry` helpers (`isPortAvailable`, `findFreePort`, `waitForPortRelease`, `findLiveServerByPort`, `findLiveServersByRoot`).

## 0.1.0-alpha.6

Next-generation Quds Web full-stack features (opt-out partial updates, nested layouts & middleware, real-time SSE/WebSockets/streaming, database/auth scaffolding, `.qhtml` LSP intelligence) and package version/removal management:

### Quds Web Full-Stack Capabilities
- **Opt-out Client Reactivity (`/_quds/live.js`)**: Enabled by default (`reactivity: true` in `quds_web.yaml`) with ETag/304 caching and declarative HTML attributes (`q-get`, `q-post`, `q-put`, `q-delete`, `q-target`, `q-swap`, `q-trigger`, `q-sse`, `q-ws`, `q-boost`), while allowing developers to disable it globally (`reactivity: false`), per-page (`web.reactivity(false)`), or per-element (`data-q-no-boost`).
- **Nested Layouts, Folder Middleware & Built-in Auth**: Automatic root-to-leaf `_middleware.quds` chain with shared per-request `req.locals`, nested `_layout.qhtml` inheritance across subdirectories, and built-in `web.login(...)` / `web.logout()` / `web.user()` / `web.isAuthenticated()` / `web.hasRole(...)` / `web.requireAuth(...)` helpers.
- **Real-Time & Streaming SSR**: Added `res.sse(...)`, `web.publish(channel, event, data)` / `web.subscribe(channel)` pub/sub hub, native WebSocket route hooks (`onWebSocket(req, ws)`), and chunked streaming SSR (`res.streamStart(...)`, `res.writeChunk(...)`, `res.streamEnd()`).
- **Database & Auth Scaffolding**: `qweb add sqlite`, `qweb add postgres`, and `qweb add auth` scaffold ready-to-use `host:db` plugins, pure-Quds fluent `QueryBuilder` (`lib/db.quds`), starter SQL migrations (`migrations/001_init.sql`), and auth routes/middleware.

### `.qhtml` LSP Intelligence (`quds-lang.quds` 0.1.2)
- Added full Language Server Protocol support (`lib/src/web/qhtml_lsp.dart`, `lib/src/protocol.dart`, `editors/vscode/extension.js`) inside `.qhtml` templates: diagnostics with `.qhtml`-mapped line/column coordinates, context-aware completions inside `---`, `<?quds ... ?>`, `{{ ... }}`, and `q-*` HTML attributes, hover documentation, and document formatting.

### Package Version Pinning & Removal (`qweb` & `quds`)
- Added inline version syntax (`qweb add crypto:^3.0.7`, `qweb add http@^1.2.0`, `qweb add path:">=1.8.0 <2.0.0"`), `--version=^x.y.z`, multi-package add, and automatic in-place version updates when re-adding an existing package with an explicit constraint.
- Added `qweb remove <pkg> [pkg2 ...]` / `quds web remove` (aliases: `rm`, `uninstall`) with `--keep-plugin`, `--dir`, and `--no-pub`, cleanly removing entries from `pubspec.yaml`, deleting generated plugin files and stale `.quds_web/runner.dart`, and refreshing `dart pub get`.
- Added `@` version shorthand normalization (`quds add http@^1.2.0`) on top-level `quds add`.

## 0.1.0-alpha.5

Quds Web developer experience, `.qhtml` hybrid editor & PHP-style code blocks, `qweb` CLI shortcut, Windows server fixes, and self-updating CLI:

### `.qhtml` PHP-Style Embedded Quds & Formatter
- Added PHP-style inline Quds blocks inside `.qhtml` templates: `<?quds ... ?>` (supporting `echo(...)`, paren-free `echo "..."`, `print`, `raw(...)`, `echoEscaped(...)`, `esc(...)`, and `web.write(...)`), `<?= expr ?>` (HTML-escaped shorthand), and `<?!= expr ?>` (raw HTML shorthand), while preserving `<?xml ... ?>` and string literals containing `?>`.
- Added `formatQhtml(...)` (`lib/web.dart`) and `.qhtml` support in `quds format` (including `--stdin-qhtml` for live editor formatting), formatting hybrid Quds frontmatter, `<?quds ... ?>` blocks, HTML nesting, and `{% ... %}` directives idempotently.

### Editor Extensions & Desktop Installer (`quds-lang.quds` 0.1.1)
- Added full `.qhtml` hybrid TextMate syntax highlighting (`editors/vscode/syntaxes/qhtml.tmLanguage.json`), language configuration, and auto-format-on-save for VS Code, Cursor, Antigravity IDE, JetBrains IDEs (Android Studio / IntelliJ), and Claude Code.
- Added Quds Web commands, editor title bar buttons, and keyboard shortcuts (`Ctrl+Alt+W` / `Cmd+Alt+W` to serve, `Ctrl+Alt+Shift+W` to stop, plus `Quds Web: Running Servers (ps)`).
- Updated the GUI Desktop Installer (`installer/`) to target `0.1.0-alpha.5` and reflect `quds` / `qweb` and `.qhtml` editor support.

### `quds web`, `qweb`, `quds update`, and Windows Reliability
- Unified all web commands under `quds web <serve|ps|list|stop|logs|bump-cache|add|craft>` and added the standalone `qweb` executable (`qweb serve`, `qweb ps`, `qweb stop`, `qweb craft`, etc.), while keeping `quds serve`, `quds ps`, `quds stop`, and `quds craft` aliases.
- Added `quds update [--check] [--no-editors] [--pre]` and cached non-blocking pub.dev update notifications on `quds --version`, `quds doctor`, `quds install`, and interactive CLI runs.
- Simplified `quds install` output by clearing progress lines before status output and hiding noisy editor CLI warnings unless `--verbose` is passed.
- Fixed Windows Quds Web detached serving: guarded unsupported `SIGTERM` listeners on Windows, normalized registry paths, fixed `.snapshot` detached launches, auto-ran `dart pub get` for plugin projects, logged fatal startup errors for immediate fail-fast reporting, and added Windows `quds_vitals.dll` support for `example/quds_med_portal`.

## 0.1.0-alpha.4

Major release introducing the Quds Web Engine, production multi-core HTTP server, pure-Dart embedded runtime pillars (CodePush Mini-Apps, Plugin Host, AI CodeAct/Skills, BI Report Engine), interactive charting & audio modules, and VM caching improvements:

### Quds Web Engine & Production Server (`package:quds/web.dart`, `package:quds/web_server.dart`)
- Added the Quds Web Engine with `.qhtml` template transpilation, `.env` configuration loader, dual routing (`app/` file-based pages + `routes.quds`), client caching, REST API mode, declarative C FFI loader, and pub plugin support.
- Added a production multi-core Isolate cluster HTTP server with TLS/HTTPS, Gzip compression, rate limiting, security headers, health & Prometheus metrics endpoints, graceful drain, live RSS memory and concurrency guards, VM quotas, and cross-request bytecode/route table caches with lazy built-in modules.
- Added fault-isolated detached server management via local IPC (`quds ps`, `quds stop`, live cache bump) and Quds-authored web frameworks with `quds craft` scaffolding CLI.
- Added full runnable web examples (`example/quds_med_portal`, `example/quds_rest_api`, `example/quds_framework_kit`).

### Embedded Interpreter, VM & Platform Pillars
- Added CodePush-style atomic workspace patching, nested bytecode caching, Tier-1 program caching, `precompileWorkspace`, `List.filled` Tier-1 lowering, JS-safe 53-bit integer bounds for Flutter Web, and fixes for Tier-1 `invokeFunction` and `Map` string-key bailout.
- Added four pure-Dart runtime pillars with CLI demos:
  - Mini-Apps / CodePush runtime (`example/mini_app_codepush_demo.dart`).
  - Plugin Host pipeline (`example/plugin_host_pipeline_demo.dart`).
  - AI CodeAct & Skills sandbox runtime (`example/ai_codeact_skills_demo.dart`).
  - Server BI HTML/SVG Report Engine (`example/server_report_html_svg_demo.dart`).
- Added `quds:audio` module, `viz.pointer()` touch input, multi-screen interpreter apps (`viz.app`), and customizable 2D & 3D static/interactive animated charting primitives.

## 0.1.0-alpha.3

Major release introducing the pure-Dart Embedded Interpreter, Universal Register Bytecode VM, Embedded Code Editor Engine, expanded SDKs, and language/operator enhancements:

### Embedded Interpreter & Universal Register Bytecode VM
- Added pure-Dart embedded Quds interpreter (`package:quds/interpreter.dart`) and isolate runner (`package:quds/interpreter_isolate.dart`) with `QudsSession`, AST parse caching, `FutureOr` synchronous fast-paths, multi-file nested-folder `QudsWorkspace`, and `QudsHostModule` host bridges.
- Added the Universal Register Bytecode VM (`QudsUniversalVm` / `QudsBytecodeVm`) as the default execution engine with 100% language coverage, Tier-1 typed register promotion, 14 general-purpose superinstructions, and native Dart AOT intrinsics for `quds:math`, `quds:json`, `quds:collection`, and `quds:text`.
- Added policy-driven sandboxing (`QudsExecutionPolicy`), native AST debugger (`QudsDebugController`), Time-Travel debugging, `QudsProfiler` (call tree + hotspots), `QudsFormulaEngine`, reactive `QudsNotebook`, and capability-gated `QudsStreamBridge`.
- Added built-in interactive interpreter modules: `quds:viz` 2.0 (interactive geometry, plots, 3D surfaces, vector fields, graphs, animation/timeline engine), `quds:pen` graphics, `quds:data` (`DataTable`, CSV/JSON, regression, FFT), and `quds:assets` binary/text workspace assets.
- Added `quds eval` and `quds repl` CLI commands and `example/scientific_interpreter_demo.dart`.

### Embedded Code Editor Engine
- Added pure-Dart `package:quds/editor_engine.dart` (`QudsEditorEngine`) providing live syntax & semantic highlighting, formatting, real-time syntax/policy diagnostics with quick fixes, context-aware autocomplete, hover documentation, signature help, and SDK catalog metadata.

### Language, Compiler & SDK
- Added `String + any` concatenation, multi-type binary operator overloading in `class` / `augment` / `extend`, unary operator overloading (`-`, `+`, `~`), recursive element-wise `List` unary operations, and linear algebra operators in `quds:math`.
- Completed `quds:async` (timeouts, cancellation, `race`/`waitAll`, `mapConcurrent`, `retryAsync`, `AsyncGate`, `BroadcastChannel`, `Debouncer`/`Throttler`) and `quds:json` (typed decoders, merge, equality) SDKs, and expanded `quds:math` (Tarjan graph algorithms, polygon triangulation, PACF/AR/Holt time series, combinatorics generators, Cohen's d, ridge & logistic regression).
- Hardened `quds migrate` (block-lambda hoisting, single-named-arg widget blocks, nullable callback inference, and Dart SDK >= 3.3.0 validation) and duplicate function signature diagnostics (`E201`).

## 0.1.0-alpha.2

Maintenance and package-quality release targeting full Windows compatibility and 160/160 pub.dev score readiness:

- Fixed a Windows `Uri.file` path crash when analyzing `quds:` SDK libraries that re-export `dart:` libraries (such as `quds:math` exporting `dart:math`).
- Tightened `analyzer` lower bound to `^14.0.0` so `dart pub downgrade && dart analyze` passes cleanly.
- Enabled `package:lints/core.yaml` in `analysis_options.yaml` and resolved all core lint infos (`dart analyze --fatal-infos` passes with 0 issues).
- Expanded public API dartdoc coverage across `lib/quds.dart`, `lib/migrate.dart`, AST nodes, lexer, and source spans (well above the 20% pub.dev threshold).
- Fixed `quds install` when activated from `pub.dev` so users can install VS Code/Cursor/Windsurf/JetBrains/Claude editor support directly without `--no-update` or mutating the pub cache.
- Added automated VS Code extension packaging & release workflow (`.github/workflows/vscode-release.yml`) attaching `quds-<version>.vsix` to GitHub Releases and supporting automated VS Code Marketplace / Open VSX publishing.
- Organized `quds help` into clear command categories, added live non-blocking progress spinners/phase indicators on interactive terminals (on `stderr`, keeping `stdout` pure) across `run`, `build`, `compile`, `analyze`, `test`, `format`, `fix`, `create`, `migrate`, `doctor`, `install`, `benchmark`, and `pub`, and added global `-V`/`--verbose` (or `-v` after a command) and `-q`/`--quiet` flags.
- Updated GitHub Actions CI (`dart.yml`) to Dart `3.14.0` and verified Linux, macOS, Windows, and Flutter pipelines.

## 0.1.0-alpha.1

First public alpha release of the Quds language compiler, standard library, CLI, and editor tooling (targeting language specification 1.2).

### Language & Compiler
- Full lexer, indentation-aware parser, typed AST, static semantic analyzer, Dart code generator, and `.quds` source maps.
- Indentation blocks with `:`, paren-free unified block-call syntax (`QUDS-081`) including direct `return Widget:`, generic block calls (`Widget<T>:`), list-of-block-call `children:` blocks, and block-body lambdas.
- Immutable bindings by default (`name = value`), mutable `var`, compile-time `const`, intentional `shadow`, `readonly Type` views, `Optional<T>` / `missing`, `Result<T, E>` with `?`, `sealed type`, `value class` with `copyWith`, `@Json`, `match` patterns, and loop context (`$.index`, `$.iteration`, `$.isFirst`, `$.item`) across loops and `retry`.
- Dart 3 language features: explicit `init(...) super(...)` / `super.named(...)` forwarding, redirecting generative constructors `init(...) this(...)` / `this.named(...)`, initializer-only `const init` bodies, enhanced enums (`QUDS-025`) with fields/properties/methods/interfaces, named records `(a: 1, b: 2)`, `if ... is ...` and collection `if-is` patterns with `when` guards and `else`, inline `map("k": pat)` patterns, and mutable `var (...)` / `var [...]` destructuring.
- Expanded sound `readonly` runtime boundaries (`QUDS-092`) across Dart and erased (`Object?`) calls for positional/named records, `Result<T, E>`, `MapEntry<K, V>`, `Optional<T>`, `Range<T>`, `StackTrace`, `Runes`, function values, `extensionType`, and deeply immutable `sealedType`, while rejecting unproxyable mutable native classes (such as `dart:io File`) with `E910`.
- Expanded checked cross-library union boundaries (`QUDS-094`) supporting local union type aliases (including `if is`, `guard is`, and exhaustive `match` narrowing), `async` union functions (`Future<A | B>`), and imported union partial applications.
- Custom `implicit cast` and `explicit cast` conversions (`to` / `to?`), including primitive-to-primitive declarations.
- Direct Dart & Flutter interop: external Dart/Flutter setters and mutable fields, generic `void` top bounds (e.g. `showDialog<void>`), callable function-typed fields, and flow narrowing in `collection-if` and `if` expressions.

### Standard Library & External Packages
- Built-in `quds:core`, `quds:math` (exact `Fraction`, linear algebra, statistics, graphs, symbolic/autodiff, intervals, geometry), `quds:text`, and `quds:ext`.
- External pure-Quds packages via `pubspec.yaml` path/git dependencies, dual Quds+Dart publishing (`quds build --package`), barrel re-exports, and isolated Flutter generation under `lib/quds_gen/_packages/`.

### CLI, Editor & Debugging
- `quds` CLI: `run`, `build`, `test`, `analyze`, `format`, `doc`, `create` (including `quds create --f <name>` for Flutter apps), `migrate` (AST-based Dart/Flutter → Quds migrator with feasibility check, semantic compile verification, `lib/` backup excluded from analyzer/editor, before/after line-count summary, and Dart 3 support for `super(...)`, redirecting `this(...)`, enhanced enums, `if-case`, `MapPattern`, destructuring declarations/assignments, and pattern `for-in` loops), `pub`, `flutter`, `doctor`, `install`, `lsp`, `debug`.
- Live step-by-step progress output on `quds run -d ...` and `quds build ...`, plus Windows-safe path handling.
- VS Code extension with TextMate grammar, LSP diagnostics/hover/completion/definition/rename, and live DAP debugging (breakpoints, Flutter hot reload, and live evaluation of `$` / `$.index` / `$.iteration` / `$.item`).
- Cross-platform Flutter example `budget_ledger` paired with standalone pure-Quds package `quds_ledger`.

### Alpha Limitations
- Not all 115 specification rules are certified yet; see `docs/LANGUAGE_READINESS.md` and `docs/OPEN_QUESTIONS.md` for current partial slices and remaining certification gates.
