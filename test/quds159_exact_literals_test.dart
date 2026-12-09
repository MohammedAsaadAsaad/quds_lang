import 'dart:io';

import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

String get _qudsBin => '${Directory.current.path}/bin/quds.dart';

void main() {
  test('quds test passes QUDS-159 radix and dec literal conformance suite',
      () async {
    final result = await Process.run(
      Platform.resolvedExecutable,
      [_qudsBin, 'test', 'test/quds159_exact_literals.quds'],
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final out = result.stdout.toString();
    expect(
      out,
      contains(
          'ok radix literals support base 2, 3, 5, 16, 36 with separators, negatives, and methods'),
    );
    expect(
      out,
      contains(
          'ok dec literals provide exact base-10 arithmetic without binary float drift'),
    );
    expect(
      out,
      contains(
          'ok unit literals starting with r (3rad, 16rad) remain unaffected'),
    );
  }, timeout: const Timeout.factor(4));

  test(
      'compile-time errors reject invalid digits, bases, dots, and base mixing',
      () {
    final badDigit2 = diagnose('main():\n  x = 2r11003\n  print x\n');
    expect(badDigit2, isNotEmpty);
    expect(badDigit2.first.message,
        contains("Invalid digit '3' in base-2 radix literal (allowed: 0..1)"));

    final badDigit5 = diagnose('main():\n  x = 5r12.5\n  print x\n');
    expect(badDigit5, isNotEmpty);
    expect(badDigit5.first.message,
        contains("Invalid digit '5' in base-5 radix literal (allowed: 0..4)"));

    final badBaseLow = diagnose('main():\n  x = 1r0\n  print x\n');
    expect(badBaseLow, isNotEmpty);
    expect(badBaseLow.first.message,
        contains('Radix literal base must be from 2 through 36'));

    final badBaseHigh = diagnose('main():\n  x = 37r1\n  print x\n');
    expect(badBaseHigh, isNotEmpty);
    expect(badBaseHigh.first.message,
        contains('Radix literal base must be from 2 through 36'));

    final badDots = diagnose('main():\n  x = 5r1.2.3\n  print x\n');
    expect(badDots, isNotEmpty);
    expect(badDots.first.message, contains('multiple decimal points'));

    final badDec = diagnose('main():\n  x = dec"abc"\n  print x\n');
    expect(badDec, isNotEmpty);
    expect(badDec.first.message, contains("Invalid digit 'a'"));

    final mismatch = diagnose('main():\n  x = 5r12.34 + 3r0.1\n  print x\n');
    expect(mismatch, isNotEmpty);
    expect(mismatch.first.message,
        contains("Cannot apply '+' to base-5 and base-3 radix numbers"));
  });

  test(
      'formatter, highlighter, live analyzer, and Dart preview support QUDS-159',
      () {
    const validSrc = '''
main():
  a = 5r12.34
  b = -2r1010_0101.11
  price = dec"19.99"
  print (a + 5r3.21).toNotation()
  print b
  print price
''';
    final formatted = formatQuds(validSrc);
    expect(formatted, contains('a = 5r12.34'));
    expect(formatted, contains('b = -2r1010_0101.11'));
    expect(formatted, contains('price = dec"19.99"'));
    expect(formatQuds(formatted), formatted);

    final spans =
        highlightQudsSource('a = 5r12.34\nbad = 2r11003\np = dec"19.99"\n');
    final goodRadix = spans.firstWhere((s) => s.text == '5r12.34');
    final badRadix = spans.firstWhere((s) => s.text == '2r11003');
    final goodDec = spans.firstWhere((s) => s.text == 'dec"19.99"');
    expect(goodRadix.category, QudsTokenCategory.number);
    expect(badRadix.category, QudsTokenCategory.error);
    expect(goodDec.category, QudsTokenCategory.number);

    final live = QudsEditorEngine()
        .analyze('main():\n  x = 2r11003\n  y = dec"oops"\n')
        .diagnostics;
    expect(
        live.any(
            (d) => d.code == 'E006' && d.message.contains("Invalid digit '3'")),
        isTrue);
    expect(
        live.any(
            (d) => d.code == 'E006' && d.message.contains("Invalid digit 'o'")),
        isTrue);

    final preview = previewQudsAsDart(validSrc).dartCode;
    expect(preview,
        contains('RadixNumber(digits: BigInt.from(194), scale: 2, base: 5)'));
    expect(preview, contains('Decimal(digits: BigInt.from(1999), scale: 2)'));
  });

  test(
      'QUDS-159 passes Dart VM, fatal-infos analyze, Node.js JS, and Interpreter parity',
      () async {
    final sandbox = Directory.systemTemp.createTempSync('quds159-exact-');
    addTearDown(() => sandbox.deleteSync(recursive: true));
    const source = '''
main():
  sum5 = 5r12.34 + 5r3.21
  neg = -5r12.34
  bin = 2r1010_0101.11
  total = dec"0.1" + dec"0.2"
  print "{sum5.toNotation()}|{neg.toNotation()}|{bin.toDecimal(places: 2)}|{total}"
''';
    final compiled = compile(source, file: '${sandbox.path}/app.quds');
    writeSdkBundles(sandbox.path, compiled);
    final emitted = File('${sandbox.path}/app.dart')
      ..writeAsStringSync(compiled.dart);

    final analyze = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', '--fatal-infos', emitted.path],
    );
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');

    final vm = await Process.run(
      Platform.resolvedExecutable,
      ['run', emitted.path],
    );
    expect(vm.exitCode, 0, reason: '${vm.stdout}\n${vm.stderr}');
    expect(vm.stdout, '21.10_5|-12.34_5|165.75|0.3\n');

    final jsPath = '${sandbox.path}/app.js';
    final jsBuild = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', emitted.path, '-o', jsPath],
    );
    expect(jsBuild.exitCode, 0, reason: '${jsBuild.stdout}\n${jsBuild.stderr}');
    final jsRun = await Process.run('node', [jsPath]);
    expect(jsRun.exitCode, 0, reason: '${jsRun.stdout}\n${jsRun.stderr}');
    expect(jsRun.stdout, vm.stdout);

    final session = QudsSession();
    final interp = await session.run('$source\nmain()\n');
    expect(interp.succeeded, isTrue, reason: '${interp.error}');
    expect(interp.printedLines, ['21.10_5|-12.34_5|165.75|0.3']);
  }, timeout: const Timeout.factor(4));
}
