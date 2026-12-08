import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/complete.dart';
import 'package:test/test.dart';

void main() {
  group('Extended loop context (\$.isLast, \$.prev, \$.next)', () {
    test('quds test passes test/quds142_loop_context_extended.quds', () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds142_loop_context_extended.quds'
        ],
      );
      expect(result.exitCode, 0,
          reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
      expect(result.stdout.toString(), contains('ok for-in isLast prev next'));
      expect(result.stdout.toString(),
          contains('ok iterable evaluated exactly once with snapshot'));
    });

    test('interpreter and compiled Dart agree on all loop context forms',
        () async {
      const source = '''
main():
  var out = ""
  for x in [10, 20, 30]:
    out += "{\$.prev ?? 0}-{x}-{\$.next ?? 0}"
    if not \$.isLast:
      out += " | "
  print out

  var rep = ""
  repeat 3:
    rep += "{\$.iteration}{if \$.isLast: '!' else: ','}"
  print rep

  tagged = [for n in [1, 2, 3]: "{\$.prev ?? 0}:{n}:{\$.isLast}"]
  print tagged

  m = map:
    for w in ["x", "y"]:
      w: "{\$.prev ?? '-'}|{\$.next ?? '-'}|{\$.isLast}"
  print "{m['x']} / {m['y']}"
''';
      final compiled = compile(source, file: 'loop_ctx_parity.quds');
      final dir = Directory.systemTemp.createTempSync('quds_loop_ctx_');
      try {
        final dartFile = File('${dir.path}/main.dart')
          ..writeAsStringSync(compiled.dart);
        final dartRun = Process.runSync(
            Platform.resolvedExecutable, ['run', dartFile.path]);
        expect(dartRun.exitCode, 0, reason: dartRun.stderr.toString());

        final session = QudsSession();
        final interp = await session.run('$source\nmain()\n');
        expect(interp.succeeded, isTrue, reason: '${interp.error}');
        expect(
          interp.printedLines.join('\n').trim(),
          dartRun.stdout.toString().trim(),
        );
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('rejects invalid usages with E300 diagnostics', () {
      expect(
        () => compile(
          'main():\n  var i = 0\n  while i < 2:\n    print \$.isLast\n    i += 1\n',
          file: 'bad_while.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('bounded loop'))),
      );
      expect(
        () => compile(
          'main():\n  repeat 3:\n    print \$.prev\n',
          file: 'bad_repeat.quds',
        ),
        throwsA(isA<CompilerException>()
            .having((e) => e.code, 'code', 'E300')
            .having((e) => e.message, 'message', contains('requires for-in'))),
      );
      expect(
        () => compile(
          'main():\n  for x in [1, 2]:\n    y: int = \$.prev\n    print y\n',
          file: 'bad_nullability.quds',
        ),
        throwsA(isA<CompilerException>()),
      );
    });

    test('LSP completions include isLast, prev, next for bounded for-in', () {
      const source = 'main():\n  for x in [1, 2]:\n    print \$.\n';
      final items = completeAt(
        source: source,
        line: 2,
        character: 12,
        file: 'comp.quds',
        compileSource: (s) {
          try {
            return compile(s, file: 'comp.quds');
          } on CompilerException {
            return null;
          }
        },
      );
      final labels = items.map((e) => e['label']).toSet();
      expect(
        labels,
        containsAll([
          'index',
          'iteration',
          'item',
          'isFirst',
          'isLast',
          'prev',
          'next'
        ]),
      );
    });
  });
}
