import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Daily Developer Code Intelligence (Features #1–#8)', () {
    test(
        '#1 Auto-Import Quick Fix (quds:* SDK & sibling workspace) and Organize Imports',
        () {
      final ws = QudsWorkspace(
        name: 'shop',
        entryPoint: 'main.quds',
        files: {
          'helpers.quds': '''
formatPrice(amount: double) -> String = "\${amount}"
''',
          'main.quds': '''
a = sqrt(16.0)
b = formatPrice(9.99)
print(a)
print(b)
''',
        },
      );
      final engine = QudsEditorEngine(workspace: ws);
      final src = ws.readFile('main.quds')!;
      final res = engine.analyze(src, file: 'main.quds');

      final sqrtErr = res.diagnostics.firstWhere(
        (d) => d.code == 'E200' && d.message.contains('sqrt'),
      );
      final sdkFix = sqrtErr.quickFixes.firstWhere(
        (f) => f.title.contains('quds:math'),
      );
      expect(
          sdkFix.edits.first.replacement, contains('use quds:math show sqrt'));

      final helperErr = res.diagnostics.firstWhere(
        (d) => d.code == 'E200' && d.message.contains('formatPrice'),
      );
      final wsFix = helperErr.quickFixes.firstWhere(
        (f) => f.title.contains('helpers.quds'),
      );
      expect(
        wsFix.edits.first.replacement,
        contains('use helpers show formatPrice'),
      );

      // Organize Imports: removes unused W002 + deduplicates + sorts by group
      const messy = '''
use helpers show formatPrice
use quds:text as text
use quds:math show sqrt
use quds:math show sqrt

x = sqrt(25.0)
y = formatPrice(x)
print(y)
''';
      final org = organizeQudsImports(messy, engine: engine, file: 'main.quds');
      expect(org.changed, isTrue);
      expect(org.removedCount, 2); // unused quds:text + duplicate quds:math
      expect(org.source, isNot(contains('quds:text')));
      expect(
        org.source.indexOf('use quds:math'),
        lessThan(org.source.indexOf('use helpers')),
      );
    });

    test(
        '#2 Live local class member checking (E213) and static type / async-await checking (E300)',
        () {
      final engine = QudsEditorEngine();
      const src = '''
class User:
  name: String
  age: int

u = User(name: "Ali", age: 30)
print(u.naem)

add(a: int, b: int) -> int = a + b
badArg = add("oops", 2)

wrongReturn() -> int:
  return "not an int"

syncNeedsAsync() -> void:
  x = await Future.value(1)
  print(x)
''';
      final res = engine.analyze(src);

      final e213 = res.diagnostics.where((d) => d.code == 'E213').toList();
      expect(e213, hasLength(1));
      expect(e213.first.message, contains('User'));
      expect(e213.first.message, contains('naem'));
      expect(e213.first.quickFixes.first.title, contains('.name'));

      final e300 = res.diagnostics.where((d) => d.code == 'E300').toList();
      expect(e300, hasLength(3));
      expect(
        e300.any((d) =>
            d.message.contains('cannot be passed to parameter `a: int`')),
        isTrue,
      );
      expect(
        e300.any((d) =>
            d.message.contains('does not match declared return type `int`')),
        isTrue,
      );
      final awaitErr = e300.firstWhere((d) => d.message.contains('`await`'));
      expect(awaitErr.quickFixes.first.title, contains('async'));
    });

    test(
        '#3 Live code-quality warnings W001 (unused local), W002 (unused import), W003 (unreachable), W004 (prefer immutable)',
        () {
      final engine = QudsEditorEngine();
      const src = '''
use quds:math as math

compute(x: int) -> int:
  unusedTemp = x * 2
  var fixedOffset = 10
  return x + fixedOffset
  print("dead code")
''';
      final res = engine.analyze(src, includeWarnings: true);
      final codes = res.diagnostics.map((d) => d.code).toSet();
      expect(codes, containsAll(['W001', 'W002', 'W003', 'W004']));
      // All 4 warnings provide working 1-click Quick Fixes
      for (final code in const ['W001', 'W002', 'W003', 'W004']) {
        final d = res.diagnostics.firstWhere((x) => x.code == code);
        expect(d.severity, QudsDiagnosticSeverity.warning);
        expect(d.quickFixes, isNotEmpty);
      }
    });

    test('#4 Workspace-wide Problems Report and Fix-All Safe Quick Fixes', () {
      final ws = QudsWorkspace(
        name: 'multi',
        entryPoint: 'main.quds',
        files: {
          'main.quds': '''
use quds:text as txt
var score = 10
print(scroe)
''',
          'utils.quds': '''
calc(n: int) -> int:
  unused = n + 1
  return n * 2
''',
        },
      );
      final engine = QudsEditorEngine(workspace: ws);
      final report =
          analyzeWorkspaceProblems(engine, ws, includeWarnings: true);
      expect(report.files, hasLength(2));
      expect(report.totalErrors, 1);
      expect(report.totalWarnings, greaterThanOrEqualTo(2));

      final fixAll = applyAllSafeQuickFixes(
        engine,
        ws.readFile('main.quds')!,
        file: 'main.quds',
        includeWarnings: true,
      );
      expect(fixAll.changed, isTrue);
      expect(fixAll.source, contains('print(score)'));
      expect(fixAll.source, isNot(contains('use quds:text')));
      expect(fixAll.source, isNot(contains('var score')));
      expect(
        engine
            .analyze(fixAll.source, file: 'main.quds', includeWarnings: true)
            .diagnostics,
        isEmpty,
      );
    });

    test(
        '#5 Sandboxed Live Inline Ghost Values evaluates top-level bindings & print lines',
        () async {
      const src = '''
score = 21 * 2
items = [1, 4, 9]
print("Total: {score}")
''';
      final values = await evaluateInlineGhostValues(src);
      expect(values, hasLength(3));
      expect(
          values.any((v) => v.line == 1 && v.formattedValue == '42'), isTrue);
      expect(values.any((v) => v.line == 2 && v.formattedValue == '[1, 4, 9]'),
          isTrue);
      expect(values.any((v) => v.line == 3 && v.formattedValue == 'Total: 42'),
          isTrue);
    });

    test(
        '#6 & #7 Cross-file Go to Definition, Find References, Call Hierarchy, Quick Open, Go to Symbol, and CodeLens',
        () {
      final ws = QudsWorkspace(
        name: 'nav_app',
        entryPoint: 'main.quds',
        files: {
          'math_helpers.quds': '''
square(n: int) -> int = n * n

sumSquares(a: int, b: int) -> int:
  return square(a) + square(b)
''',
          'main.quds': '''
use math_helpers as mh

main() -> void:
  total = mh.sumSquares(3, 4)
  print(total)

test "sumSquares works":
  expect(mh.sumSquares(3, 4), 25)
''',
        },
      );
      final mainSrc = ws.readFile('main.quds')!;
      final callOffset = mainSrc.indexOf('sumSquares');

      // Cross-file Go to Definition (`mh.sumSquares` -> `math_helpers.quds:3`)
      final def = findDefinitionInWorkspace(
        file: 'main.quds',
        source: mainSrc,
        offset: callOffset,
        workspace: ws,
      );
      expect(def, isNotNull);
      expect(def!.file, 'math_helpers.quds');
      expect(def.line, 3);

      // Find All References across workspace
      final refs = findReferencesInWorkspace(
        activeFile: 'main.quds',
        activeSource: mainSrc,
        symbolName: 'sumSquares',
        workspace: ws,
      );
      expect(refs.length, greaterThanOrEqualTo(3));

      // Call Hierarchy (incoming: main; outgoing: square)
      final hier = buildCallHierarchyInWorkspace(
        activeFile: 'main.quds',
        activeSource: mainSrc,
        functionName: 'sumSquares',
        workspace: ws,
      );
      expect(hier.incomingCalls.any((c) => c.callerOrCallee == 'main'), isTrue);
      expect(
          hier.outgoingCalls.any((c) => c.callerOrCallee == 'square'), isTrue);

      // Quick Open (`Ctrl+P`) & Go to Symbol (`Ctrl+T`)
      expect(quickOpenWorkspaceFiles(ws, 'mh'), equals(['math_helpers.quds']));
      final syms = searchWorkspaceSymbols(ws, 'sum');
      expect(
          syms.any(
              (s) => s.name == 'sumSquares' && s.file == 'math_helpers.quds'),
          isTrue);

      // Inline CodeLens
      final lenses =
          extractQudsCodeLenses(mainSrc, workspace: ws, file: 'main.quds');
      expect(
          lenses.any((l) => l.symbolName == 'main' && l.canRun && l.canDebug),
          isTrue);
      expect(lenses.any((l) => l.kind == 'test' && l.canRun), isTrue);
    });

    test(
        '#8 Context Code Generators: Create Missing Function Quick Fix, Unit Test, toString/copyWith/json',
        () {
      final engine = QudsEditorEngine();
      const missingCallSrc = '''
price = 100.0
tax = calcTax(price, 0.15)
print(tax)
''';
      final res = engine.analyze(missingCallSrc);
      final err = res.diagnostics.firstWhere((d) => d.code == 'E200');
      final createFnFix = err.quickFixes.firstWhere(
        (f) => f.title.contains('Create function `calcTax'),
      );
      final withStub = engine.applyEdits(missingCallSrc, createFnFix.edits);
      expect(withStub,
          contains('calcTax(price: double, arg1: double) -> Object?:'));
      expect(engine.analyze(withStub).diagnostics, isEmpty);

      const classSrc = '''
class Product:
  id: int
  title: String
  price: double

discount(amount: double, rate: double) -> double = amount * (1.0 - rate)
''';
      final unitTest = generateUnitTestForFunction(classSrc, 'discount');
      expect(unitTest, contains('test "discount returns expected result":'));
      expect(unitTest, contains('discount(1.0, 1.0)'));

      final toStr =
          generateClassBoilerplate(classSrc, 'Product', kind: 'toString');
      expect(toStr, contains('Product(id={id}, title={title}, price={price})'));

      final copyWith =
          generateClassBoilerplate(classSrc, 'Product', kind: 'copyWith');
      expect(
          copyWith,
          contains(
              'copyWith(id: int? = null, title: String? = null, price: double? = null) -> Product:'));

      final json = generateClassBoilerplate(classSrc, 'Product', kind: 'json');
      expect(json, contains('toJson() -> Map<String, Object?>:'));
      expect(json,
          contains('static fromJson(data: Map<String, Object?>) -> Product:'));
    });

    test('#5 Gutter Test Runner, Inline Failure Diff & Live Code Coverage',
        () async {
      const src = '''
classify(n: int) -> String:
  if n > 0:
    return "positive"
  return "non-positive"

unusedBranch() -> int:
  return 999

test "classify positive passes":
  expect(classify(5), "positive")

test "classify mismatch fails with exact line":
  expect(classify(0), "wrong")
''';
      final report = await runQudsTestsWithCoverage(src, file: 'calc.quds');
      expect(report.testResults, hasLength(2));
      expect(report.passedCount, 1);
      expect(report.failedCount, 1);
      expect(report.testResults.first.passed, isTrue);
      expect(report.testResults.last.passed, isFalse);
      expect(report.testResults.last.failureLine, 13);
      expect(report.testResults.last.failureMessage, isNotEmpty);
      // Covered lines include classify's branches; unusedBranch line 7 stays uncovered.
      expect(report.coveredLines, contains(3));
      expect(report.uncoveredLines, contains(7));
      expect(report.coveragePercent, greaterThan(40.0));
      expect(report.coveragePercent, lessThan(100.0));
    });

    test('#6 Clickable Terminal File:Line[:Col] Link Extraction', () {
      const line =
          'RuntimeError at routes.quds:42:11 (called from app/health.quds:7)';
      final links = extractTerminalFileLinks(
        line,
        knownFiles: const ['lib/routes.quds', 'app/health.quds'],
      );
      expect(links, hasLength(2));
      expect(links[0].file, 'lib/routes.quds');
      expect(links[0].line, 42);
      expect(links[0].column, 11);
      expect(links[1].file, 'app/health.quds');
      expect(links[1].line, 7);
      expect(links[1].column, 1);
    });

    test('#7 Read vs Write Symbol Occurrence Classification', () {
      const src = '''
var total = 10
total += 5
doubled = total * 2
print("Total is {total}")
''';
      final off = src.indexOf('total');
      final occs = computeReadWriteOccurrences(src, off);
      expect(occs, hasLength(4));
      final writes = occs.where((o) => o.isWrite).toList();
      final reads = occs.where((o) => !o.isWrite).toList();
      expect(writes.map((o) => o.line), containsAll([1, 2]));
      expect(reads.map((o) => o.line), containsAll([3, 4]));
    });

    test('#10 In-Editor Performance Heat Profile tracks hot loop lines',
        () async {
      const src = '''
sumTo(n: int) -> int:
  var acc = 0
  for i in 1..n:
    acc += i
  return acc

main() -> void:
  res = sumTo(120)
  print(res)
''';
      final prof = await profileQudsFileHotLines(src, file: 'perf.quds');
      expect(prof.entries, isNotEmpty);
      final loopBody = prof.entries.firstWhere((e) => e.line == 4);
      expect(loopBody.hits, greaterThanOrEqualTo(100));
      expect(loopBody.heatLevel, equals(2));
      expect(loopBody.formattedLabel, contains('x'));
    });

    test(
        'Installed third-party packages/ files stay fast on repeated edits while '
        'resolving cached transitive exports cleanly', () {
      final files = <String, String>{};
      final exportLines = StringBuffer();
      for (var i = 0; i < 60; i++) {
        final prevImport =
            i > 0 ? 'use "src/mod_${i - 1}.quds" as dep_$i\n' : '';
        files['packages/quds_formula_parser/lib/src/mod_$i.quds'] = '''
$prevImport
# TODO: internal third-party note $i
helperMod$i(v: int) -> int:
  var unusedWarn = v + $i
  return unusedWarn
''';
        if (i < 12) {
          exportLines.writeln('export "src/mod_$i.quds"');
        }
      }
      files['packages/quds_formula_parser/lib/quds_formula_parser.quds'] = '''
${exportLines.toString()}
class FormulaParser:
  parse(expr: String) -> String = expr
''';
      const mainV1 = '''
use "packages/quds_formula_parser/lib/quds_formula_parser.quds" as par

_sample() -> List:
  var pts1: List = []
  var pts2: List = []
  f = par.FormulaParser()
  pts1.add(f.parse("x+1"))
  pts2.add(f.parse("x+2"))
  return [pts1, pts2]
''';
      files['main.quds'] = mainV1;

      final ws = QudsWorkspace(name: 'pkg_perf', files: files);
      final engine = QudsEditorEngine(workspace: ws);

      // Warm initial analysis (also populates transitive package export cache)
      final res1 =
          engine.analyze(mainV1, file: 'main.quds', includeWarnings: true);
      expect(
        res1.diagnostics
            .where((d) => d.severity == QudsDiagnosticSeverity.error),
        isEmpty,
      );
      final w004 = res1.diagnostics.where((d) => d.code == 'W004').toList();
      expect(w004, hasLength(2));

      // Apply Quick Fix on main.quds and measure full IDE analysis pipeline
      final mainV2 =
          engine.applyEdits(mainV1, w004.first.quickFixes.first.edits);
      ws.writeFile('main.quds', mainV2);

      final sw = Stopwatch()..start();
      for (var round = 0; round < 5; round++) {
        final res =
            engine.analyze(mainV2, file: 'main.quds', includeWarnings: true);
        expect(res.diagnostics.where((d) => d.code == 'W004'), hasLength(1));
        final lenses =
            extractQudsCodeLenses(mainV2, workspace: ws, file: 'main.quds');
        expect(lenses, isNotEmpty);
        final hints =
            computeParameterNameHints(mainV2, workspace: ws, file: 'main.quds');
        expect(hints, isA<Map<int, QudsParamHint>>());
        final wsReport = analyzeWorkspaceProblems(
          engine,
          ws,
          includeWarnings: true,
          precomputed: {'main.quds': res},
        );
        // Third-party packages/ files must NOT pollute project problem report
        expect(
          wsReport.files.every((f) => !f.file.startsWith('packages/')),
          isTrue,
        );
        final todos = scanWorkspaceTodoItems(ws);
        expect(
          todos.every((t) => !t.file.startsWith('packages/')),
          isTrue,
        );
      }
      sw.stop();
      expect(
        sw.elapsedMilliseconds,
        lessThan(1500),
        reason:
            '5 full edit-analyze rounds with 60 installed packages/ files took ${sw.elapsedMilliseconds}ms',
      );
    });
  });
}
