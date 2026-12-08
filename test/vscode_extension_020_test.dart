import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  group('Point 8 — VS Code extension 0.2.0 (Quds 1.3/1.4 grammar & commands)',
      () {
    test('package.json is 0.2.0 and declares lintFix, audit & profile commands',
        () {
      final pkg = jsonDecode(
        File('editors/vscode/package.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(pkg['version'], equals('0.2.0'));

      final contributes = pkg['contributes'] as Map<String, Object?>;
      final commands = (contributes['commands'] as List)
          .cast<Map<String, Object?>>()
          .map((c) => c['command'])
          .toSet();
      expect(commands,
          containsAll(['quds.lintFix', 'quds.audit', 'quds.profile']));

      final menus = contributes['menus'] as Map<String, Object?>;
      final ctxCmds = (menus['editor/context'] as List)
          .cast<Map<String, Object?>>()
          .map((c) => c['command'])
          .toSet();
      expect(
          ctxCmds, containsAll(['quds.lintFix', 'quds.audit', 'quds.profile']));
    });

    test('TextMate grammar highlights Quds 1.3/1.4 constructs cleanly', () {
      final raw = File('editors/vscode/syntaxes/quds.tmLanguage.json')
          .readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, Object?>;
      expect(decoded['scopeName'], equals('source.quds'));
      for (final token in [
        'quds:',
        'missing',
        'present',
        'elif',
        'guard',
        r'to\\?',
        'Optional',
        'Pattern',
        'RegExp',
        'entity.name.tag.decorator.quds',
      ]) {
        expect(raw, contains(token),
            reason: 'Missing TextMate rule for $token');
      }
    });

    test('extension.js passes node --check and registers 0.2.0 commands',
        () async {
      final extJs = File('editors/vscode/extension.js').readAsStringSync();
      expect(extJs, contains("'quds.lintFix'"));
      expect(extJs, contains("'quds.audit'"));
      expect(extJs, contains("runTool('profile', uri)"));
      expect(extJs, contains("runTool('lint', uri, ['--fix'])"));

      final node =
          await Process.run('node', ['--check', 'editors/vscode/extension.js']);
      expect(node.exitCode, equals(0), reason: '${node.stderr}');

      final readme = File('README.md').readAsStringSync();
      expect(readme, contains('releases/download/v0.2.0/quds-0.2.0.vsix'));
    });
  });
}
