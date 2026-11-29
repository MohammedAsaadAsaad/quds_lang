import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

Future<({int status, Map<String, String> headers, String body})> _get(
  HttpClient client,
  Uri uri,
) async {
  final req = await client.getUrl(uri);
  final res = await req.close();
  final body = await utf8.decoder.bind(res).join();
  final h = <String, String>{};
  res.headers.forEach((k, v) => h[k.toLowerCase()] = v.join(', '));
  return (status: res.statusCode, headers: h, body: body);
}

void main() {
  group('Fault Isolation & Independent Server Process Manager (IPC)', () {
    test(
        'exceptions and syntax errors inside Quds pages return HTTP 500 without crashing the server, and recover on hot-swap',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_fault_iso_');
      try {
        File('${tmp.path}/app/ok.quds')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "alive": true
''');
        File('${tmp.path}/app/boom.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    throw "Unhandled runtime failure in page"
''');
        File('${tmp.path}/app/broken.qhtml')
            .writeAsStringSync('{% if true %}<p>missing endif</p>');

        final server = QudsHttpServer(
          rootDir: tmp.path,
          host: '127.0.0.1',
          port: 0,
        );
        await server.start();
        final client = HttpClient();
        try {
          // 1. Runtime throw inside Quds page -> 500, server stays alive
          final boomRes = await _get(client, server.uri.resolve('/boom'));
          expect(boomRes.status, 500);
          expect(boomRes.body, contains('Unhandled runtime failure in page'));

          // 2. Broken .qhtml syntax -> 500, server stays alive
          final brokenRes = await _get(client, server.uri.resolve('/broken'));
          expect(brokenRes.status, 500);

          // 3. Healthy route is completely unaffected!
          final okRes = await _get(client, server.uri.resolve('/ok'));
          expect(okRes.status, 200);
          expect((jsonDecode(okRes.body) as Map)['alive'], isTrue);

          // 4. Fix /boom on disk -> recovers immediately to 200 without restart!
          File('${tmp.path}/app/boom.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "recovered": true
''');
          final recovered = await _get(client, server.uri.resolve('/boom'));
          expect(recovered.status, 200);
          expect((jsonDecode(recovered.body) as Map)['recovered'], isTrue);
        } finally {
          client.close(force: true);
          await server.close(force: true);
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test(
        'spawns multiple independent OS server processes, lists them live over IPC, bumps cache version, and stops by port and by PID',
        () async {
      final regDir = Directory.systemTemp.createTempSync('quds_ipc_registry_');
      final registry = QudsWebServerRegistry(registryDir: regDir.path);
      final cliPath = File('bin/quds.dart').absolute.path;
      final client = HttpClient();

      try {
        // 1. Spawn Server #1 (pure REST API) as an independent detached OS process
        final s1 = await registry.spawnDetachedServer(
          projectDir: 'example/quds_rest_api',
          qudsCliEntrypoint: cliPath,
          host: '127.0.0.1',
          port: 0,
        );
        expect(s1.record.pid, isNot(equals(pid)));
        expect(s1.record.port, greaterThan(0));

        // 2. Spawn Server #2 (full portal with native C FFI + package:crypto plugins) as a SECOND independent OS process
        final s2 = await registry.spawnDetachedServer(
          projectDir: 'example/quds_med_portal',
          qudsCliEntrypoint: cliPath,
          host: '127.0.0.1',
          port: 0,
        );
        expect(s2.record.pid, isNot(equals(pid)));
        expect(s2.record.pid, isNot(equals(s1.record.pid)));
        expect(s2.record.port, isNot(equals(s1.record.port)));

        // Send a real HTTP request to each independent server
        final r1 = await _get(client, Uri.parse('${s1.record.uri}/health'));
        expect(r1.status, 200);
        expect((jsonDecode(r1.body) as Map)['status'], 'healthy');

        final r2 = await _get(client, Uri.parse('${s2.record.uri}/'));
        expect(r2.status, 200);
        expect(r2.body, contains('بوابة قُدس الطبية الذكية'));

        // 3. List ALL live servers over the IPC control channel from master registry
        final live = await registry.listLiveServers();
        expect(live, hasLength(2));
        final live1 = live.firstWhere((e) => e.record.pid == s1.record.pid);
        final live2 = live.firstWhere((e) => e.record.pid == s2.record.pid);
        expect(live1.totalRequests, greaterThanOrEqualTo(1));
        expect(live2.totalRequests, greaterThanOrEqualTo(1));

        // 4. Bump client cache version on Server #1 LIVE over IPC without restart!
        final bumped =
            await registry.bumpCacheVersionByTarget(s1.record.port, 'v99');
        expect(bumped, 'v99');
        final r1After =
            await _get(client, Uri.parse('${s1.record.uri}/patients/55'));
        expect(r1After.status, 200);
        expect(r1After.headers['x-quds-cache-version'], 'v99');

        // 5. Terminate Server #1 by PORT over IPC -> Server #2 stays alive!
        final stopped1 = await registry.stopByPort(s1.record.port);
        expect(stopped1?.pid, s1.record.pid);

        final afterStop1 = await registry.listLiveServers();
        expect(afterStop1, hasLength(1));
        expect(afterStop1.first.record.pid, s2.record.pid);

        // Server #2 is completely unaffected!
        final r2StillUp =
            await _get(client, Uri.parse('${s2.record.uri}/triage'));
        expect(r2StillUp.status, 200);

        // 6. Terminate Server #2 by PID over IPC -> registry is now empty!
        final stopped2 = await registry.stopByPid(s2.record.pid);
        expect(stopped2?.port, s2.record.port);

        final afterStop2 = await registry.listLiveServers();
        expect(afterStop2, isEmpty);
      } finally {
        await registry.stopAll();
        client.close(force: true);
        if (regDir.existsSync()) regDir.deleteSync(recursive: true);
      }
    });

    test(
        'qweb serve auto-restarts same project on same port, falls back to free port for conflicts, and exits 1 (not 255) on explicit occupied port',
        () async {
      final regDir =
          Directory.systemTemp.createTempSync('quds_port_conflict_reg_');
      final projA =
          Directory.systemTemp.createTempSync('quds_port_conflict_a_');
      final projB =
          Directory.systemTemp.createTempSync('quds_port_conflict_b_');
      final registry = QudsWebServerRegistry(registryDir: regDir.path);
      final basePort = await QudsWebServerRegistry.findFreePort(
        '127.0.0.1',
        18700,
        maxAttempts: 200,
      );
      expect(basePort, isNotNull);
      final targetPort = basePort!;

      File('${projA.path}/quds_web.yaml').writeAsStringSync('''
host: 127.0.0.1
port: $targetPort
''');
      File('${projA.path}/app/index.quds')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "app": "A"
''');

      File('${projB.path}/quds_web.yaml').writeAsStringSync('''
host: 127.0.0.1
port: $targetPort
''');
      File('${projB.path}/app/index.quds')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "app": "B"
''');

      Future<ProcessResult> runQweb(List<String> args) {
        return Process.run(
          Platform.resolvedExecutable,
          ['bin/qweb.dart', ...args],
          environment: {
            ...Platform.environment,
            'QUDS_WEB_REGISTRY_DIR': regDir.path,
          },
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
      }

      try {
        // 1. Start project A on targetPort
        final firstStart = await runQweb(['serve', projA.path]);
        expect(
          firstStart.exitCode,
          0,
          reason: '${firstStart.stdout}\n${firstStart.stderr}',
        );
        final firstLive = await registry.findLiveServerByPort(targetPort);
        expect(firstLive, isNotNull);
        final firstPid = firstLive!.record.pid;

        // 2. Running `qweb serve` again on project A cleanly restarts it on the same port!
        final restartRes = await runQweb(['serve', projA.path]);
        expect(
          restartRes.exitCode,
          0,
          reason: '${restartRes.stdout}\n${restartRes.stderr}',
        );
        expect(
          '${restartRes.stdout}',
          contains('Restarting existing Quds Web server'),
        );
        final restartedLive = await registry.findLiveServerByPort(targetPort);
        expect(restartedLive, isNotNull);
        expect(restartedLive!.record.pid, isNot(equals(firstPid)));

        // 3. Explicit `--port targetPort` on DIFFERENT project B fails cleanly with exitCode 1 (never 255!)
        final explicitConflict = await runQweb([
          'serve',
          projB.path,
          '--port',
          '$targetPort',
        ]);
        expect(explicitConflict.exitCode, 1);
        expect('${explicitConflict.stderr}', contains('already in use'));
        expect('${explicitConflict.stderr}',
            isNot(contains('Unhandled exception')));

        // 4. Implicit default port on DIFFERENT project B automatically picks a free port!
        final fallbackRes = await runQweb(['serve', projB.path]);
        expect(
          fallbackRes.exitCode,
          0,
          reason: '${fallbackRes.stdout}\n${fallbackRes.stderr}',
        );
        expect('${fallbackRes.stdout}', contains('using free port'));
        final allLive = await registry.listLiveServers();
        expect(allLive, hasLength(2));
      } finally {
        await registry.stopAll();
        if (regDir.existsSync()) regDir.deleteSync(recursive: true);
        if (projA.existsSync()) projA.deleteSync(recursive: true);
        if (projB.existsSync()) projB.deleteSync(recursive: true);
      }
    }, timeout: const Timeout(Duration(seconds: 90)));
  });
}
