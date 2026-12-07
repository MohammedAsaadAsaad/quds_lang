import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'dart:io ProcessResult untyped final stdout/stderr fields resolve cleanly',
      () {
    const source = '''
use dart:io

readVersion() -> String:
  res = Process.runSync("dart", ["--version"])
  out = "{res.stdout}".trim()
  err = "{res.stderr}".trim()
  return out if out.isNotEmpty else err
''';
    final compilation = compile(source, file: 'process_result_test.quds');
    expect(compilation.dart, contains('.stdout'));
    expect(compilation.dart, contains('.stderr'));
  });
}
