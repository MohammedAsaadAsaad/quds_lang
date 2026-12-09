import 'dart:io';

import 'package:quds/src/sdk.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('embedded quds:isolate matches lib/sdk/isolate.quds', () {
    final disk = File('lib/sdk/isolate.quds').readAsStringSync().trimRight();
    expect(embeddedSdk['isolate']?.trimRight(), disk);
  });

  test('quds test passes primary quds:isolate suite', () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/isolate_sdk.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(
      out,
      contains(
          'ok IsolateWorker handles repeated requests, value classes, trySend, and using disposal'),
    );
    expect(
      out,
      contains(
          'ok IsolatePool distributes work across multiple workers with mapAll and mapAllSettled'),
    );
    expect(
      out,
      contains(
          'ok packBytes and unpackBytes transfer binary buffers via TransferableTypedData'),
    );
  }, timeout: const Timeout.factor(4));

  test('quds:isolate passes strict analyze and VM execution', () async {
    final sandbox = Directory.systemTemp.createTempSync('quds-isolate-sdk-');
    addTearDown(() => sandbox.deleteSync(recursive: true));
    final entry = File('${sandbox.path}/app.quds')..writeAsStringSync('''
use quds:isolate

triple(n: int) -> int = n * 3

main() async:
  using pool = await IsolatePool.create<int, int>(2, triple):
    res = await pool.mapAll([1, 2, 3, 4])
    print res.join(",")
''');

    final analyze = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'analyze', '--fatal-infos', entry.path],
      workingDirectory: sandbox.path,
    );
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');

    final run = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'run', entry.path],
      workingDirectory: sandbox.path,
    );
    expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
    expect(run.stdout, '3,6,9,12\n');
  }, timeout: const Timeout.factor(4));
}
