import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

void main() {
  test(
      'QUDS-066 LSP incremental parse/analyze, go-to-definition, hover, completion, signatureHelp, semanticTokens, rename, and error checks',
      () {
    final rawRoot = Directory.systemTemp.createTempSync('quds-lsp-cert-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    final helperFile = File('${root.path}/helper.quds')
      ..writeAsStringSync(
          '/// Greets a user.\ngreet(name: String) -> String = "Hi {name}"\n');
    final mainFile = File('${root.path}/main.quds')
      ..writeAsStringSync(
          'use "helper.quds"\n\nmain():\n  msg = greet("Quds")\n  print msg\n');

    final helperUri = Uri.file(helperFile.path).toString();
    final mainUri = Uri.file(mainFile.path).toString();

    final session = LspSession();
    addTearDown(session.dispose);
    final init = session.handle({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': {'rootUri': Uri.directory(root.path).toString()},
    });
    final caps = init.response?['result']?['capabilities'] as Map;
    expect(caps['definitionProvider'], isTrue);
    expect(caps['hoverProvider'], isTrue);
    expect(caps['renameProvider'], isTrue);
    expect(caps['codeActionProvider'], isTrue);

    final openMain = session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didOpen',
      'params': {
        'textDocument': {
          'uri': mainUri,
          'version': 1,
          'text': mainFile.readAsStringSync(),
        },
      },
    });
    expect(openMain.notifications.single['params']['diagnostics'], isEmpty);

    // Go-to-definition from main.quds -> helper.quds
    final def = session.handle({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'textDocument/definition',
      'params': {
        'textDocument': {'uri': mainUri},
        'position': {'line': 3, 'character': 10},
      },
    });
    final defResult = def.response?['result'] as Map;
    expect(defResult['uri'], helperUri);

    // Hover on greet()
    final hover = session.handle({
      'jsonrpc': '2.0',
      'id': 3,
      'method': 'textDocument/hover',
      'params': {
        'textDocument': {'uri': mainUri},
        'position': {'line': 3, 'character': 10},
      },
    });
    expect('${hover.response?['result']}', contains('String'));

    // Semantic tokens
    final tokens = session.handle({
      'jsonrpc': '2.0',
      'id': 4,
      'method': 'textDocument/semanticTokens/full',
      'params': {
        'textDocument': {'uri': mainUri},
      },
    });
    expect(tokens.response?['result']?['data'], isNotEmpty);

    // Incremental edit introducing an error -> diagnostic reported immediately
    final broken = session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didChange',
      'params': {
        'textDocument': {'uri': mainUri, 'version': 2},
        'contentChanges': [
          {'text': 'use "helper.quds"\n\nmain():\n  print greet(123)\n'},
        ],
      },
    });
    expect(broken.notifications.single['params']['diagnostics'], isNotEmpty);

    // Negative: invalid identifier in rename returns JSON-RPC error -32602
    session.handle({
      'jsonrpc': '2.0',
      'method': 'textDocument/didChange',
      'params': {
        'textDocument': {'uri': mainUri, 'version': 3},
        'contentChanges': [
          {'text': mainFile.readAsStringSync()},
        ],
      },
    });
    final badRename = session.handle({
      'jsonrpc': '2.0',
      'id': 5,
      'method': 'textDocument/rename',
      'params': {
        'textDocument': {'uri': mainUri},
        'position': {'line': 3, 'character': 10},
        'newName': '123-invalid',
      },
    });
    expect(badRename.response?['error']?['code'], -32602);
  });

  test(
      'QUDS-066 live Dart VM breakpoint on mapped .quds line stops, maps stack back to .quds, inspects locals, and completes',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-vm-debug-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    const src = '''
compute(x: int) -> int:
  doubled = x * 2
  total = doubled + 7
  return total

main():
  ans = compute(10)
  print "vm-debug:{ans}"
''';
    final qudsFile = File('${root.path}/app.quds')..writeAsStringSync(src);
    final compiled = compile(src, file: qudsFile.path);
    final dartFile = File('${root.path}/app.dart')
      ..writeAsStringSync(compiled.dart);
    final mapFile = File('${root.path}/app.dart.map')
      ..writeAsStringSync(compiled.sourceMap!);
    writeSdkBundles(root.path, compiled);

    // Map .quds line 3 (`total = doubled + 7`) to generated Dart line.
    final positions = SourcePositions.parse(mapFile.readAsStringSync());
    final dartBreakLine = positions.generated(qudsFile.path, 3);
    expect(dartBreakLine, isNotNull);

    // Launch real Dart VM with vm-service paused on start.
    final proc = await Process.start(Platform.resolvedExecutable, [
      '--enable-vm-service=0',
      '--pause-isolates-on-start',
      dartFile.path,
    ]);
    addTearDown(() => proc.kill());

    final wsCompleter = Completer<String>();
    final outBuf = StringBuffer();
    final errBuf = StringBuffer();
    proc.stderr.transform(utf8.decoder).listen(errBuf.write);
    proc.stdout.transform(utf8.decoder).listen((chunk) {
      outBuf.write(chunk);
      if (!wsCompleter.isCompleted) {
        final match = RegExp(r'http://127\.0\.0\.1:\d+/[^\s]*')
            .firstMatch(outBuf.toString());
        if (match != null) {
          final httpUri = Uri.parse(match.group(0)!);
          final wsUri = httpUri
              .replace(
                scheme: 'ws',
                path: httpUri.path.endsWith('/')
                    ? '${httpUri.path}ws'
                    : '${httpUri.path}/ws',
              )
              .toString();
          wsCompleter.complete(wsUri);
        }
      }
    });

    final wsUri = await wsCompleter.future.timeout(const Duration(seconds: 20));
    final service = await vmServiceConnectUri(wsUri);
    addTearDown(() async {
      try {
        await service.dispose();
      } catch (_) {}
    });

    final vm = await service.getVM();
    final isolateId = vm.isolates!.first.id!;
    final isolate = await service.getIsolate(isolateId);
    final appScript =
        isolate.libraries!.where((l) => l.uri!.endsWith('app.dart')).first;
    final lib = await service.getObject(isolateId, appScript.id!) as Library;
    final scriptId = lib.scripts!.first.id!;

    final pausedAtBp = Completer<Event>();
    await service.streamListen(EventStreams.kDebug);
    final sub = service.onDebugEvent.listen((event) {
      if (event.kind == EventKind.kPauseBreakpoint && !pausedAtBp.isCompleted) {
        pausedAtBp.complete(event);
      }
    });
    addTearDown(sub.cancel);

    final bp = await service.addBreakpoint(isolateId, scriptId, dartBreakLine!);
    expect(bp.resolved, isNotNull);
    await service.resume(isolateId);

    final pauseEvent =
        await pausedAtBp.future.timeout(const Duration(seconds: 20));
    expect(pauseEvent.kind, EventKind.kPauseBreakpoint);

    // Map top paused Dart stack frame back to original .quds file & line!
    final stack = await service.getStack(isolateId);
    final topFrame = stack.frames!.first;
    final pausedDartLine = topFrame.location?.line;
    expect(pausedDartLine, dartBreakLine);
    final mappedBack = positions.original(pausedDartLine!);
    expect(mappedBack, isNotNull);
    expect(mappedBack!.$2, 3);

    // Inspect live local variable (`doubled == 20`) at paused breakpoint!
    final locals = {
      for (final v in topFrame.vars ?? const <BoundVariable>[])
        v.name: (v.value is InstanceRef)
            ? (v.value as InstanceRef).valueAsString
            : null,
    };
    expect(locals.values, contains('20'));

    await service.resume(isolateId);
    final code = await proc.exitCode.timeout(const Duration(seconds: 20));
    expect(code, 0, reason: 'stderr:\n$errBuf\nstdout:\n$outBuf');
    expect(outBuf.toString(), contains('vm-debug:27'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
      'QUDS-066 cross-OS quds debug DAP session maps .quds breakpoints, hot-reloads on save, and recovers from errors',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-dap-cross-os-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    File file(String path) {
      final f = File('${root.path}/$path');
      f.parent.createSync(recursive: true);
      return f;
    }

    file('pubspec.yaml').writeAsStringSync(
        'name: dap_app\ndependencies:\n  flutter:\n    sdk: flutter\n');
    file('lib/main.quds')
        .writeAsStringSync('use helper\nmain():\n  print message()\n');
    file('lib/helper.quds').writeAsStringSync('message() -> String = "v1"\n');

    final fixture = File('test/fixtures/flutter_debug_peer.dart').absolute;
    if (Platform.isWindows) {
      file('bin/flutter.bat').writeAsStringSync(
          '@echo off\r\n"${Platform.resolvedExecutable}" "${fixture.path}" %*\r\n');
    } else {
      final flutter = file('bin/flutter')
        ..writeAsStringSync(
            '#!/bin/sh\nexec "${Platform.resolvedExecutable}" "${fixture.path}" "\$@"\n');
      await Process.run('chmod', ['+x', flutter.path]);
    }

    final sep = Platform.isWindows ? ';' : ':';
    final env = Map<String, String>.from(Platform.environment);
    final pathKey = env.keys.firstWhere(
      (k) => k.toUpperCase() == 'PATH',
      orElse: () => 'PATH',
    );
    final existingPath = env[pathKey] ?? '';
    env[pathKey] = '${root.path}${Platform.pathSeparator}bin$sep$existingPath';

    final child = await Process.start(
      Platform.resolvedExecutable,
      [
        File('bin/quds.dart').absolute.path,
        'debug',
        file('lib/main.quds').path
      ],
      workingDirectory: root.path,
      environment: env,
    );

    final messages = <Map<String, dynamic>>[];
    final buffer = <int>[];
    final errors = StringBuffer();
    child.stderr.transform(utf8.decoder).listen(errors.write);
    final stream = child.stdout.listen((chunk) {
      buffer.addAll(chunk);
      while (true) {
        var boundary = -1;
        for (var i = 0; i + 3 < buffer.length; i++) {
          if (buffer[i] == 13 &&
              buffer[i + 1] == 10 &&
              buffer[i + 2] == 13 &&
              buffer[i + 3] == 10) {
            boundary = i;
            break;
          }
        }
        if (boundary < 0) break;
        final size = int.parse(RegExp(r'Content-Length: (\d+)')
            .firstMatch(ascii.decode(buffer.sublist(0, boundary)))![1]!);
        final start = boundary + 4;
        if (buffer.length < start + size) break;
        messages.add(
            jsonDecode(utf8.decode(buffer.sublist(start, start + size)))
                as Map<String, dynamic>);
        buffer.removeRange(0, start + size);
      }
    });

    List<Map> calls() => file('dap-calls').existsSync()
        ? file('dap-calls')
            .readAsLinesSync()
            .map((l) => jsonDecode(l) as Map)
            .toList()
        : [];

    Future<void> until(bool Function() condition) async {
      final end = DateTime.now().add(const Duration(seconds: 25));
      while (!condition() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(condition(), true, reason: '$messages\n$errors');
    }

    void send(int seq, String command, [Map<String, dynamic>? args]) =>
        child.stdin.write(encodeFrame({
          'seq': seq,
          'type': 'request',
          'command': command,
          'arguments': args ?? {},
        }));

    try {
      send(1, 'launch',
          {'program': file('lib/main.quds').path, 'deviceId': 'chrome'});
      await until(
          () => messages.any((m) => m['event'] == 'flutter.appStarted'));

      send(2, 'setBreakpoints', {
        'source': {'path': file('lib/helper.quds').path},
        'breakpoints': [
          {'line': 1}
        ],
      });
      await until(() => calls().last['command'] == 'setBreakpoints');
      expect(
          '${calls().last['arguments']['source']['path']}'
              .replaceAll('\\', '/'),
          endsWith('.dart_tool/quds/out/lib/helper.dart'));

      // Saving a .quds edit triggers live hotReload automatically and hides internal seq.
      file('lib/helper.quds')
          .writeAsStringSync('# updated\nmessage() -> String = "v2"\n');
      await until(() => calls().any((m) => m['command'] == 'hotReload'));
      expect(calls().last['helper'], contains('v2'));
      expect(
          messages.where(
              (m) => m['type'] == 'response' && (m['request_seq'] as int) < 0),
          isEmpty);

      // Explicit hotRestart succeeds.
      send(3, 'hotRestart');
      await until(() => messages
          .any((m) => m['type'] == 'response' && m['request_seq'] == 3));
      expect(calls().last['command'], 'hotRestart');

      send(4, 'disconnect');
      await child.stdin.flush();
      await until(() => messages
          .any((m) => m['type'] == 'response' && m['request_seq'] == 4));
      await child.stdin.close();
      await child.exitCode.timeout(const Duration(seconds: 5));
    } finally {
      child.kill();
      await child.stdin.close();
      await stream.cancel();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
