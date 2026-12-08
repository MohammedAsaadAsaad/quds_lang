import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/web_dart_preview.dart';
import 'package:quds/src/readonly_runtime_source.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Interface delegation (implements ... by) and primary constructor shorthand',
      () {
    test('quds test passes test/quds148_interface_delegation_shorthand.quds',
        () {
      final result = Process.runSync(
        Platform.resolvedExecutable,
        [
          'run',
          'bin/quds.dart',
          'test',
          'test/quds148_interface_delegation_shorthand.quds'
        ],
      );
      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect(
        result.stdout.toString(),
        contains('ok primary constructor shorthand with implements by'),
      );
      expect(
        result.stdout.toString(),
        contains('ok generic interface and generic method delegation'),
      );
    });

    test('interpreter and compiled Dart agree on implements by delegation',
        () async {
      const source = '''
interface BaseRepo:
  name: String
  count() -> int = 0

interface UserRepo extends BaseRepo:
  findById(id: int) -> String? = null
  save(id: int, value: String) -> void:
    return
  property label: String:
    get = ""
    set(v):
      return

class MemoryRepo implements UserRepo:
  name: String
  var _label: String = "init"
  items: Map<int, String>

  property label: String:
    get = _label
    set(v):
      _label = v

  count() -> int = items.length

  findById(id: int) -> String? = items[id]

  save(id: int, value: String) -> void:
    items[id] = value

class CachedRepo(inner: UserRepo) implements UserRepo by inner:
  findById(id: int) -> String?:
    if id == 99:
      return "Cached"
    return inner.findById(id)

class ProxyRepo(inner: UserRepo) implements UserRepo by inner

interface Reader:
  read() -> String = ""

interface Writer:
  write(text: String) -> String = ""

class MemReader(data: String) implements Reader:
  read() -> String = data

class MemWriter(tag: String) implements Writer:
  write(text: String) -> String = "{tag}:{text}"

class RWProxy(r: Reader, w: Writer) implements Reader by r, Writer by w

main():
  seed: Map<int, String> = map:
    1: "Ahmad"
  mem = MemoryRepo(name: "main", items: seed)
  repo = CachedRepo(mem)
  repo.save(2, "Layla")
  repo.label = "v2"
  proxy = ProxyRepo(mem)
  rw = RWProxy(MemReader("hi"), MemWriter("OK"))
  print "{repo.name}:{repo.count()}:{repo.findById(99)}:{repo.findById(2)}:{repo.label}"
  print "{proxy.name}:{proxy.findById(1)}:{rw.read()}:{rw.write("go")}"
''';

      // 1. Interpreter
      final session = QudsSession();
      final interp = await session.run('$source\nmain()\n');
      expect(interp.succeeded, isTrue, reason: '${interp.error}');
      final interpOut = interp.printedLines.join('\n').trim();

      // 2. Compiled Dart
      final built = compile(source, file: 'delegation_parity.quds');
      final tmp = await Directory.systemTemp.createTemp('quds_delegation_');
      try {
        await File('${tmp.path}/quds_readonly.dart')
            .writeAsString(readonlyRuntimeSource);
        final mainFile = File('${tmp.path}/main.dart');
        await mainFile.writeAsString(built.dart);
        final run = await Process.run(
          Platform.resolvedExecutable,
          ['run', mainFile.path],
        );
        expect(run.exitCode, 0, reason: 'stderr:\n${run.stderr}');
        final dartOut = (run.stdout as String).trim();
        expect(interpOut, equals(dartOut));
        expect(
          interpOut,
          equals('main:2:Cached:Layla:v2\nmain:Ahmad:hi:OK:go'),
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('formatter and web_dart_preview handle primary ctor implements by',
        () {
      const source = '''
interface UserRepo:
  findById(id: int) -> String? = null

class CachedRepo(inner: UserRepo) implements UserRepo by inner:
  findById(id: int) -> String? = inner.findById(id)
''';
      final formatted = formatQuds(source);
      expect(
        formatted,
        contains(
            'class CachedRepo(inner: UserRepo) implements UserRepo by inner:'),
      );
      final preview = previewQudsAsDart(source);
      expect(
          preview.dartCode, contains('class CachedRepo implements UserRepo'));
      expect(preview.dartCode, contains('// Delegates UserRepo to inner'));
    });
  });
}
