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

    test('supports Dart/Flutter interop named-argument labels like type:', () {
      const source = '''
use package:quds/interpreter.dart

main() -> void:
  a = QudsWidgetPropSpec(name: "x", type: "bool")
  b = QudsWidgetPropSpec:
    name: "y"
    type: "double"
  print("{a.name}:{a.type}|{b.name}:{b.type}")
''';
      final compiled = compile(source, file: 'interop_named_type.quds');
      expect(compiled.dart, contains('name: "x", type: "bool"'));
      expect(compiled.dart, contains('name: "y", type: "double"'));
      expect(compiled.dart, contains('.type'));
    });

    test('supports external Dart/Flutter mixins in class with clauses', () {
      const source = '''
use dart:collection

class _DemoList extends Object with ListMixin<int>:
  var _items: List<int> = [1, 2, 3]

  @override
  property length: int:
    get = _items.length
    set(v):
      _items.length = v

  @override
  operator [](index: int) -> int = _items[index]

  @override
  operator []=(index: int, value: int) -> void:
    _items[index] = value

main() -> void:
  d = _DemoList()
  asList: List<int> = d
  print("{d.first}:{asList.last}")
''';
      final compiled = compile(source, file: 'interop_mixin.quds');
      expect(compiled.dart, contains('with ListBase<int>'));
    });

    test(
        'resolves Dart 3.11+ private named parameters (this._foo) as public named args',
        () {
      final temp = Directory.systemTemp.createTempSync('quds_priv_named_');
      addTearDown(() => temp.deleteSync(recursive: true));

      final pkgDir = Directory('${temp.path}/pkg')..createSync(recursive: true);
      File('${pkgDir.path}/pubspec.yaml').writeAsStringSync('''
name: fake_paint
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${pkgDir.path}/lib').createSync(recursive: true);
      File('${pkgDir.path}/lib/painter.dart').writeAsStringSync('''
class FakeTextPainter {
  FakeTextPainter({this._textDirection, this._maxLines = 1});
  final String? _textDirection;
  final int _maxLines;
  String describe() => '\$_textDirection:\$_maxLines';
}
''');
      final appDir = Directory('${temp.path}/app')..createSync(recursive: true);
      File('${appDir.path}/pubspec.yaml').writeAsStringSync('''
name: app
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${appDir.path}/.dart_tool').createSync(recursive: true);
      Directory('${appDir.path}/lib').createSync(recursive: true);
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
              'name': 'fake_paint',
              'rootUri': pkgDir.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.3',
            },
          ],
        }),
      );
      final appFile = File('${appDir.path}/lib/main.quds');
      const source = '''
use package:fake_paint/painter.dart

main() -> void:
  p = FakeTextPainter(textDirection: "ltr", maxLines: 2)
  print(p.describe())
''';
      appFile.writeAsStringSync(source);
      final compiled = compile(
        source,
        file: appFile.path,
        packageConfigFrom: appFile.path,
      );
      expect(compiled.dart, contains('textDirection: "ltr"'));
      expect(compiled.dart, contains('maxLines: 2'));
    });

    test(
        'allows Future<T> to pass into dart:async unawaited(Future<void>?) cleanly',
        () {
      const source = '''
use dart:async

compute() -> Future<int>:
  return Future.value(42)

main() -> void:
  unawaited(compute())
''';
      final compiled = compile(source, file: 'interop_unawaited.quds');
      expect(compiled.dart, contains('unawaited('));
    });

    test(
        'supports inherited writable Dart setters and @override methods with Dart named parameters',
        () {
      final temp = Directory.systemTemp.createTempSync('quds_inh_setter_');
      addTearDown(() => temp.deleteSync(recursive: true));

      final pkgDir = Directory('${temp.path}/pkg')..createSync(recursive: true);
      File('${pkgDir.path}/pubspec.yaml').writeAsStringSync('''
name: fake_ctrl
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${pkgDir.path}/lib').createSync(recursive: true);
      File('${pkgDir.path}/lib/ctrl.dart').writeAsStringSync('''
class ValueHolder<T> {
  ValueHolder(this._value);
  T _value;
  T get value => _value;
  set value(T next) {
    _value = next;
  }
}

class BaseTextController extends ValueHolder<String> {
  BaseTextController({String text = ''}) : super(text);
  @override
  set value(String next) {
    super.value = next;
  }

  String renderSpan({
    required String caption,
    String? prefix,
    required bool bold,
  }) => '\${prefix ?? ''}\$caption:\$bold:\$value';
}
''');
      final appDir = Directory('${temp.path}/app')..createSync(recursive: true);
      File('${appDir.path}/pubspec.yaml').writeAsStringSync('''
name: app
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
      Directory('${appDir.path}/.dart_tool').createSync(recursive: true);
      Directory('${appDir.path}/lib').createSync(recursive: true);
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
              'name': 'fake_ctrl',
              'rootUri': pkgDir.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.3',
            },
          ],
        }),
      );
      final appFile = File('${appDir.path}/lib/main.quds');
      const source = '''
use package:fake_ctrl/ctrl.dart

class CustomController extends BaseTextController:
  init(initial: String = "") super(text: initial)

  @override
  renderSpan(caption: String required, prefix: String? = null, bold: bool required) -> String:
    p = prefix ?? ""
    return "{p}{caption}:{bold}:{value}"

main() -> void:
  ctrl = CustomController(initial: "a")
  ctrl.value = "b"
  baseRef: BaseTextController = ctrl
  print(baseRef.renderSpan(caption: "ok", prefix: "!", bold: true))
''';
      appFile.writeAsStringSync(source);
      final compiled = compile(
        source,
        file: appFile.path,
        packageConfigFrom: appFile.path,
      );
      expect(compiled.dart, contains('required String caption'));
      expect(compiled.dart, contains('String? prefix'));
      expect(compiled.dart, contains('required bool bold'));

      final outFile = File('${appDir.path}/lib/main.dart')
        ..writeAsStringSync(compiled.dart);
      final analyze = Process.runSync(
        Platform.resolvedExecutable,
        ['analyze', '--no-fatal-warnings', outFile.path],
        workingDirectory: appDir.path,
      );
      expect(analyze.exitCode, 0,
          reason: 'dart analyze failed:\n${analyze.stdout}\n${analyze.stderr}');
      final run = Process.runSync(
        Platform.resolvedExecutable,
        [
          '--packages=${appDir.path}/.dart_tool/package_config.json',
          outFile.path,
        ],
      );
      expect(run.exitCode, 0,
          reason: 'dart run failed:\n${run.stdout}\n${run.stderr}');
      expect((run.stdout as String).trim(), '!ok:true:b');
    });
  });
}
