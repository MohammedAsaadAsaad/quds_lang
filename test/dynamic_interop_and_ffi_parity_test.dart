import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

Future<String> _compileAndRunDart(String source, String stem) async {
  final dir = await Directory.systemTemp.createTemp('quds_p3_');
  try {
    final compilation = compile(source, file: '$stem.quds');
    writeSdkBundles(dir.path, compilation);
    final dartFile = File('${dir.path}/$stem.dart');
    await dartFile.writeAsString(compilation.dart);
    final res = await Process.run(Platform.resolvedExecutable, [
      'run',
      dartFile.path,
    ]);
    if (res.exitCode != 0) {
      fail('Generated Dart failed (exit ${res.exitCode}):\n'
          '--- DART ---\n${compilation.dart}\n'
          '--- STDERR ---\n${res.stderr}');
    }
    return '${res.stdout}'.trim();
  } finally {
    await dir.delete(recursive: true);
  }
}

void main() {
  group('Point 3A — Better dynamic Dart interop typing', () {
    test(
        'jsonDecode dynamic indexing, mutation, loops, conditions, unary not, and method chaining compile and execute cleanly',
        () async {
      const source = '''
use dart:convert

main() -> void:
  data = jsonDecode(r'{"name": "  Quds  ", "count": 5, "ok": true, "items": [10, 20, 30]}')
  data["extra"] = 7
  trimmed = data["name"].trim()
  var total = data["count"] + data["extra"]
  if data["ok"] and not (data["count"] == 0):
    for item in data["items"]:
      total += item
  flagLabel = if data["ok"]: "yes" else: "no"
  fallback = data["missing"] ?? "none"
  print("{trimmed}|{total}|{flagLabel}|{fallback}")
''';
      final out = await _compileAndRunDart(source, 'dynamic_json_interop');
      expect(out, equals('Quds|72|yes|none'));
    });

    test('for-in with index on dynamic list executes cleanly', () async {
      const source = '''
use dart:convert

main() -> void:
  raw = jsonDecode(r'["a", "b", "c"]')
  var buf = ""
  for (i, v) in raw:
    buf += "{i}:{v};"
  print(buf)
''';
      final out = await _compileAndRunDart(source, 'dynamic_list_indexed');
      expect(out, equals('0:a;1:b;2:c;'));
    });

    test('readonly dynamic still rejects indexed mutation with E307', () {
      const source = '''
mutate(d: readonly dynamic) -> void:
  d["x"] = 1
''';
      expect(
        () => compile(source, file: 'readonly_dynamic.quds'),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', equals('E307'))),
      );
    });
  });

  group('Point 3B — Unified quds:ffi parity (VM + compiled Dart + AOT exe)',
      () {
    test(
        'same quds:ffi program produces identical results in QudsSession VM and standalone compiled native AOT executable',
        () async {
      if (!Platform.isLinux) {
        markTestSkipped('Linux shared library test');
        return;
      }
      final tmp = await Directory.systemTemp.createTemp('quds_ffi_parity_');
      try {
        // Build a tiny real C shared library with add_ints & mul_double
        final cFile = File('${tmp.path}/quds_native_math.c');
        final soPath = '${tmp.path}/libquds_native_math.so';
        await cFile.writeAsString('''
#include <math.h>
int add_ints(int a, int b) { return a + b; }
int negate_int(int a) { return -a; }
double hypot_pair(double a, double b) { return sqrt(a * a + b * b); }
double triple_val(double x) { return x * 3.0; }
''');
        final gcc = await Process.run(
          'gcc',
          ['-shared', '-fPIC', '-O2', cFile.path, '-lm', '-o', soPath],
        );
        if (gcc.exitCode != 0) {
          markTestSkipped('gcc not available: ${gcc.stderr}');
          return;
        }

        final qudsSource = '''
use quds:ffi as ffi

main() -> void:
  if not ffi.isSupported():
    print("unsupported")
    return
  h = ffi.open("$soPath")
  a = ffi.callInt2(h, "add_ints", 19, 23)
  b = ffi.callInt1(h, "negate_int", -7)
  c = ffi.callDouble1(h, "triple_val", 4.5)
  d = ffi.callDouble2(h, "hypot_pair", 3.0, 4.0)
  ffi.close(h)
  print("{a}|{b}|{c.toStringAsFixed(1)}|{d.toStringAsFixed(1)}")
''';

        // 1. Run inside QudsSession VM (policy-gated)
        final session = QudsSession(
          policy: QudsExecutionPolicy(
            name: 'ffi_parity_test',
            allowFfi: true,
            allowedLibraries: const {'quds:ffi'},
            allowedFfiLibraries: {soPath},
          ),
        );
        final vmRes = await session.run('$qudsSource\nmain()\n');
        expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
        final vmOut = vmRes.printedLines.join('\n').trim();
        expect(vmOut, equals('42|7|13.5|5.0'));

        // 2. Compile to Dart + native AOT executable (`dart compile exe`) and run
        final compilation = compile(qudsSource, file: 'ffi_parity.quds');
        writeSdkBundles(tmp.path, compilation);
        final dartEntry = File('${tmp.path}/ffi_parity.dart');
        await dartEntry.writeAsString(compilation.dart);
        final exePath = '${tmp.path}/ffi_parity_exe';
        final aot = await Process.run(
          Platform.resolvedExecutable,
          ['compile', 'exe', dartEntry.path, '-o', exePath],
        );
        expect(aot.exitCode, 0, reason: '${aot.stderr}');

        final exeRun = await Process.run(exePath, const []);
        expect(exeRun.exitCode, 0, reason: '${exeRun.stderr}');
        final aotOut = '${exeRun.stdout}'.trim();
        expect(aotOut, equals(vmOut));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('quds:ffi compiles cleanly to web stub on targetPlatform: web', () {
      const source = '''
use quds:ffi as ffi

main() -> void:
  print(ffi.isSupported())
''';
      final webComp = compile(
        source,
        file: 'ffi_web.quds',
        targetPlatform: 'web',
      );
      final ffiBundle =
          webComp.bundles.firstWhere((b) => b.fileName == 'quds_ffi.dart');
      expect(ffiBundle.source, isNot(contains('dart:ffi')));
      expect(ffiBundle.source, contains('bool isSupported() => false;'));
    });
  });
}
