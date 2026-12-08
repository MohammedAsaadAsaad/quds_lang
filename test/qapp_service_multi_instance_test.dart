import 'dart:async';
import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  group('Quds .qapp Background Services, Multi-Instance & Host Permissions',
      () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('quds_svc_test_');
    });

    tearDown(() async {
      await QappServiceRegistry.stopAll();
      await QappProcessRegistry.terminateAll(reason: 'test_teardown');
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test(
        'Manifest v1.3 encodes/decodes service & hybrid modes and headless service packages',
        () {
      final manifest = QudsAppManifest(
        id: 'org.quds.headless_daemon',
        name: 'Headless Daemon',
        version: '1.0.0',
        mode: QudsAppMode.service,
        serviceEntry: 'service.quds',
        autoStart: true,
        showInLauncher: false,
        multiInstance: true,
        restartPolicy: QudsRestartPolicy.always,
        defaultEnv: const {'INTERVAL_SEC': '5', 'REGION': 'ps-01'},
        tags: const ['service', 'daemon'],
      );

      final bytes = QappCodec.encode(
        QappPackage.build(
          manifest: manifest,
          files: const {
            'service.quds': 'onServiceStart(ctx: Map) -> Map:\n  return ctx\n',
          },
        ),
      );
      final decoded = QappCodec.decode(bytes);
      final m = decoded.package.manifest;

      expect(m.mode, QudsAppMode.service);
      expect(m.hasBackgroundService, isTrue);
      expect(m.hasForegroundUi, isFalse);
      expect(m.effectiveServiceEntry, 'service.quds');
      expect(m.autoStart, isTrue);
      expect(m.showInLauncher, isFalse);
      expect(m.multiInstance, isTrue);
      expect(m.restartPolicy, QudsRestartPolicy.always);
      expect(m.defaultEnv['REGION'], 'ps-01');
      expect(m.tags, contains('daemon'));
    });

    test(
        'Docker-style multi-instance runs two isolated copies of the same image in parallel',
        () async {
      final ws = QudsWorkspace(
        name: 'multi_img',
        entryPoint: 'main.quds',
        files: const {
          'main.quds': '''
use quds:runtime as runtime
use quds:storage as storage

render(data: Map) -> Map:
  saved = storage.get("note", "none")
  out = Map()
  out["id"] = runtime.instanceId()
  out["name"] = runtime.instanceName()
  out["port"] = runtime.env("PORT", "0")
  out["saved"] = saved
  return out

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "save":
    storage.set("note", payload["val"])
  return data
''',
        },
      );

      final dirA = Directory('${tempRoot.path}/inst_a')..createSync();
      final dirB = Directory('${tempRoot.path}/inst_b')..createSync();

      final runnerA = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: dirA.path,
        instanceId: 'multi_img#alpha',
        instanceName: 'Worker Alpha',
        env: const {'PORT': '8081'},
      );
      final runnerB = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: dirB.path,
        instanceId: 'multi_img#beta',
        instanceName: 'Worker Beta',
        env: const {'PORT': '8082'},
      );

      final actA =
          await runnerA.dispatchAction('save', {}, {'val': 'alpha_secret'});
      final actB =
          await runnerB.dispatchAction('save', {}, {'val': 'beta_secret'});

      expect(actA.ok, isTrue, reason: actA.error);
      expect(actB.ok, isTrue, reason: actB.error);
      expect(actA.uiTree?['id'], 'multi_img#alpha');
      expect(actA.uiTree?['name'], 'Worker Alpha');
      expect(actA.uiTree?['port'], '8081');
      expect(actA.uiTree?['saved'], 'alpha_secret');

      expect(actB.uiTree?['id'], 'multi_img#beta');
      expect(actB.uiTree?['name'], 'Worker Beta');
      expect(actB.uiTree?['port'], '8082');
      expect(actB.uiTree?['saved'], 'beta_secret');

      // Re-render A to prove B did not overwrite A's storage
      final checkA = await runnerA.render({});
      expect(checkA.uiTree?['saved'], 'alpha_secret');

      await runnerA.terminate();
      await runnerB.terminate();
    });

    test(
        'Hybrid package: background service ticks, serves IPC calls, and survives UI close',
        () async {
      final ws = QudsWorkspace(
        name: 'hybrid_worker',
        entryPoint: 'main.quds',
        files: const {
          'service.quds': '''
use quds:runtime as runtime
use quds:storage as storage

var jobs = []

onServiceStart(ctx: Map) -> Map:
  storage.set("started_by", runtime.instanceName())
  return ctx

onServiceTick(ctx: Map) -> Map:
  return ctx

onServiceCommand(cmd: String, payload: Map, ctx: Map) -> Map:
  out = Map()
  if cmd == "add_job":
    jobs.add(payload["name"])
    out["count"] = jobs.length
    out["last"] = payload["name"]
    return out
  if cmd == "status":
    out["worker"] = runtime.env("WORKER_NAME", "default")
    out["ticks"] = ctx["_tick"]
    out["count"] = jobs.length
    out["startedBy"] = storage.get("started_by", "")
    return out
  out["error"] = "unknown"
  return out
''',
          'main.quds': '''
use quds:runtime as runtime

render(data: Map) -> Map:
  out = Map()
  out["svcRunning"] = runtime.serviceRunning()
  out["status"] = data["status"]
  return out

onAction(action: String, data: Map, payload: Map) async -> Map:
  next = Map()
  for k in data.keys:
    next[k] = data[k]
  if action == "add":
    p = Map()
    p["name"] = payload["name"]
    res = await runtime.serviceCall("add_job", p)
    next["lastAdd"] = res
  if action == "refresh":
    res = await runtime.serviceCall("status", Map())
    next["status"] = res
  return next
''',
        },
      );

      final workDir = Directory('${tempRoot.path}/hybrid_1')..createSync();
      final svc = await QappServiceRunner.start(
        workspace: ws,
        packageId: 'hybrid_worker',
        instanceId: 'hybrid_worker#1',
        instanceName: 'Daemon One',
        serviceEntry: 'service.quds',
        workDirPath: workDir.path,
        env: const {'WORKER_NAME': 'Node-1'},
        tickInterval: const Duration(milliseconds: 120),
      );

      expect(QappServiceRegistry.isRunning('hybrid_worker#1'), isTrue);

      final ui = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: workDir.path,
        instanceId: 'hybrid_worker#1',
        instanceName: 'Daemon One',
        env: const {'WORKER_NAME': 'Node-1'},
      );

      final initialRender = await ui.render({});
      expect(initialRender.ok, isTrue, reason: initialRender.error);
      expect(initialRender.uiTree?['svcRunning'], isTrue);

      final addRes = await ui.dispatchAction('add', {}, {'name': 'backup_db'});
      expect(addRes.ok, isTrue, reason: addRes.error);
      final addPayload = addRes.state?['lastAdd'] as Map?;
      expect(addPayload?['ok'], isTrue);
      expect((addPayload?['data'] as Map?)?['count'], 1);

      // Wait for at least one tick
      await Future<void>.delayed(const Duration(milliseconds: 280));
      final refreshRes = await ui.dispatchAction('refresh', {}, {});
      expect(refreshRes.ok, isTrue, reason: refreshRes.error);
      final statusResp = refreshRes.state?['status'] as Map?;
      final statusData = statusResp?['data'] as Map?;
      expect(statusData?['worker'], 'Node-1');
      expect(statusData?['startedBy'], 'Daemon One');
      expect(statusData?['count'], 1);
      expect((statusData?['ticks'] as num) >= 1, isTrue);

      // Closing foreground UI MUST NOT stop the background service!
      await ui.terminate();
      expect(svc.isAlive, isTrue);
      expect(QappServiceRegistry.isRunning('hybrid_worker#1'), isTrue);

      final ticksBefore = svc.tickCount;
      await Future<void>.delayed(const Duration(milliseconds: 260));
      expect(svc.tickCount, greaterThan(ticksBefore));

      await svc.stop();
      expect(QappServiceRegistry.isRunning('hybrid_worker#1'), isFalse);
    });

    test(
        'Host-trusted permissions: .qapp cannot self-grant and receives live host updates',
        () async {
      final ws = QudsWorkspace(
        name: 'perm_demo',
        entryPoint: 'main.quds',
        files: const {
          'main.quds': '''
use quds:runtime as runtime

render(data: Map) -> Map:
  out = Map()
  out["hasAutostart"] = runtime.hasPermission("autostart")
  out["hasBackground"] = runtime.hasPermission("background")
  out["hasStorage"] = runtime.hasPermission("storage")
  return out

onAction(action: String, data: Map, payload: Map) -> Map:
  next = Map()
  if action == "ask_autostart":
    granted = runtime.requestPermission("autostart", "Needed to run scheduled sync on boot")
    next["grantedImmediately"] = granted
  return next
''',
        },
      );

      final workDir = Directory('${tempRoot.path}/perm_1')..createSync();
      final requestedEvents = <QappPermissionRequestEvent>[];

      final runner = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: workDir.path,
        instanceId: 'perm_demo',
        deniedCapabilities: const {'background', 'autostart'},
      );
      final sub = runner.permissionRequests.listen(requestedEvents.add);

      final r1 = await runner.render({});
      expect(r1.ok, isTrue, reason: r1.error);
      expect(r1.uiTree?['hasAutostart'], isFalse);
      expect(r1.uiTree?['hasBackground'], isFalse);
      expect(r1.uiTree?['hasStorage'], isTrue);

      // App requests autostart permission — MUST return false (never self-grant)
      final reqRes = await runner.dispatchAction('ask_autostart', {}, {});
      expect(reqRes.ok, isTrue, reason: reqRes.error);
      expect(reqRes.state?['grantedImmediately'], isFalse);
      expect(reqRes.uiTree?['hasAutostart'], isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(requestedEvents, hasLength(1));
      expect(requestedEvents.first.packageId, 'perm_demo');
      expect(requestedEvents.first.capability, 'autostart');
      expect(requestedEvents.first.reason, contains('scheduled sync'));

      // Now trusted Host approves "autostart"
      runner.updateDeniedCapabilities(const {'background'});
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final r2 = await runner.render({});
      expect(r2.ok, isTrue, reason: r2.error);
      expect(r2.uiTree?['hasAutostart'], isTrue);
      expect(r2.uiTree?['hasBackground'], isFalse);

      await sub.cancel();
      await runner.terminate();
    });
  });
}
