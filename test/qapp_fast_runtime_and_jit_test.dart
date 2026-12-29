import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds/src/interpreter/fn_bytecode_vm.dart';
import 'package:test/test.dart';

void main() {
  group('Generic Fast Runtime & Register Bytecode JIT', () {
    test(
      'QudsFnBytecodeVm compiles callNamed, IfCaseStatement, and ForStatement with auditLog active',
      () async {
        final audit = QudsCapabilityAuditLog();
        final session = QudsSession(
          policy: QudsExecutionPolicy.scientific().copyWith(
            allowedLibraries: {'quds:ui'},
            auditLog: audit,
          ),
        );
        const src = '''
use quds:ui as ui

asInt(v: dynamic, fallback: int = 0) -> int:
  if v is int:
    return v
  if v is num:
    return v.round()
  return fallback

buildGrid(items: List) -> List:
  var out = []
  var total = 0
  for item in items:
    if item == 0:
      continue
    val = asInt(item, 1)
    total = total + val
    out.add(ui.drawRect(x: total, y: 2, w: 4, h: 4, fill: "#FFFFFF"))
  return [out.length, total]
''';
        final boot = await session.run(src, file: 'jit_test.quds');
        expect(boot.succeeded, isTrue, reason: '${boot.error}');

        final asIntFn = session.getVariable('asInt');
        final gridFn = session.getVariable('buildGrid');
        expect(asIntFn, isA<QudsUserFunction>());
        expect(gridFn, isA<QudsUserFunction>());
        expect(
          QudsFnBytecodeCompiler.getOrCompile(asIntFn as QudsUserFunction),
          isNotNull,
        );
        expect(
          QudsFnBytecodeCompiler.getOrCompile(gridFn as QudsUserFunction),
          isNotNull,
        );

        final res = await session.run(
          'buildGrid([1, 0, 2.6, "bad", 4])',
          file: 'jit_call.quds',
        );
        expect(res.succeeded, isTrue, reason: '${res.error}');
        final list = res.value as List;
        expect(list[0], 4);
        expect(list[1], 1 + 3 + 1 + 4);
        await session.dispose();
      },
    );

    test(
      'QappIsolatedRunner dispatchActionFast, render(mergeOnly: true), fetchState, and checkpoint sync',
      () async {
        final ws = QudsWorkspace(
          name: 'fast_runner_test',
          files: {
            'main.quds': '''
use quds:ui as ui

render(st: Map) -> Map:
  c = st["count"] ?? 0
  w = st["_width"] ?? 0
  return ui.text("c={c},w={w}")

onAction(act: String, st: Map, payload: Map) -> Map:
  if act == "inc":
    st["count"] = (st["count"] ?? 0) + (payload["delta"] ?? 1)
  if act == "pop_now":
    st["_pop"] = true
  return st
''',
          },
        );
        final tmp = Directory.systemTemp.createTempSync('quds_fast_runner_');
        final runner = await QappIsolatedRunner.spawn(
          workspace: ws,
          workDirPath: tmp.path,
          instanceId: 'fast_runner_test',
          instanceName: 'Fast Runner Test',
        );
        try {
          final r0 = await runner.render({'count': 1, '_width': 360});
          expect(r0.ok, isTrue, reason: '${r0.error}');
          expect(r0.uiTree?['text'], 'c=1,w=360');

          final r1 = await runner.dispatchActionFast('inc', {'delta': 5});
          expect(r1.ok, isTrue, reason: '${r1.error}');
          expect(r1.uiTree?['text'], 'c=6,w=360');
          expect(r1.extra['wantPop'], isFalse);

          // Viewport mergeOnly must preserve live workerState["count"] == 6
          final r2 = await runner.render({'_width': 412}, mergeOnly: true);
          expect(r2.ok, isTrue, reason: '${r2.error}');
          expect(r2.uiTree?['text'], 'c=6,w=412');

          final synced = await runner.fetchState();
          expect(synced['count'], 6);
          expect(synced['_width'], 412);

          // Save checkpoint at count=6, mutate to count=10, restore back to 6
          final ckSave = await runner.saveCheckpoint(synced, label: 't1');
          expect(ckSave.ok, isTrue, reason: '${ckSave.error}');
          final r3 = await runner.dispatchActionFast('inc', {'delta': 4});
          expect(r3.uiTree?['text'], 'c=10,w=412');
          final ckRest = await runner.restoreCheckpoint();
          expect(ckRest.ok, isTrue, reason: '${ckRest.error}');
          expect(ckRest.uiTree?['text'], 'c=6,w=412');

          // Subsequent dispatchActionFast must build on restored state (6 + 2 = 8)
          final r4 = await runner.dispatchActionFast('inc', {'delta': 2});
          expect(r4.ok, isTrue, reason: '${r4.error}');
          expect(r4.uiTree?['text'], 'c=8,w=412');

          final rPop = await runner.dispatchActionFast('pop_now', const {});
          expect(rPop.ok, isTrue, reason: '${rPop.error}');
          expect(rPop.extra['wantPop'], isTrue);
        } finally {
          await runner.terminate();
          if (tmp.existsSync()) tmp.deleteSync(recursive: true);
        }
      },
    );
  });
}
