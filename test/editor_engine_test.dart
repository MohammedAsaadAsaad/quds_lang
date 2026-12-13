import 'dart:io';

import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart' show formatQuds;
import 'package:test/test.dart';

void main() {
  group('Phase 6 — Embedded Pure-Dart Code Editor Engine', () {
    test(
        'zero dart:io imports in package:quds/editor_engine.dart transitive graph',
        () {
      final visited = <String>{};
      final queue = <String>['lib/editor_engine.dart'];
      final importRe = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
          multiLine: true);

      while (queue.isNotEmpty) {
        final path = queue.removeLast();
        if (!visited.add(path)) continue;
        final content = File(path).readAsStringSync();
        for (final m in importRe.allMatches(content)) {
          final uri = m.group(1)!;
          expect(uri, isNot('dart:io'),
              reason:
                  '$path must not import dart:io for Web/Flutter portability');
          if (uri.startsWith('dart:') || uri.startsWith('package:')) continue;
          final resolved = File(path).parent.uri.resolve(uri).toFilePath();
          final rel = resolved.replaceFirst('${Directory.current.path}/', '');
          queue.add(rel);
        }
      }
      expect(visited.length, greaterThanOrEqualTo(5));
    });

    test(
        'syntax & semantic highlighting covers all Quds token categories and recovers from unclosed strings',
        () {
      final engine = QudsEditorEngine();
      const code = '''
:: geometry
/// Computes distance
# line comment
@Export
use quds:math as math
const timeout = 500ms
var total: double = math.sqrt(9.0)
msg = "total={total}"
print msg
''';
      final spans = engine.highlight(code);
      final categories = {for (final s in spans) s.category};

      expect(categories, contains(QudsTokenCategory.sectionHeader));
      expect(categories, contains(QudsTokenCategory.docComment));
      expect(categories, contains(QudsTokenCategory.comment));
      expect(categories, contains(QudsTokenCategory.annotation));
      expect(categories, contains(QudsTokenCategory.declarationKeyword));
      expect(categories, contains(QudsTokenCategory.duration));
      expect(categories, contains(QudsTokenCategory.typeName));
      expect(categories, contains(QudsTokenCategory.methodName));
      expect(categories, contains(QudsTokenCategory.number));
      expect(categories, contains(QudsTokenCategory.string));
      expect(categories, contains(QudsTokenCategory.interpolation));
      expect(categories, contains(QudsTokenCategory.builtin));

      // Verify palette resolves all token categories
      final dark = QudsEditorThemePalette.dark();
      final light = QudsEditorThemePalette.light();
      for (final s in spans) {
        expect(dark.colorFor(s.category), isNonZero);
        expect(light.colorFor(s.category), isNonZero);
      }

      // Graceful recovery on incomplete / unterminated string
      final broken = engine.highlight('x = "unterminated\ny = 42');
      expect(broken.any((s) => s.category == QudsTokenCategory.error), isTrue);
      expect(
          broken.any(
              (s) => s.text == '42' && s.category == QudsTokenCategory.number),
          isTrue);
    });

    test('formatting reuses official formatQuds identically', () {
      final engine = QudsEditorEngine();
      const messy = 'x=1+2\nif x>0:\n    print x\n';
      expect(engine.format(messy), formatQuds(messy));
    });

    test(
        'live analysis detects syntax errors, policy violations, unknown SDK sections, and provides working quick fixes',
        () {
      // 1. Policy violation detected before running
      final strictEngine = QudsEditorEngine(
        policy: QudsExecutionPolicy.strictSandbox(allowMutation: false),
      );
      final policyAnalysis = strictEngine.analyze('''
use quds:async
var x = 10
''');
      expect(policyAnalysis.hasErrors, isTrue);
      expect(policyAnalysis.diagnostics.map((d) => d.code),
          containsAll(['P102', 'P105']));

      // 2. Unknown SDK section detected with helpful hint
      final sciEngine = QudsEditorEngine(
        policy: QudsExecutionPolicy.scientific(),
      );
      final badSec = sciEngine.analyze('use quds:math::nonexistent_section\n');
      expect(badSec.hasErrors, isTrue);
      expect(badSec.diagnostics.first.code, 'E900');
      expect(badSec.diagnostics.first.help, contains('Available sections'));

      // 3. Immutable reassignment detected with executable Quick Fix
      const brokenReassign = 'score = 10\nscore = 20\n';
      final reassignAnalysis = sciEngine.analyze(brokenReassign);
      expect(reassignAnalysis.hasErrors, isTrue);
      final e202 =
          reassignAnalysis.diagnostics.firstWhere((d) => d.code == 'E202');
      expect(e202.quickFixes, isNotEmpty);

      final fixed =
          sciEngine.applyEdits(brokenReassign, e202.quickFixes.first.edits);
      expect(fixed, 'var score = 10\nscore = 20\n');
      expect(sciEngine.analyze(fixed).hasErrors, isFalse);

      // 4. Document outline & folding ranges
      final valid = sciEngine.analyze('''
class Box:
  width: double required
  area() -> double:
    return width * width

compute(n: int) -> int:
  return n * 2
''');
      expect(valid.hasErrors, isFalse);
      expect(valid.symbols.map((s) => s.name), ['Box', 'compute']);
      expect(
          valid.symbols.first.children.map((c) => c.name), ['width', 'area']);
      expect(valid.foldRanges, isNotEmpty);
    });

    test(
        'context-aware autocomplete covers imports, ::sections, \$. loop context, viz/scene, host modules, and live workspace',
        () async {
      final sensorMod = QudsHostModule.builder(
        'host:sensors',
        description: 'Lab temperature sensors',
      )
          .function(
            'readCelsius',
            (p, n, c) => 24.5,
            signature: 'readCelsius(channel: int) -> double',
            documentation: 'Reads current temperature in Celsius.',
          )
          .build();

      final session = QudsSession(
        policy: QudsExecutionPolicy.scientific(
          allowedLibraries: {'quds:math', 'quds:viz', 'host:sensors'},
        ),
        hostModules: [sensorMod],
      );
      await session.run('sampleRate = 1000.0');

      final engine = QudsEditorEngine(session: session);

      // 1. Import URI completion filtered by policy (quds:async hidden!)
      final impItems = engine.completeAt('use ', 4);
      final impLabels = impItems.map((i) => i.label).toSet();
      expect(impLabels, containsAll(['quds:math', 'quds:viz', 'host:sensors']));
      expect(impLabels, isNot(contains('quds:async')));

      // 2. Section completion after `quds:math::`
      const secSrc = 'use quds:math::geo';
      final secItems = engine.completeAt(secSrc, secSrc.length);
      expect(secItems.map((i) => i.label), contains('geometry'));

      // 3. Loop context `$.`
      const dollarSrc = 'for x in [1, 2]:\n  print \$.i';
      final dollarItems = engine.completeAt(dollarSrc, dollarSrc.length);
      expect(
          dollarItems.map((i) => i.label), containsAll(['index', 'isFirst']));

      // 4. `viz.` and `scene.` completions
      const vizSrc = 'use quds:viz as viz\nscene = viz.scene()\nscene.p';
      final sceneItems = engine.completeAt(vizSrc, vizSrc.length);
      expect(sceneItems.map((i) => i.label), containsAll(['point', 'polygon']));

      const vizDirect = 'use quds:viz as viz\nviz.sl';
      final vizItems = engine.completeAt(vizDirect, vizDirect.length);
      expect(vizItems.map((i) => i.label), contains('slider'));

      // 5. Custom host module prefix completion
      const hostSrc = 'use host:sensors as s\ns.read';
      final hostItems = engine.completeAt(hostSrc, hostSrc.length);
      expect(hostItems.map((i) => i.label), contains('readCelsius'));

      // 6. Live workspace variable completion + imported math symbol
      const genSrc = 'use quds:math::geometry\nx = sam';
      final genItems = engine.completeAt(genSrc, genSrc.length);
      expect(genItems.map((i) => i.label), contains('sampleRate'));

      const mathSrc = 'use quds:math::geometry\nc = poly';
      final mathItems = engine.completeAt(mathSrc, mathSrc.length);
      expect(mathItems.map((i) => i.label), contains('polygonCentroid'));

      await session.dispose();
    });

    test(
        'hover docs, signature help, and smart indentation/comment editing work accurately',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.scientific());
      await session.run('gravity = 9.81');
      final engine = QudsEditorEngine(session: session);

      // Hover on live workspace variable
      const hoverSrc = 'use quds:math::geometry\ny = gravity * 2';
      final gravOffset = hoverSrc.indexOf('gravity') + 2;
      final gravHover = engine.hoverAt(hoverSrc, gravOffset);
      expect(gravHover, isNotNull);
      expect(gravHover!.documentation, contains('9.81'));

      // Hover on keyword
      final kwHover = engine.hoverAt('guard x > 0 else:', 2);
      expect(kwHover, isNotNull);
      expect(kwHover!.documentation, contains('guard'));

      // Signature help inside call
      const sigSrc = 'use quds:viz as viz\np = viz.point("A", 1.0, ';
      final sig = engine.signatureHelpAt(sigSrc, sigSrc.length);
      expect(sig, isNotNull);
      expect(sig!.functionName, 'point');
      expect(sig.activeParameter, 2);

      // Smart Enter after `:` indents by 2 spaces (including repeat + trailing comment)
      final nl = engine.handleNewline('repeat 10:', 10);
      expect(nl.text, 'repeat 10:\n  ');
      expect(nl.selectionStart, 13);

      final nlComment = engine.handleNewline('repeat 10: # loop', 17);
      expect(nlComment.text, 'repeat 10: # loop\n  ');

      // Smart Enter inside an indented block keeps the same indent
      const inBlock = 'repeat 10:\n  print "hi"';
      final keepIndent = engine.handleNewline(inBlock, inBlock.length);
      expect(keepIndent.text, 'repeat 10:\n  print "hi"\n  ');

      // Smart Enter on a blank indented line exits one indent level cleanly
      const blankIndented = 'repeat 10:\n  print "hi"\n  ';
      final exitBlock =
          engine.handleNewline(blankIndented, blankIndented.length);
      expect(exitBlock.text, 'repeat 10:\n  print "hi"\n\n');

      // Smart Enter after `return` dedents by 2 spaces
      const fnBody = 'f() -> int:\n  return 1';
      final dedent = engine.handleNewline(fnBody, fnBody.length);
      expect(dedent.text, 'f() -> int:\n  return 1\n');

      // Auto-dedent `else:` when typed inside an `if` block
      const elseTyped = 'if x > 0:\n  print 1\n  else:';
      final dedentedElse = engine.handleTypedColon(elseTyped, elseTyped.length);
      expect(dedentedElse, isNotNull);
      expect(dedentedElse!.text, 'if x > 0:\n  print 1\nelse:');

      // Smart Backspace snaps leading indentation to previous indent stop
      const fourSpaces = 'if a:\n    ';
      final bs = engine.handleBackspace(fourSpaces, fourSpaces.length);
      expect(bs, isNotNull);
      expect(bs!.text, 'if a:\n  ');

      // Block Tab indent & outdent (VS Code style)
      const block = 'a = 1\nb = 2';
      final indented = engine.handleTab(block, 0, block.length);
      expect(indented.text, '  a = 1\n  b = 2');
      final outdented = engine.handleTab(indented.text, 0, indented.text.length,
          outdent: true);
      expect(outdented.text, block);

      // Toggle `# ` line comment on & off
      final commented = engine.toggleLineComment(block, 0, block.length);
      expect(commented.text, '# a = 1\n# b = 2');
      final uncommented =
          engine.toggleLineComment(commented.text, 0, commented.text.length);
      expect(uncommented.text, block);

      await session.dispose();
    });

    test(
        'flags duplicate function signatures with E201, allows valid overloads, and deduplicates workspace completions',
        () async {
      final session = QudsSession(allowTopLevelRebind: true);
      await session.run('fib(n: int) -> int = n');
      final engine = QudsEditorEngine(session: session);

      const dupSrc = '''
fib(n: int) -> int:
  return n

fib(n: int) -> int:
  return n + 1
''';
      final dupAnalysis = engine.analyze(dupSrc);
      expect(dupAnalysis.hasErrors, isTrue);
      expect(dupAnalysis.diagnostics.any((d) => d.code == 'E201'), isTrue);

      // Autocomplete must not show `fib` twice even when present in buffer AND workspace
      final completions =
          engine.completeAt('$dupSrc\nfi', '$dupSrc\nfi'.length);
      final fibMatches = completions.where((c) => c.label == 'fib').toList();
      expect(fibMatches, hasLength(1));

      // Valid QUDS-085 overloads produce zero errors
      const overloadSrc = '''
fib(n: int) -> int = n
fib(n: int, scale: int) -> int = n * scale
''';
      final okAnalysis = engine.analyze(overloadSrc);
      expect(okAnalysis.hasErrors, isFalse);

      await session.dispose();
    });

    test(
        'accepts quds:web and host:* imports in Quds Web workspaces without false E900/P102 while preserving Sandbox policy on non-web projects',
        () async {
      final webWs = QudsWorkspace(
        name: 'demo_web_site',
        packageName: 'demo_web_site',
        entryPoint: 'routes.quds',
        files: {
          'quds_web.yaml': 'name: demo_web_site\nmode: web\n',
          'lib/helpers.quds':
              'greet(name: String) -> String:\n    return name\n',
          'routes.quds': '''
use quds:web as web
use host:store as store
use host:crypto as crypto
use lib.helpers as h

router = web.router()
''',
        },
      );
      final webSession = QudsSession(
        policy: QudsExecutionPolicy.standard(),
        projectWorkspace: webWs,
      );
      final webEngine = QudsEditorEngine(session: webSession);
      final webRes = webEngine.analyze(
        webWs.readFile('routes.quds')!,
        file: 'routes.quds',
      );
      expect(webRes.diagnostics, isEmpty,
          reason:
              'Quds Web workspace routes.quds must have zero diagnostics, got: ${webRes.diagnostics.map((d) => '${d.code}: ${d.message}').toList()}');
      await webSession.dispose();

      // Non-web workspace under strict sandbox must still reject unauthorized host:* modules
      final sandboxSession = QudsSession(
        policy: QudsExecutionPolicy.strictSandbox(),
      );
      final sandboxEngine = QudsEditorEngine(session: sandboxSession);
      final denied = sandboxEngine.analyze('use host:sensors as s\n');
      expect(denied.diagnostics.any((d) => d.code == 'P102'), isTrue);
      await sandboxSession.dispose();
    });

    test(
        'flags missing built-in module members with E211 and applies QuickFixes (math.abs -> .abs(), quds:math switch, typo fix)',
        () {
      final engine = QudsEditorEngine();

      // 1. dart:math math.abs(a - b) -> E211 with .abs() method QuickFix
      const badMath =
          'use dart:math as math\na = 3\nb = 8\nd = math.abs(a - b)\n';
      final res = engine.analyze(badMath);
      final e211 = res.diagnostics.where((d) => d.code == 'E211').toList();
      expect(e211, hasLength(1));
      expect(e211.first.quickFixes, isNotEmpty);

      final methodFix =
          e211.first.quickFixes.firstWhere((f) => f.title.contains('.abs()'));
      final fixed1 = engine.applyEdits(badMath, methodFix.edits);
      expect(fixed1, contains('(a - b).abs()'));
      expect(engine.analyze(fixed1).diagnostics, isEmpty);

      // 2. dart:math math.ln(10.0) -> E211 with QuickFix switching import to quds:math
      const badLn = 'use dart:math as math\ny = math.ln(10.0)\n';
      final resLn = engine.analyze(badLn);
      final lnDiag = resLn.diagnostics.firstWhere((d) => d.code == 'E211');
      final importFix =
          lnDiag.quickFixes.firstWhere((f) => f.title.contains('quds:math'));
      final fixed2 = engine.applyEdits(badLn, importFix.edits);
      expect(fixed2, contains('use quds:math as math'));
      expect(engine.analyze(fixed2).diagnostics, isEmpty);

      // 3. Typo on quds:engine3d -> E211 with spelling QuickFix
      const typoSrc = 'use quds:engine3d as e3d\nok = e3d.presed("go")\n';
      final typoRes = engine.analyze(typoSrc);
      final typoDiag = typoRes.diagnostics.firstWhere((d) => d.code == 'E211');
      expect(
        typoDiag.quickFixes.any((f) => f.title.contains('e3d.pressed')),
        isTrue,
      );
      final fixedTypo = engine.applyEdits(
        typoSrc,
        typoDiag.quickFixes.first.edits,
      );
      expect(fixedTypo, contains('e3d.pressed("go")'));
      expect(engine.analyze(fixedTypo).diagnostics, isEmpty);
    });

    test(
        'accepts host:* runtime modules, relative sibling imports with file:, and package:* imports in pubspec workspaces',
        () {
      final ws = QudsWorkspace(
        name: 'quds_horizon_3d',
        entryPoint: 'quds/baseline/main.quds',
        files: {
          'pubspec.yaml': 'name: quds_horizon_3d\n',
          'quds/baseline/hud.quds': '''
use quds:ui as ui
use quds:assets as assets

version() -> String = "1.0.0"
''',
          'quds/baseline/main.quds': '''
use quds:engine3d as e3d
use host:horizon as host
use "hud.quds" as hud

v = hud.version()
lang = host.lang()
''',
          'lib/standalone_app.quds': '''
use package:flutter/material.dart
use package:quds/interpreter.dart

main() -> void:
  print("ok")
''',
        },
      );
      final session = QudsSession()..attachWorkspace(ws);
      final engine = QudsEditorEngine(session: session);

      final hudRes = engine.analyze(
        ws.readFile('quds/baseline/hud.quds')!,
        file: 'quds/baseline/hud.quds',
      );
      expect(hudRes.diagnostics, isEmpty);

      final mainRes = engine.analyze(
        ws.readFile('quds/baseline/main.quds')!,
        file: 'quds/baseline/main.quds',
      );
      expect(mainRes.diagnostics, isEmpty);

      final appRes = engine.analyze(
        ws.readFile('lib/standalone_app.quds')!,
        file: 'lib/standalone_app.quds',
      );
      expect(appRes.diagnostics, isEmpty);
    });

    test(
        'detects undefined variables, string interpolation typos, and compound assignments immediately with E200 and 1-click Quick Fixes',
        () {
      final engine = QudsEditorEngine();

      // 1. Misspelled variable in expression -> E200 + 1-click Quick Fix
      const typoVar = 'score = 10\nprint(scroe)\n';
      final res1 = engine.analyze(typoVar);
      final e200Var = res1.diagnostics.where((d) => d.code == 'E200').toList();
      expect(e200Var, hasLength(1));
      expect(e200Var.first.line, 2);
      expect(e200Var.first.message, contains('scroe'));
      expect(e200Var.first.quickFixes, isNotEmpty);
      expect(e200Var.first.quickFixes.first.title, contains('score'));
      final fixed1 =
          engine.applyEdits(typoVar, e200Var.first.quickFixes.first.edits);
      expect(fixed1, 'score = 10\nprint(score)\n');
      expect(engine.analyze(fixed1).diagnostics, isEmpty);

      // 2. Misspelled variable inside string interpolation -> exact span + Quick Fix
      const typoInterp = 'score = 42\nmsg = "Score: {scroe}"\nprint(msg)\n';
      final res2 = engine.analyze(typoInterp);
      final e200Interp =
          res2.diagnostics.where((d) => d.code == 'E200').toList();
      expect(e200Interp, hasLength(1));
      expect(
        typoInterp.substring(
          e200Interp.first.startOffset,
          e200Interp.first.endOffset,
        ),
        'scroe',
      );
      final fixed2 = engine.applyEdits(
        typoInterp,
        e200Interp.first.quickFixes.first.edits,
      );
      expect(fixed2, contains('"Score: {score}"'));
      expect(engine.analyze(fixed2).diagnostics, isEmpty);

      // 3. Misspelled compound-assignment target -> E200 + Quick Fix
      const typoCompound = 'var score = 0\nscroe += 5\nprint(score)\n';
      final res3 = engine.analyze(typoCompound);
      final e200Comp = res3.diagnostics.where((d) => d.code == 'E200').toList();
      expect(e200Comp, hasLength(1));
      expect(e200Comp.first.message, contains('scroe'));
      final fixed3 = engine.applyEdits(
        typoCompound,
        e200Comp.first.quickFixes.first.edits,
      );
      expect(fixed3, contains('score += 5'));
      expect(engine.analyze(fixed3).diagnostics, isEmpty);

      // 4. Use-before-define and self-referencing uninitialized binding -> E200
      final useBeforeDef = engine.analyze('print(total)\ntotal = 99\n');
      expect(useBeforeDef.diagnostics.any((d) => d.code == 'E200'), isTrue);

      final selfRef = engine.analyze('x = x + 1\n');
      expect(selfRef.diagnostics.any((d) => d.code == 'E200'), isTrue);

      // 5. Bilingual explanation for E200
      final arExplain =
          QudsEditorEngine.explainDiagnostic(e200Var.first, isArabic: true);
      expect(arExplain, contains('scroe'));
      expect(arExplain, contains('score'));
    });

    test(
        'flags undefined members on quds:* SDK and workspace .quds modules with E211 + Quick Fix, and checks local function arity & named params (E212)',
        () {
      final ws = QudsWorkspace(
        name: 'demo',
        entryPoint: 'main.quds',
        files: {
          'helpers.quds': '''
greet(name: String) -> String = "Hi {name}"
''',
          'main.quds': '''
use quds:math as math
use helpers as h

a = math.sqrrt(9.0)
b = math.remap(5.0, 0.0, 10.0, 0.0, 100.0)
c = h.greett("Quds")

add(x: int, y: int) -> int = x + y
r1 = add(1)
r2 = add(1, 2, 3)
r3 = add(x: 1, yy: 2)
''',
        },
      );
      final engine = QudsEditorEngine(workspace: ws);
      final src = ws.readFile('main.quds')!;
      final res = engine.analyze(src, file: 'main.quds');

      final e211 = res.diagnostics.where((d) => d.code == 'E211').toList();
      expect(e211, hasLength(2));
      expect(
        e211.any((d) =>
            d.message.contains('sqrrt') &&
            d.quickFixes.any((f) => f.title.contains('math.sqrt'))),
        isTrue,
      );
      expect(
        e211.any((d) =>
            d.message.contains('greett') &&
            d.quickFixes.any((f) => f.title.contains('h.greet'))),
        isTrue,
      );
      // Multiline quds:math function `remap` must NOT trigger false E211
      expect(e211.any((d) => d.message.contains('remap')), isFalse);

      final e212 = res.diagnostics.where((d) => d.code == 'E212').toList();
      expect(e212, hasLength(3));
      expect(e212.any((d) => d.message.contains('Too few')), isTrue);
      expect(e212.any((d) => d.message.contains('Too many')), isTrue);
      final badNamed =
          e212.firstWhere((d) => d.message.contains('no parameter named `yy`'));
      expect(badNamed.quickFixes.first.title, contains('y'));
    });

    test(
        'produces zero false-positive E200/E212 diagnostics on valid Quds 1.2 constructs',
        () {
      final engine = QudsEditorEngine();
      const validQuds = '''
use quds:math as math

class Animal:
  name: String
  speak() -> String = "{name}..."

class Dog extends Animal:
  bark() -> String = "{name} woof!"

showGlobal() -> void:
  print(globalValue)

globalValue = 42

add(a: int) -> int = a
add(a: int, b: int) -> int = a + b
sumAll(...nums: int) -> int:
  var total = 0
  for i, n in nums:
    total += n + \$.index
  return total

fib = (n) -> if n <= 1: n else: fib(n - 1) + fib(n - 2)

boxVolume(w: double, h: double = w, d: double = h) -> double = w * h * d
vol1 = boxVolume(2.0)
vol2 = boxVolume(2.0, 3.0, 4.0)
vol3 = boxVolume(2.0, d: 5.0)

a = add(1)
b = add(1, 2)
c = sumAll(1, 2, 3, 4)
d = math.integrate((x) -> x * x, 0.0, 1.0)
squares = [x * x for x in range(1, 5) if x > 1]
maybe: int? = 10
if let v = maybe:
  print("val={v}")
res = match b:
  1: "one"
  n: "other {n}"
try:
  print(res)
catch err:
  print("err: {err}")
showGlobal()
''';
      final res = engine.analyze(validQuds);
      expect(
        res.diagnostics,
        isEmpty,
        reason:
            'Expected zero diagnostics on valid Quds 1.2 code, got: ${res.diagnostics.map((d) => 'L${d.line} ${d.code}: ${d.message}').toList()}',
      );
    });

    test(
        'computes fold ranges for ALL Quds block types (if/else, multiline headers, ()/[]/{}, triple strings, block comments)',
        () {
      const src = '''/* block comment
   spanning two lines */
render(st: Map) -> Map:
  header = ui.row(
  gap: 8.0,
  children: [
    ui.chip(label: "A"),
    ui.chip(label: "B")
  ]
  )
  if mode == "both":
    views.add(header)
  else if mode == "a" and
      flag == true:
    views.add(a)
    views.add(b)
  else:
    views.add(c)
  single = if ok: 1 else: 2
  rows = [
    map:
      "k": "v"
      "n": 1
  ]
  doc = """
  hello
  world
  """
  return ui.page(
    title: "Demo",
    body: views
  )
''';
      final ranges = QudsEditorEngine.computeFoldRangesForSource(src);
      final byStart = {for (final r in ranges) r.startLine: r.endLine};

      // Block comment (L1..L2)
      expect(byStart[1], 2);
      // Outer render(st) must NOT be prematurely closed by wrapped lines L4..L10!
      expect(byStart[3], 32);
      // Multi-line ui.row(...) (L4..L10) and children: [...] (L6..L9)
      expect(byStart[4], 10);
      expect(byStart[6], 9);
      // if (L11..L12), multi-line else if header (L13..L16), else (L17..L18)
      expect(byStart[11], 12);
      expect(byStart[13], 16);
      expect(byStart[17], 18);
      // Single-line if expression (L19) is NOT foldable
      expect(byStart.containsKey(19), isFalse);
      // Multi-line list (L20..L24) and nested map: (L21..L23)
      expect(byStart[20], 24);
      expect(byStart[21], 23);
      // Multi-line triple-quoted string (L25..L28)
      expect(byStart[25], 28);
      // Multi-line ui.page(...) (L29..L32)
      expect(byStart[29], 32);
      // Every startLine must be unique & sorted ascending
      for (var i = 1; i < ranges.length; i++) {
        expect(ranges[i].startLine, greaterThan(ranges[i - 1].startLine));
      }
    });

    test('deduplicates sticky scroll scopes when nested blocks share a line',
        () {
      const src = '''fn outer():
  if true: if true:
    x = 1
    y = 2
    z = 3
''';
      final scopes = extractStickyScrollScopes(src);
      final lines = scopes.map((s) => s.line).toList();
      expect(lines.toSet().length, equals(lines.length),
          reason: 'Duplicate sticky scroll lines cause Duplicate keys crashes');
    });

    test(
        'decorators (@web.post, @web.controller, @dec.clamp) count as import usage (zero false W002) and flag missing namespaces with E200 + Auto-Import',
        () async {
      const routesWithImport = '''use quds:web as web
use quds:decorators as dec

@web.post("/patients/create_profile")
@web.requireFields(["name", "hr"])
@web.withHeader("X-Powered-By", "Quds-Web")
createProfile(req: Object, res: Object):
    res.status(201)
    return map:
        "ok": true
        "patient": req.input("name")
        "hr": req.input("hr")

@web.controller("/api")
class PatientCtrl:
    @dec.clamp(0, 200)
    var rate: int = 72

    @web.get("/rate")
    getRate(req: Object, res: Object):
        res.status(200)
        return map:
            "rate": rate
            "path": req.path
''';
      final ws = QudsWorkspace(
        name: 'web_decor_test',
        packageName: 'web_decor_test',
        entryPoint: 'routes.quds',
        files: {
          'quds_web.yaml': 'mode: web\n',
          'routes.quds': routesWithImport,
        },
      );
      final sess = QudsSession(
        policy: QudsExecutionPolicy.standard(),
        projectWorkspace: ws,
      );
      final eng = QudsEditorEngine(session: sess);
      final res = eng.analyze(
        routesWithImport,
        file: 'routes.quds',
        includeWarnings: true,
      );
      expect(
        res.diagnostics.where((d) => d.code == 'W002'),
        isEmpty,
        reason:
            'Decorator-only imports (web, dec) must NEVER be flagged W002, got: ${res.diagnostics.map((d) => '${d.code}: ${d.message}').toList()}',
      );
      expect(
        res.diagnostics.where((d) => d.code == 'E200'),
        isEmpty,
      );

      // Fix-All and Organize Imports must NEVER delete `use quds:web as web`!
      final fixAll = applyAllSafeQuickFixes(
        eng,
        routesWithImport,
        file: 'routes.quds',
        includeWarnings: true,
      );
      expect(fixAll.source, contains('use quds:web as web'));
      expect(fixAll.source, contains('use quds:decorators as dec'));

      final organized = organizeQudsImports(
        routesWithImport,
        engine: eng,
        file: 'routes.quds',
      );
      expect(organized.source, contains('use quds:web as web'));
      expect(organized.source, contains('use quds:decorators as dec'));

      // Missing `use quds:web as web` MUST immediately report E200 + 1-click Auto-Import Quick Fix
      const brokenRoutes = '''@web.post("/patients/create_profile")
createProfile(req: Object, res: Object):
    res.status(201)
    return req.input("name")
''';
      final brokenRes = eng.analyze(
        brokenRoutes,
        file: 'routes.quds',
        includeWarnings: true,
      );
      final e200 =
          brokenRes.diagnostics.where((d) => d.code == 'E200').toList();
      expect(e200, isNotEmpty,
          reason: 'Missing `web` in @web.post must emit E200');
      expect(
        e200.first.quickFixes.any((f) =>
            f.edits.any((e) => e.replacement.contains('use quds:web as web'))),
        isTrue,
        reason:
            'E200 on @web.post must offer 1-click `use quds:web as web` quick fix',
      );

      // Applying Fix-All automatically restores `use quds:web as web`!
      final repaired = applyAllSafeQuickFixes(
        eng,
        brokenRoutes,
        file: 'routes.quds',
        includeWarnings: true,
      );
      expect(repaired.source, contains('use quds:web as web'));
      final afterRepair = eng.analyze(
        repaired.source,
        file: 'routes.quds',
        includeWarnings: true,
      );
      expect(afterRepair.diagnostics, isEmpty);
      await sess.dispose();
    });
  });
}
