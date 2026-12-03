import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart' as quds_ast;
import 'package:quds/src/walk.dart' show walkAst;
import 'package:quds_studio/ai_agent_lab.dart';
import 'package:quds_studio/editor_widget.dart';
import 'package:quds_studio/main.dart';
import 'package:quds_studio/presets.dart';
import 'package:quds_studio/project_templates.dart';

bool _spanHasRedWavyUnderline(InlineSpan span) {
  if (span is TextSpan) {
    if (span.style?.decoration == TextDecoration.underline &&
        span.style?.decorationStyle == TextDecorationStyle.wavy) {
      return true;
    }
    final children = span.children;
    if (children != null) {
      for (final child in children) {
        if (_spanHasRedWavyUnderline(child)) return true;
      }
    }
  }
  return false;
}

void main() {
  test(
      'All 47 Studio project templates have zero analyzer errors in .quds files and valid .json assets',
      () async {
    expect(studioProjectTemplates.length, greaterThanOrEqualTo(47));

    final failures = <String>[];
    for (final tpl in studioProjectTemplates) {
      final ws = tpl.builder();
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 400000),
        hostModules: [buildAiToolsHostModule()],
        projectWorkspace: ws,
      );
      final engine = QudsEditorEngine(session: session);

      for (final path in ws.listFiles()) {
        if (ws.isBinaryFile(path)) continue;
        final content = ws.readFile(path);
        if (content == null) continue;
        final lang = StudioEditorLanguage.fromFileName(path);

        if (lang == StudioEditorLanguage.quds) {
          final analysis = engine.analyze(content, file: path);
          if (analysis.hasErrors) {
            final errs = analysis.diagnostics
                .map((d) => 'L${d.line} ${d.code}: ${d.message}')
                .join('; ');
            failures.add('${tpl.id}/$path -> $errs');
          }
        } else if (lang == StudioEditorLanguage.json) {
          final analysis = analyzeJsonDocument(content);
          if (analysis.hasErrors) {
            final errs = analysis.diagnostics
                .map((d) => 'L${d.line} ${d.code}: ${d.message}')
                .join('; ');
            failures.add('${tpl.id}/$path -> $errs');
          }
        }
      }
      await session.dispose();
    }

    expect(failures, isEmpty,
        reason:
            'Unexpected diagnostics in Studio projects:\n${failures.join('\n')}');
  });

  test('All 346 Studio presets have zero analyzer / E202 errors', () async {
    final failures = <String>[];
    final session = QudsSession(
      policy: QudsExecutionPolicy.standard(maxSteps: 400000),
      hostModules: [buildAiToolsHostModule()],
    );
    final engine = QudsEditorEngine(session: session);
    for (final preset in studioPresets) {
      final analysis = engine.analyze(preset.code, file: '${preset.id}.quds');
      if (analysis.hasErrors) {
        final errs = analysis.diagnostics
            .where((d) => d.severity == QudsDiagnosticSeverity.error)
            .map((d) => 'L${d.line} ${d.code}: ${d.message}')
            .join('; ');
        failures.add('preset:${preset.id} -> $errs');
      }
    }
    await session.dispose();
    expect(failures, isEmpty,
        reason:
            'Unexpected diagnostics in Studio presets (${failures.length}):\n${failures.join('\n')}');
  });

  testWidgets(
      'QudsSyntaxTextController highlights JSON, QHTML, CSS, YAML, .env, CSV with exact text fidelity and zero false red squiggles',
      (tester) async {
    final session = QudsSession(policy: QudsExecutionPolicy.standard());
    final engine = QudsEditorEngine(session: session);
    addTearDown(session.dispose);

    final samples = <(String, StudioEditorLanguage, String)>[
      (
        'assets/clinic_config.json',
        StudioEditorLanguage.json,
        '{\n  "portal": "Quds Med",\n  "count": 42,\n  "active": true,\n  "meta": null,\n  "tags": ["a", "b"]\n}\n',
      ),
      (
        'app/index.qhtml',
        StudioEditorLanguage.qhtml,
        '---\nuse quds:web as web\ntitle = "Portal"\n---\n<!-- hero -->\n<div class="card">{{ title }}</div>\n',
      ),
      (
        'public/css/portal.css',
        StudioEditorLanguage.css,
        '/* theme */\n:root { --bg: #070d1b; }\n.card { padding: 12px; color: #fff; }\n',
      ),
      (
        'quds_web.yaml',
        StudioEditorLanguage.yaml,
        '# config\nname: demo\nport: 8080\nenabled: true\n',
      ),
      (
        '.env',
        StudioEditorLanguage.env,
        '# runtime\nAPP_NAME=Quds Portal\nQUDS_GZIP=true\nQUDS_MAX_BODY_MB=10\n',
      ),
      (
        'assets/data.csv',
        StudioEditorLanguage.csv,
        'id,name,score\n1,Amina,98.5\n2,Omar,91\n',
      ),
    ];

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final ctx = tester.element(find.byType(SizedBox));

    for (final (file, expectedLang, source) in samples) {
      expect(StudioEditorLanguage.fromFileName(file), expectedLang);
      final ctrl = QudsSyntaxTextController(
        text: source,
        engine: engine,
        palette: QudsEditorThemePalette.dark(),
        language: expectedLang,
      );
      final span = ctrl.buildTextSpan(
        context: ctx,
        style: const TextStyle(fontSize: 13),
        withComposing: false,
      );
      expect(span.toPlainText(), source,
          reason: 'Highlighter must preserve exact text for $file');
      expect(_spanHasRedWavyUnderline(span), isFalse,
          reason: 'Valid $file must not render red wavy underlines');
      ctrl.dispose();
    }

    // Real JSON validator catches broken JSON and formats valid minified JSON
    final broken = analyzeJsonDocument('{"ok": true, "bad": }');
    expect(broken.hasErrors, isTrue);
    expect(broken.diagnostics.single.code, 'JSON01');
    expect(formatJsonDocument('{"a":1,"b":[true,null]}'),
        '{\n  "a": 1,\n  "b": [\n    true,\n    null\n  ]\n}\n');
    expect(formatJsonDocument('{bad json'), isNull);
  });

  testWidgets(
      'Quds Studio adapts editor language mode, badge, validation, and formatting across routes.quds, JSON, CSS, and QHTML in quds_med_web_server',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('multi_lang_studio_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Open quds_med_web_server from the Workspaces Tree
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final webTile = find.byKey(const Key('tree_workspace_quds_med_web_server'));
    await tester.scrollUntilVisible(
      webTile,
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('examples_tree_list')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(webTile);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // Switch to Project tab in Inspector so workspace file tree is visible
    final projTab = find.byKey(const Key('inspector_project_tab'));
    await tester.ensureVisible(projTab);
    await tester.tap(projTab);
    await tester.pump(const Duration(milliseconds: 400));

    // 1. Open routes.quds -> QUDS mode, 0 errors ("سليم")
    final routesRow = find.byKey(const Key('ws_file_routes.quds'));
    await tester.ensureVisible(routesRow);
    await tester.tap(routesRow);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byKey(const Key('editor_language_badge')),
        matching: find.text('QUDS'),
      ),
      findsOneWidget,
    );
    expect(find.text('سليم'), findsOneWidget);
    expect(find.textContaining('خطأ'), findsNothing);

    // 2. Open assets/clinic_config.json -> JSON mode, 0 errors, no comment button, Format works
    final jsonRow = find.byKey(const Key('ws_file_assets/clinic_config.json'));
    await tester.ensureVisible(jsonRow);
    await tester.tap(jsonRow);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byKey(const Key('editor_language_badge')),
        matching: find.text('JSON'),
      ),
      findsOneWidget,
    );
    expect(find.text('محرر JSON'), findsOneWidget);
    expect(find.text('سليم'), findsOneWidget);
    expect(find.byKey(const Key('btn_toggle_comment')), findsNothing);
    expect(find.byKey(const Key('btn_format_code')), findsOneWidget);

    // Format minified valid JSON inside the editor
    final codeField = find.byKey(const Key('quds_code_textfield'));
    await tester.enterText(codeField, '{"clinic":"Quds","beds":24}');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('سليم'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_format_code')));
    await tester.pump(const Duration(milliseconds: 200));
    final tfAfterFmt = tester.widget<TextField>(codeField);
    expect(tfAfterFmt.controller!.text, contains('  "clinic": "Quds"'));

    // Enter invalid JSON -> real JSON01 diagnostic appears!
    await tester.enterText(codeField, '{"clinic": }');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('1 خطأ'), findsOneWidget);
    expect(find.textContaining('JSON01'), findsOneWidget);

    // 3. Open public/css/portal.css -> CSS mode, 0 errors
    final cssRow = find.byKey(const Key('ws_file_public/css/portal.css'));
    await tester.ensureVisible(cssRow);
    await tester.tap(cssRow);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byKey(const Key('editor_language_badge')),
        matching: find.text('CSS'),
      ),
      findsOneWidget,
    );
    expect(find.text('سليم'), findsOneWidget);
    expect(find.byKey(const Key('btn_format_code')), findsNothing);

    // 4. Open app/index.qhtml -> QHTML mode, 0 errors
    final qhtmlRow = find.byKey(const Key('ws_file_app/index.qhtml'));
    await tester.ensureVisible(qhtmlRow);
    await tester.tap(qhtmlRow);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byKey(const Key('editor_language_badge')),
        matching: find.text('QHTML'),
      ),
      findsOneWidget,
    );
    expect(find.text('سليم'), findsOneWidget);
  });

  test(
      'All 103 Studio projects & 347 presets only access real exported members on imported built-in modules (zero hidden R100 errors)',
      () async {
    const uris = [
      'dart:math',
      'dart:convert',
      'dart:typed_data',
      'quds:math',
      'quds:viz',
      'quds:physics',
      'quds:engine3d',
      'quds:audio',
      'quds:decorators',
      'quds:data',
      'quds:pen',
      'quds:assets',
    ];
    final builtInExports = <String, Set<String>>{};
    for (final uri in uris) {
      final probeSess = QudsSession(
        policy: QudsExecutionPolicy.standard(maxSteps: 400000),
      );
      final r = await probeSess.run('use $uri as m\nm');
      if (r.succeeded && r.value is QudsNamespace) {
        builtInExports[uri] = (r.value as QudsNamespace).members.keys.toSet();
      }
      await probeSess.dispose();
    }
    expect(builtInExports['dart:math'], isNotNull);
    expect(builtInExports['quds:math'], isNotNull);

    final failures = <String>[];

    void auditSource(String tag, String source) {
      final tokens = const quds_ast.Lexer().tokenize(source, file: tag);
      final program = quds_ast.Parser(tokens).parse();
      final aliases = <String, String>{};
      final shadowedNames = <String>{};
      for (final stmt in program.statements) {
        if (stmt is quds_ast.ImportDeclaration && stmt.prefix != null) {
          if (builtInExports.containsKey(stmt.uri)) {
            aliases[stmt.prefix!] = stmt.uri;
          }
        }
      }
      if (aliases.isEmpty) return;

      // Collect any parameter/binding names that intentionally shadow an alias
      walkAst(program, (node) {
        if (node is quds_ast.Binding && aliases.containsKey(node.name)) {
          shadowedNames.add(node.name);
        } else if (node is quds_ast.FunctionDeclaration) {
          for (final p in node.parameters) {
            if (aliases.containsKey(p.name)) shadowedNames.add(p.name);
          }
        }
      });

      walkAst(program, (node) {
        if (node is quds_ast.MemberAccess &&
            node.object is quds_ast.Identifier) {
          final name = (node.object as quds_ast.Identifier).name;
          if (!shadowedNames.contains(name) && aliases.containsKey(name)) {
            final uri = aliases[name]!;
            final allowed = builtInExports[uri]!;
            if (!allowed.contains(node.name)) {
              failures.add(
                '$tag:L${node.span.line}: `$name.${node.name}` is NOT exported by `$uri`',
              );
            }
          }
        }
      });
    }

    for (final tpl in studioProjectTemplates) {
      final ws = tpl.builder();
      for (final path in ws.listFiles()) {
        if (!path.endsWith('.quds')) continue;
        final content = ws.readFile(path);
        if (content != null) auditSource('${tpl.id}/$path', content);
      }
    }
    for (final preset in studioPresets) {
      auditSource('preset:${preset.id}', preset.code);
    }

    expect(
      failures,
      isEmpty,
      reason:
          'Found ${failures.length} missing built-in module member accesses:\n${failures.join('\n')}',
    );
  });
}
