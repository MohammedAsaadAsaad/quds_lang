import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

String _applyLspEdits(String source, List<dynamic> edits) {
  final lines = source.split('\n');
  int offsetOf(int line, int character) {
    var off = 0;
    for (var i = 0; i < line && i < lines.length; i++) {
      off += lines[i].length + 1;
    }
    return off + character;
  }

  final mapped = <({int start, int end, String text})>[];
  for (final raw in edits) {
    final edit = raw as Map<String, dynamic>;
    final range = edit['range'] as Map<String, dynamic>;
    final start = range['start'] as Map<String, dynamic>;
    final end = range['end'] as Map<String, dynamic>;
    mapped.add((
      start: offsetOf(
          (start['line'] as num).toInt(), (start['character'] as num).toInt()),
      end: offsetOf(
          (end['line'] as num).toInt(), (end['character'] as num).toInt()),
      text: edit['newText'] as String,
    ));
  }
  mapped.sort((a, b) => b.start.compareTo(a.start));
  var current = source;
  for (final e in mapped) {
    current = current.replaceRange(e.start, e.end, e.text);
  }
  return current;
}

void main() {
  test(
      'QUDS-062 LSP live editor target/device context switches when-branches dynamically',
      () {
    final root = Directory.systemTemp.createTempSync('quds-lsp-target-');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/app.quds');
    final uri = Uri.file(file.absolute.path).toString();

    const src = '''
when platform == "web":
  webOnly() -> String = "from-web"
when platform != "web":
  vmOnly() -> String = "from-vm"

main():
  print webOnly()
''';
    file.writeAsStringSync(src);

    final session = LspSession();
    addTearDown(session.dispose);
    final init = session.handle({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': {
        'rootUri': Uri.directory(root.path).toString(),
        'initializationOptions': {'targetPlatform': 'vm', 'flutter': false},
      },
    });
    expect(init.response?['result']?['capabilities']?['codeActionProvider'],
        isTrue);

    // On VM target, calling webOnly() produces an error diagnostic.
    final opened = session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didOpen',
      'params': {
        'textDocument': {'uri': uri, 'version': 1, 'text': src},
      },
    });
    final vmDiags =
        opened.notifications.single['params']['diagnostics'] as List;
    expect(vmDiags, isNotEmpty,
        reason: 'webOnly() should fail under vm target');

    // Switch live editor context to web via quds/setTargetContext -> 0 errors!
    final switchedWeb = session.handle({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'quds/setTargetContext',
      'params': {'targetPlatform': 'web', 'flutter': true},
    });
    expect(switchedWeb.response?['result']?['targetPlatform'], 'web');
    expect(switchedWeb.response?['result']?['flutter'], isTrue);
    final webDiags =
        switchedWeb.notifications.single['params']['diagnostics'] as List;
    expect(webDiags, isEmpty,
        reason: 'webOnly() should succeed under web target: $webDiags');

    // Switch back to vm via workspace/didChangeConfiguration -> error returns!
    final switchedVm = session.handle({
      'jsonrpc': '2.0',
      'method': 'workspace/didChangeConfiguration',
      'params': {
        'settings': {
          'quds': {'targetPlatform': 'vm', 'flutter': false},
        },
      },
    });
    final backVmDiags =
        switchedVm.notifications.single['params']['diagnostics'] as List;
    expect(backVmDiags, isNotEmpty,
        reason: 'webOnly() should fail again after switching back to vm');
  });

  test(
      'QUDS-065 LSP project-wide multi-file rename and textDocument/codeAction quick fixes',
      () {
    final root = Directory.systemTemp.createTempSync('quds-lsp-refactor-');
    addTearDown(() => root.deleteSync(recursive: true));

    final libFile = File('${root.path}/lib.quds');
    final appFile = File('${root.path}/app.quds');
    final prefixedFile = File('${root.path}/prefixed.quds');

    const libSrc = 'formatTag(name: String) -> String = "TAG:{name}"\n';
    const appSrc = '''use "lib.quds" show formatTag

main():
  print formatTag("one")
''';
    const prefixedSrc = '''use "lib.quds" as lib

main():
  print lib.formatTag("two")
''';
    libFile.writeAsStringSync(libSrc);
    appFile.writeAsStringSync(appSrc);
    prefixedFile.writeAsStringSync(prefixedSrc);

    final libUri = Uri.file(libFile.absolute.path).toString();
    final appUri = Uri.file(appFile.absolute.path).toString();
    final prefixedUri = Uri.file(prefixedFile.absolute.path).toString();

    final session = LspSession();
    addTearDown(session.dispose);
    session.handle({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': {'rootUri': Uri.directory(root.path).toString()},
    });
    session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didOpen',
      'params': {
        'textDocument': {'uri': libUri, 'version': 1, 'text': libSrc},
      },
    });
    session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didOpen',
      'params': {
        'textDocument': {'uri': appUri, 'version': 1, 'text': appSrc},
      },
    });

    // Rename formatTag -> renderLabel across lib.quds, app.quds (show + call), and disk-only prefixed.quds (lib.formatTag).
    final renameResp = session.handle({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'textDocument/rename',
      'params': {
        'textDocument': {'uri': appUri},
        'position': {'line': 3, 'character': 10},
        'newName': 'renderLabel',
      },
    });
    final changes =
        renameResp.response?['result']?['changes'] as Map<String, dynamic>?;
    expect(changes, isNotNull);
    expect(changes!.keys, containsAll([libUri, appUri, prefixedUri]));

    final newLib = _applyLspEdits(libSrc, changes[libUri] as List);
    final newApp = _applyLspEdits(appSrc, changes[appUri] as List);
    final newPrefixed =
        _applyLspEdits(prefixedSrc, changes[prefixedUri] as List);

    expect(newLib, contains('renderLabel(name: String)'));
    expect(newApp, contains('show renderLabel'));
    expect(newApp, contains('print renderLabel("one")'));
    expect(newPrefixed, contains('lib.renderLabel("two")'));

    libFile.writeAsStringSync(newLib);
    appFile.writeAsStringSync(newApp);
    prefixedFile.writeAsStringSync(newPrefixed);
    expect(compile(newApp, file: appFile.path).dart, isNotEmpty);
    expect(compile(newPrefixed, file: prefixedFile.path).dart, isNotEmpty);

    // Quick-fix codeAction via LSP (E202 immutable reassignment + W002 unused import).
    final fixFile = File('${root.path}/needs_fix.quds');
    final fixUri = Uri.file(fixFile.absolute.path).toString();
    const brokenSrc = '''use dart:math

main():
  count = 1
  count = 2
  print count
''';
    fixFile.writeAsStringSync(brokenSrc);
    session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didOpen',
      'params': {
        'textDocument': {'uri': fixUri, 'version': 1, 'text': brokenSrc},
      },
    });
    final actionResp = session.handle({
      'jsonrpc': '2.0',
      'id': 3,
      'method': 'textDocument/codeAction',
      'params': {
        'textDocument': {'uri': fixUri},
        'range': {
          'start': {'line': 0, 'character': 0},
          'end': {'line': 5, 'character': 0},
        },
        'context': {'diagnostics': []},
      },
    });
    final actions = actionResp.response?['result'] as List;
    expect(actions, isNotEmpty);
    final action = actions.first as Map<String, dynamic>;
    expect(action['kind'], 'quickfix');
    final fixedText =
        _applyLspEdits(brokenSrc, action['edit']['changes'][fixUri] as List);
    expect(fixedText, contains('var count = 1'));
    expect(fixedText, isNot(contains('use dart:math')));
    expect(compile(fixedText, file: fixFile.path).dart, isNotEmpty);
  });

  test(
      'QUDS-063 quds compile exe builds and executes a real native OS executable alongside CLI commands',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-native-exe-');
    addTearDown(() => root.deleteSync(recursive: true));

    final appFile = File('${root.path}/hello_native.quds')
      ..writeAsStringSync('''
fib(n: int) -> int:
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

main():
  print "native-exe:{fib(10)}"
''');

    final exePath =
        '${root.path}/hello_native${Platform.isWindows ? '.exe' : ''}';
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'run',
      'bin/quds.dart',
      'compile',
      'exe',
      appFile.path,
      '-o',
      exePath,
    ]);
    expect(compiled.exitCode, 0,
        reason: '${compiled.stdout}\n${compiled.stderr}');
    expect(File(exePath).existsSync(), isTrue);

    final runExe = await Process.run(exePath, const []);
    expect(runExe.exitCode, 0, reason: '${runExe.stdout}\n${runExe.stderr}');
    expect('${runExe.stdout}'.trim(), 'native-exe:55');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-070 dart:ffi on VM, dart:js_interop on JS, platform channels, and negative FFI gate',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-ffi-js-interop-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    // 1. Real dart:ffi program compiled, analyzed, and executed on Dart VM.
    const ffiSrc = '''
use dart:ffi as ffi

main():
  sz32 = ffi.sizeOf<ffi.Int32>()
  sz64 = ffi.sizeOf<ffi.Int64>()
  zeroAddr = ffi.nullptr.address == 0
  print "ffi:{sz32}:{sz64}:{zeroAddr}"
''';
    final ffiQuds = File('${root.path}/ffi_demo.quds')
      ..writeAsStringSync(ffiSrc);
    final ffiCompiled = compile(ffiSrc, file: ffiQuds.path);
    final ffiDart = File('${root.path}/ffi_demo.dart')
      ..writeAsStringSync(ffiCompiled.dart);
    writeSdkBundles(root.path, ffiCompiled);

    final ffiAnalyze = await Process.run(
        Platform.resolvedExecutable, ['analyze', ffiDart.path]);
    expect(ffiAnalyze.exitCode, 0,
        reason: '${ffiAnalyze.stdout}${ffiAnalyze.stderr}');
    final ffiRun =
        await Process.run(Platform.resolvedExecutable, [ffiDart.path]);
    expect(ffiRun.exitCode, 0, reason: '${ffiRun.stdout}${ffiRun.stderr}');
    expect('${ffiRun.stdout}'.trim(), 'ffi:4:8:true');

    // 2. Real dart:js_interop program compiled with targetPlatform: 'web', analyzed, and executed on Node via dart2js.
    const jsSrc = '''
use dart:js_interop

main():
  jsText = "quds-js".toJS
  roundTrip = jsText.toDart
  print "js-interop:{roundTrip}"
''';
    final jsQuds = File('${root.path}/js_demo.quds')..writeAsStringSync(jsSrc);
    final jsCompiled = compile(jsSrc, file: jsQuds.path, targetPlatform: 'web');
    expect(jsCompiled.dart, contains("import 'dart:js_interop';"));
    final jsDart = File('${root.path}/js_demo.dart')
      ..writeAsStringSync(jsCompiled.dart);
    final jsAnalyze = await Process.run(
        Platform.resolvedExecutable, ['analyze', jsDart.path]);
    expect(jsAnalyze.exitCode, 0,
        reason: '${jsAnalyze.stdout}${jsAnalyze.stderr}');
    final jsOut = '${root.path}/js_demo.js';
    final jsBuild = await Process.run(Platform.resolvedExecutable,
        ['compile', 'js', jsDart.path, '-o', jsOut]);
    expect(jsBuild.exitCode, 0, reason: '${jsBuild.stdout}${jsBuild.stderr}');
    final node = await Process.run('node', [
      '-e',
      'globalThis.self = globalThis; require(process.argv[1]);',
      jsOut,
    ]);
    expect(node.exitCode, 0, reason: '${node.stdout}${node.stderr}');
    expect('${node.stdout}'.trim(), 'js-interop:quds-js');

    // 3. Platform channel interop compiles cleanly for Flutter target.
    const channelSrc = '''
use package:flutter/services.dart as services

pingDevice() async -> dynamic:
  channel = services.MethodChannel("dev.quds/device")
  return await channel.invokeMethod("ping")
''';
    final channelCompiled =
        compile(channelSrc, file: '${root.path}/channel.quds', flutter: true);
    expect(channelCompiled.dart,
        contains("import 'package:flutter/services.dart' as services;"));
    expect(channelCompiled.dart, contains('services.MethodChannel'));

    // 4. Negative check: using FFI Pointer without importing dart:ffi rejects with E910.
    expect(
      () => compile('read(p: Pointer<Int32>) -> int = 0\nmain():\n  print 1\n'),
      throwsA(isA<CompilerException>().having((e) => e.code, 'code', 'E910')),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-072 quds build --watch detects quds.yaml manifest and source changes without relaunch',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-watch-deps-');
    addTearDown(() => root.deleteSync(recursive: true));

    final qudsYaml = File('${root.path}/quds.yaml')
      ..writeAsStringSync('name: watch_demo\nformat:\n  indent: 2\n');
    final source = File('${root.path}/app.quds')
      ..writeAsStringSync('main():\n  print "v1"\n');

    final process = await Process.start(Platform.resolvedExecutable, [
      'run',
      'bin/quds.dart',
      'build',
      '--watch',
      source.path,
    ]);
    addTearDown(() => process.kill());

    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();
    process.stdout.transform(utf8.decoder).listen(stdoutBuf.write);
    process.stderr.transform(utf8.decoder).listen(stderrBuf.write);

    Future<void> waitFor(bool Function(String) predicate, String label) async {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(deadline)) {
        if (predicate(stdoutBuf.toString())) return;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      fail(
          'Timed out waiting for $label.\nstdout:\n$stdoutBuf\nstderr:\n$stderrBuf');
    }

    await waitFor((s) => s.contains('Built'), 'initial Built');
    // Touch quds.yaml -> watcher should detect manifest change & refresh without relaunch.
    qudsYaml.writeAsStringSync('name: watch_demo\nformat:\n  indent: 4\n');
    await waitFor(
      (s) => s.contains('Dependencies changed; refreshing project...'),
      'manifest refresh notice',
    );
    // Edit .quds source -> watcher should rebuild automatically.
    final builtBefore = 'Built'.allMatches(stdoutBuf.toString()).length;
    source.writeAsStringSync('main():\n  print "v2"\n');
    await waitFor(
      (s) => 'Built'.allMatches(s).length > builtBefore,
      'incremental source rebuild',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
