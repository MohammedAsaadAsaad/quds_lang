import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'DartEmitter handles bare imported Dart class type checks (if x is File:)',
      () {
    const source = '''
use dart:io

describe(entity: FileSystemEntity) -> String:
  if entity is File:
    return "file:{entity.path}"
  else if entity is Directory:
    return "dir:{entity.path}"
  return "other"
''';
    final result = compile(source, file: 'type_check.quds');
    expect(result.dart, contains('is File'));
    expect(result.dart, contains('is Directory'));
  });
}
