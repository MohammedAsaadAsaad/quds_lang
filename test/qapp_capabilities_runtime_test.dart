import 'dart:convert';
import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  group('Unified Quds Runtime 28-Capability Platform & Host Bridge', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('quds_cap_test_');
      QappHostCapabilityBridge.setSharedVolumesRoot(
          '${tempRoot.path}/shared_vols');
    });

    tearDown(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'test_teardown');
      await QappHostCapabilityBridge.releaseAllResources();
      QappHostCapabilityBridge.setSharedVolumesRoot(null);
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test(
        'Catalog exposes all 28 capabilities with OS platform matrix and strict opt-in defaults',
        () {
      expect(QudsCapabilityCatalog.all.length, 28);
      expect(QudsCapabilityCatalog.isDefaultAllowed('storage'), isTrue);
      expect(QudsCapabilityCatalog.isDefaultAllowed('workdir'), isTrue);
      expect(QudsCapabilityCatalog.isDefaultAllowed('network'), isTrue);
      expect(QudsCapabilityCatalog.isDefaultAllowed('clipboard.write'), isTrue);

      // All sensitive / system / hosting / hardware capabilities MUST be opt-in (denied by default)
      for (final cap in const [
        'background',
        'autostart',
        'notifications',
        'alarms',
        'wakelock',
        'clipboard.read',
        'server.local',
        'server.lan',
        'keystore',
        'biometrics',
        'volumes.shared',
        'camera',
        'microphone',
        'location.foreground',
        'location.background',
        'bluetooth',
        'ipc.connect',
        'process.exec',
      ]) {
        expect(QudsCapabilityCatalog.isDefaultAllowed(cap), isFalse,
            reason: cap);
      }

      // Platform filtering
      expect(
          QudsCapabilityCatalog.isSupportedOn('process.exec', 'linux'), isTrue);
      expect(QudsCapabilityCatalog.isSupportedOn('process.exec', 'android'),
          isFalse);
      expect(
          QudsCapabilityCatalog.isSupportedOn('location.background', 'android'),
          isTrue);
      expect(
          QudsCapabilityCatalog.isSupportedOn('location.background', 'windows'),
          isFalse);

      // RuntimeInfo platform filtering drops unsupported capabilities cleanly
      final androidRt = QudsRuntimeInfo.currentPlayer.withPlatform('android');
      expect(androidRt.capabilities.containsKey('notifications'), isTrue);
      expect(androidRt.capabilities.containsKey('server.local'), isTrue);
      expect(androidRt.capabilities.containsKey('process.exec'), isFalse);
    });

    test(
        'Host strictly denies ungranted capabilities, then live-grants local HTTP server, encrypted keystore, notifications & clipboard',
        () async {
      final ws = QudsWorkspace(
        name: 'cap_all_in_one',
        entryPoint: 'main.quds',
        files: const {
          'main.quds': '''
use quds:runtime as runtime

render(data: Map) -> Map:
  out = Map()
  out["platform"] = runtime.platform()
  out["availCount"] = runtime.availableCapabilities().length
  out["hasServer"] = runtime.hasPermission("server.local")
  out["hasKeystore"] = runtime.hasPermission("keystore")
  out["last"] = data["last"]
  return out

onAction(action: String, data: Map, payload: Map) async -> Map:
  next = Map()
  if action == "start_srv":
    routes = Map()
    routes["/hello"] = "HELLO_FROM_QUDS_QAPP"
    next["last"] = await runtime.httpServerStart(0, routes, false)
  if action == "stop_srv":
    next["last"] = await runtime.httpServerStop(0)
  if action == "save_secret":
    next["last"] = await runtime.secretSet("api_token", "sk_live_998877")
  if action == "read_secret":
    next["last"] = await runtime.secretGet("api_token")
  if action == "notify":
    next["last"] = await runtime.notify("Quds Alert", "Backup finished")
  if action == "clip_rw":
    await runtime.clipboardWrite("QUDS_CLIP_123")
    next["last"] = await runtime.clipboardRead()
  return next
''',
        },
      );

      final workDir = Directory('${tempRoot.path}/cap_app')..createSync();
      final runner = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: workDir.path,
        instanceId: 'cap_all_in_one',
        deniedCapabilities: const {
          'server.local',
          'keystore',
          'notifications',
          'clipboard.read',
        },
      );

      // 1. Denied by Host initially!
      final deniedSrv = await runner.dispatchAction('start_srv', {}, {});
      expect(deniedSrv.ok, isTrue);
      expect((deniedSrv.state?['last'] as Map?)?['ok'], isFalse);
      expect((deniedSrv.state?['last'] as Map?)?['denied'], isTrue);

      final deniedSecret = await runner.dispatchAction('save_secret', {}, {});
      expect((deniedSecret.state?['last'] as Map?)?['denied'], isTrue);

      // 2. Trusted Host grants server.local, keystore, notifications, clipboard.read
      runner.updateDeniedCapabilities(const {});
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // Real local HTTP server binds & serves live HTTP response!
      final srvRes = await runner.dispatchAction('start_srv', {}, {});
      final srvData = srvRes.state?['last'] as Map?;
      expect(srvData?['ok'], isTrue, reason: '$srvData');
      final port = srvData?['port'] as int;
      expect(port, greaterThan(0));

      final client = HttpClient();
      final req = await client.get('127.0.0.1', port, '/hello');
      final resp = await req.close();
      final body = await utf8.decodeStream(resp);
      client.close(force: true);
      expect(resp.statusCode, 200);
      expect(body, 'HELLO_FROM_QUDS_QAPP');

      // Real encrypted keystore stores ciphertext (NOT plaintext!) on disk
      final setSec = await runner.dispatchAction('save_secret', {}, {});
      expect((setSec.state?['last'] as Map?)?['ok'], isTrue);
      final encFile = File('${workDir.path}/.quds_keystore.enc');
      expect(encFile.existsSync(), isTrue);
      expect(encFile.readAsStringSync().contains('sk_live_998877'), isFalse);

      final getSec = await runner.dispatchAction('read_secret', {}, {});
      expect((getSec.state?['last'] as Map?)?['value'], 'sk_live_998877');

      // Notifications & Clipboard
      final notRes = await runner.dispatchAction('notify', {}, {});
      expect((notRes.state?['last'] as Map?)?['ok'], isTrue);
      final clipRes = await runner.dispatchAction('clip_rw', {}, {});
      expect((clipRes.state?['last'] as Map?)?['text'], 'QUDS_CLIP_123');

      await runner.terminate();
      // Server MUST auto-close on terminate!
      expect(QappHostCapabilityBridge.activeServers(), isEmpty);
    });

    test(
        'Shared Volumes (volumes.shared) & Cross-Package Service IPC (ipc.connect) bridge two separate packages',
        () async {
      final svcWs = QudsWorkspace(
        name: 'provider_svc',
        entryPoint: 'main.quds',
        files: const {
          'service.quds': '''
use quds:runtime as runtime

onServiceStart(ctx: Map) async -> Map:
  await runtime.volumeWrite("team_shared", "hello.txt", "FROM_PROVIDER")
  return ctx

onServiceCommand(cmd: String, payload: Map, ctx: Map) -> Map:
  out = Map()
  if cmd == "ping":
    out["pong"] = "hello_{payload["who"]}"
    return out
  return out
''',
        },
      );

      final consumerWs = QudsWorkspace(
        name: 'consumer_app',
        entryPoint: 'main.quds',
        files: const {
          'main.quds': '''
use quds:runtime as runtime

render(data: Map) -> Map:
  return data

onAction(action: String, data: Map, payload: Map) async -> Map:
  next = Map()
  if action == "read_vol":
    next["vol"] = await runtime.volumeRead("team_shared", "hello.txt")
  if action == "call_peer":
    args = Map()
    args["who"] = "consumer"
    next["ipc"] = await runtime.serviceCallTarget("provider_svc", "ping", args)
  return next
''',
        },
      );

      final dirProv = Directory('${tempRoot.path}/prov')..createSync();
      final dirCons = Directory('${tempRoot.path}/cons')..createSync();

      final svc = await QappServiceRunner.start(
        workspace: svcWs,
        packageId: 'provider_svc',
        instanceId: 'provider_svc',
        serviceEntry: 'service.quds',
        workDirPath: dirProv.path,
        deniedCapabilities: const {},
      );

      final consumer = await QappIsolatedRunner.spawn(
        workspace: consumerWs,
        workDirPath: dirCons.path,
        instanceId: 'consumer_app',
        deniedCapabilities: const {},
      );

      final volRes = await consumer.dispatchAction('read_vol', {}, {});
      expect((volRes.state?['vol'] as Map?)?['content'], 'FROM_PROVIDER');

      final ipcRes = await consumer.dispatchAction('call_peer', {}, {});
      final ipcMap = ipcRes.state?['ipc'] as Map?;
      expect(ipcMap?['ok'], isTrue, reason: '$ipcMap');
      expect((ipcMap?['data'] as Map?)?['pong'], 'hello_consumer');

      await consumer.terminate();
      await svc.stop();
    });
  });
}
