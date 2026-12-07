import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 6 — Safe Policy-Gated Native FFI Bridge (quds:ffi)', () {
    test(
        'default policy denies importing quds:ffi with QudsPolicyViolationException',
        () async {
      const source = '''
use "quds:ffi" as ffi
print(ffi.isSupported())
''';
      final session = QudsSession();
      final res = await session.run(source);
      expect(res.succeeded, isFalse);
      expect(res.error, isA<QudsPolicyViolationException>());
      await session.dispose();
    });

    test(
        'explicitly granted allowFfi invokes real native libm C symbols and enforces library allowlist',
        () async {
      final libm = Platform.isLinux
          ? 'libm.so.6'
          : Platform.isMacOS
              ? '/usr/lib/libSystem.B.dylib'
              : 'msvcrt.dll';

      final policy = QudsExecutionPolicy.standard(
        allowFfi: true,
        allowedFfiLibraries: {libm},
      );
      final session = QudsSession(policy: policy);

      final res = await session.run('''
use "quds:ffi" as ffi
supported = ffi.isSupported()
h = ffi.open("$libm")
c0 = ffi.callDouble1(h, "cos", 0.0)
s144 = ffi.callDouble1(h, "sqrt", 144.0)
p10 = ffi.callDouble2(h, "pow", 2.0, 10.0)
ffi.close(h)
print("{supported},{c0},{s144},{p10}")
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.printedLines, ['true,1.0,12.0,1024.0']);

      // Opening a library outside allowedFfiLibraries must be blocked
      final blocked = await session.run('''
use "quds:ffi" as ffi
ffi.open("libc.so.6")
''');
      expect(blocked.succeeded, isFalse);
      expect(blocked.error, isA<QudsPolicyViolationException>());
      await session.dispose();
    });
  });
}
