import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group('Dart & Flutter interop ergonomics', () {
    late Directory temp;
    late File appMain;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('quds_interop_ergonomics_');

      // Package 1: ui_kit (simulating Flutter's foundation + widgets + ui typedefs)
      final uiKit = Directory('${temp.path}/ui_kit')
        ..createSync(recursive: true);
      File('${uiKit.path}/pubspec.yaml').writeAsStringSync('''
name: ui_kit
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${uiKit.path}/lib').createSync(recursive: true);
      File('${uiKit.path}/lib/ui_kit.dart').writeAsStringSync('''
typedef VoidCallback = void Function();
typedef ValueChanged<T> = void Function(T value);
typedef StateSetter = void Function(VoidCallback fn);

class Notifier {
  final List<VoidCallback> _listeners = [];
  bool disposed = false;

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
  void notifyListeners() {
    for (final l in List<VoidCallback>.of(_listeners)) {
      l();
    }
  }

  void dispose() {
    disposed = true;
    _listeners.clear();
  }
}

class ValueHolder<T> extends Notifier {
  ValueHolder(this._value);
  T _value;
  T get value => _value;
  set value(T next) {
    _value = next;
    notifyListeners();
  }
}

class TextController extends ValueHolder<String> {
  TextController({String? text}) : super(text ?? '');

  String get text => value;
  set text(String next) => value = next;

  int get selectionOffset => value.length;
}

Future<T?> showSheet<T>(VoidCallback onOpen) async {
  onOpen();
  return null;
}

Future<T?> showPrompt<T>({required String title, required T value}) async {
  return title.isNotEmpty ? value : null;
}
''');

      // Package 2: editor_pkg (imports ui_kit WITHOUT re-exporting it — exact quds_studio pattern!)
      final editorPkg = Directory('${temp.path}/editor_pkg')
        ..createSync(recursive: true);
      File('${editorPkg.path}/pubspec.yaml').writeAsStringSync('''
name: editor_pkg
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${editorPkg.path}/lib').createSync(recursive: true);
      File('${editorPkg.path}/lib/editor_pkg.dart').writeAsStringSync('''
import 'package:ui_kit/ui_kit.dart';

class SyntaxController extends TextController {
  SyntaxController({
    super.text,
    required this.language,
  });

  String language;
}

class EditorView {
  EditorView({
    required this.controller,
    required this.onFormat,
    required this.onChanged,
  });

  final SyntaxController controller;
  final VoidCallback onFormat;
  final ValueChanged<String> onChanged;

  void triggerAll(String next) {
    onFormat();
    onChanged(next);
  }
}
''');

      // Consumer Quds app
      final appDir = Directory('${temp.path}/app')..createSync(recursive: true);
      File('${appDir.path}/pubspec.yaml').writeAsStringSync('''
name: app
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      File('${appDir.path}/quds.yaml').writeAsStringSync('''
language: "1.2"
name: app
''');
      Directory('${appDir.path}/.dart_tool').createSync(recursive: true);
      File('${appDir.path}/.dart_tool/package_config.json').writeAsStringSync(
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'app',
              'rootUri': '../',
              'packageUri': 'lib/',
              'languageVersion': '3.3',
            },
            {
              'name': 'ui_kit',
              'rootUri': uiKit.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.3',
            },
            {
              'name': 'editor_pkg',
              'rootUri': editorPkg.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.3',
            },
          ],
        }),
      );
      Directory('${appDir.path}/lib').createSync(recursive: true);
      appMain = File('${appDir.path}/lib/main.quds');
    });

    tearDown(() => temp.deleteSync(recursive: true));

    test(
        'inherits transitive Dart supertype members, resolves super.param, and expands cross-package typedefs seamlessly',
        () {
      const source = '''
use package:ui_kit/ui_kit.dart
use package:editor_pkg/editor_pkg.dart

class ActionButton:
  onTap: VoidCallback required
  onChanged: ValueChanged<String> required
  onSheet: StateSetter? = null

  press(msg: String) -> void:
    onTap()
    onChanged(msg)
    s = onSheet
    if s != null:
      inner = () -> :
        onChanged("sheet")
      s(inner)

class _PanelState:
  var _count: int = 0
  var _log: List<String> = []
  _ctrl: SyntaxController = SyntaxController(text: "init", language: "quds")

  run() -> String:
    onEdit = () -> :
      _count += 1
    _ctrl.addListener(onEdit)
    _ctrl.text = "hello"
    _ctrl.value = "world"
    len = _ctrl.selectionOffset
    _ctrl.removeListener(onEdit)

    onFmt = () -> :
      _log.add("fmt")
    onCh = (v: String) -> :
      _log.add(v)

    view = EditorView(
      controller: _ctrl,
      onFormat: onFmt,
      onChanged: onCh,
    )
    view.triggerAll("edited")

    sheetSetter = (fn: VoidCallback) -> :
      fn()
    btn = ActionButton(
      onTap: onFmt,
      onChanged: onCh,
      onSheet: sheetSetter,
    )
    btn.press("clicked")
    _ctrl.dispose()
    return "{_ctrl.text}:{len}:{_count}:{_log.join(',')}:{_ctrl.disposed}"

main() -> void:
  st = _PanelState()
  print(st.run())
''';
      appMain.writeAsStringSync(source);
      final compiled = compile(
        source,
        file: appMain.path,
        packageConfigFrom: appMain.path,
      );

      // _PanelState must NOT synthesize private named constructor parameters like `{int _count = 0}`!
      expect(compiled.dart, contains('_PanelState();'));
      expect(compiled.dart, contains('int _count = 0;'));
      expect(compiled.dart, isNot(contains('_PanelState({')));

      final outFile = File('${temp.path}/app/lib/main.dart')
        ..writeAsStringSync(compiled.dart);
      if (compiled.dart.contains('quds_readonly.dart')) {
        File('${temp.path}/app/lib/quds_readonly.dart')
            .writeAsStringSync(readonlyRuntimeSource);
      }

      // Verify generated Dart has zero compile/analyzer errors (e.g. no private_optional_parameter).
      final analyze = Process.runSync(
        Platform.resolvedExecutable,
        ['analyze', '--no-fatal-warnings', outFile.path],
        workingDirectory: '${temp.path}/app',
      );
      expect(
        analyze.exitCode,
        0,
        reason:
            'dart analyze had errors:\n${analyze.stdout}\n${analyze.stderr}',
      );
      expect(analyze.stdout as String,
          isNot(contains('private_optional_parameter')));
      expect(
          analyze.stdout as String, isNot(contains('experiment_not_enabled')));

      // Execute compiled Dart on Dart VM and verify exact runtime behavior!
      final run = Process.runSync(
        Platform.resolvedExecutable,
        [
          '--packages=${temp.path}/app/.dart_tool/package_config.json',
          outFile.path,
        ],
      );
      expect(
        run.exitCode,
        0,
        reason: 'dart run failed:\n${run.stdout}\n${run.stderr}',
      );
      expect(
        (run.stdout as String).trim(),
        'world:5:2:fmt,edited,fmt,clicked,sheet:true',
      );
    });

    test('super.text rejects incompatible argument type statically', () {
      const badSource = '''
use package:editor_pkg/editor_pkg.dart

main() -> void:
  c = SyntaxController(text: 123, language: "quds")
  print(c.language)
''';
      appMain.writeAsStringSync(badSource);
      expect(
        () => compile(
          badSource,
          file: appMain.path,
          packageConfigFrom: appMain.path,
        ),
        throwsA(
          isA<CompilerException>().having(
            (e) => e.message,
            'message',
            contains('String?'),
          ),
        ),
      );
    });

    test(
        'instantiating Future<T?> with <void> emits valid Dart without void? or NullableGuard<void>',
        () {
      const source = '''
use package:ui_kit/ui_kit.dart

class SheetState:
  var opened: bool = false

  openNow() async -> Future<void>:
    cb = () -> :
      opened = true
    await showSheet<void>(cb)

isOpened(s: readonly SheetState) -> bool:
  return s.opened

main() async -> Future<void>:
  s = SheetState()
  await s.openNow()
  print("opened={isOpened(s)}")
''';
      appMain.writeAsStringSync(source);
      final compiled = compile(
        source,
        file: appMain.path,
        packageConfigFrom: appMain.path,
      );

      expect(compiled.dart, isNot(contains('void?')));
      expect(compiled.dart, isNot(contains('NullableGuard<void>')));

      final outFile = File('${temp.path}/app/lib/main_void_future.dart')
        ..writeAsStringSync(compiled.dart);
      if (compiled.dart.contains('quds_readonly.dart')) {
        File('${temp.path}/app/lib/quds_readonly.dart')
            .writeAsStringSync(readonlyRuntimeSource);
      }

      final analyze = Process.runSync(
        Platform.resolvedExecutable,
        ['analyze', '--no-fatal-warnings', outFile.path],
        workingDirectory: '${temp.path}/app',
      );
      expect(
        analyze.exitCode,
        0,
        reason:
            'dart analyze had errors:\n${analyze.stdout}\n${analyze.stderr}',
      );

      final run = Process.runSync(
        Platform.resolvedExecutable,
        [
          '--packages=${temp.path}/app/.dart_tool/package_config.json',
          outFile.path,
        ],
      );
      expect(
        run.exitCode,
        0,
        reason: 'dart run failed:\n${run.stdout}\n${run.stderr}',
      );
      expect((run.stdout as String).trim(), 'opened=true');
    });

    test(
        'await on an indented colon-block call awaits the call result, not the callee tear-off',
        () {
      const source = '''
use package:ui_kit/ui_kit.dart

main() async -> Future<void>:
  picked = await showPrompt<String>:
    title: "Create"
    value: "hello.quds"
  if picked != null and picked.isNotEmpty:
    print("picked={picked}")
''';
      appMain.writeAsStringSync(source);
      final compiled = compile(
        source,
        file: appMain.path,
        packageConfigFrom: appMain.path,
      );

      final outFile = File('${temp.path}/app/lib/main_await_block.dart')
        ..writeAsStringSync(compiled.dart);
      if (compiled.dart.contains('quds_readonly.dart')) {
        File('${temp.path}/app/lib/quds_readonly.dart')
            .writeAsStringSync(readonlyRuntimeSource);
      }

      final analyze = Process.runSync(
        Platform.resolvedExecutable,
        ['analyze', '--no-fatal-warnings', outFile.path],
        workingDirectory: '${temp.path}/app',
      );
      expect(
        analyze.exitCode,
        0,
        reason:
            'dart analyze had errors:\n${analyze.stdout}\n${analyze.stderr}',
      );

      final run = Process.runSync(
        Platform.resolvedExecutable,
        [
          '--packages=${temp.path}/app/.dart_tool/package_config.json',
          outFile.path,
        ],
      );
      expect(
        run.exitCode,
        0,
        reason: 'dart run failed:\n${run.stdout}\n${run.stderr}',
      );
      expect((run.stdout as String).trim(), 'picked=hello.quds');
    });
  });
}
