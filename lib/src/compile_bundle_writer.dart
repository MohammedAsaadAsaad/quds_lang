import 'dart:io';

/// Formats a compiled artifact byte size into a compact human-readable label.
String formatArtifactSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

/// Builds a minimal standalone HTML harness that loads a Dart/Quds WasmGC
/// module (`<base>.wasm` + `<base>.mjs`) and captures `console.log` output.
String buildWasmHtmlHarness({
  required String title,
  required String wasmFileName,
  required String mjsFileName,
}) {
  final safeTitle = _escapeHtml(title);
  final safeWasm = _escapeJs(wasmFileName);
  final safeMjs = _escapeJs(mjsFileName);
  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>$safeTitle — Quds WasmGC</title>
  <style>
    body { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; background: #0f172a; color: #e2e8f0; margin: 24px; }
    h1 { font-size: 16px; color: #38bdf8; margin-bottom: 12px; }
    pre { background: #1e293b; border: 1px solid #334155; border-radius: 8px; padding: 16px; overflow: auto; }
  </style>
</head>
<body>
  <h1>$safeTitle (Quds WasmGC)</h1>
  <pre id="out">Loading $safeTitle...</pre>
  <script type="module">
    import { instantiate, invoke } from './$safeMjs';
    const out = document.getElementById('out');
    const lines = [];
    const origLog = console.log.bind(console);
    console.log = (...args) => {
      origLog(...args);
      lines.push(args.map(String).join(' '));
      out.textContent = lines.join('\\n');
    };
    const module = await WebAssembly.compileStreaming(fetch('./$safeWasm'));
    const instance = await instantiate(module, {});
    invoke(instance);
    if (lines.length === 0) out.textContent = '(completed with no console output)';
  </script>
</body>
</html>
''';
}

/// Writes the Wasm HTML loader next to [wasmOutputPath] and returns the created file.
File writeWasmHtmlHarness(String wasmOutputPath) {
  final file = File(wasmOutputPath);
  final fileName = file.uri.pathSegments.last;
  final stem = fileName.endsWith('.wasm')
      ? fileName.substring(0, fileName.length - 5)
      : fileName;
  final dirPath = file.parent.path;
  final htmlFile = File('$dirPath${Platform.pathSeparator}$stem.html');
  htmlFile.writeAsStringSync(
    buildWasmHtmlHarness(
      title: stem,
      wasmFileName: fileName,
      mjsFileName: '$stem.mjs',
    ),
  );
  return htmlFile;
}

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _escapeJs(String value) =>
    value.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
