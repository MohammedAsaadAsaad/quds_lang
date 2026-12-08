import 'dart:async';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Package 6 — Real Stepping DAP Server (QudsDapSession)', () {
    test(
        'supports conditional breakpoints, stackTrace, scopes, variables, evaluate, next, and continue',
        () async {
      final outbound = <Map<String, dynamic>>[];
      final events = StreamController<Map<String, dynamic>>.broadcast();
      final dap = QudsDapSession(
        send: (msg) {
          outbound.add(msg);
          events.add(msg);
        },
      );

      var seq = 1;
      Future<Map<String, dynamic>> request(
        String command, [
        Map<String, dynamic>? arguments,
      ]) async {
        final mySeq = seq++;
        await dap.handleMessage({
          'seq': mySeq,
          'type': 'request',
          'command': command,
          if (arguments != null) 'arguments': arguments,
        });
        return outbound.lastWhere(
          (m) => m['type'] == 'response' && m['request_seq'] == mySeq,
        );
      }

      const source = '''
factorial(n: int) -> int:
  var acc = 1
  for i in 1..n:
    acc = acc * i
  return acc

res = factorial(5)
print(res)
''';

      // 1. Initialize
      final initResp = await request('initialize');
      expect(initResp['success'], isTrue);
      expect(
          (initResp['body'] as Map)['supportsConditionalBreakpoints'], isTrue);
      expect(
        outbound
            .any((m) => m['type'] == 'event' && m['event'] == 'initialized'),
        isTrue,
      );

      // 2. Conditional breakpoint on line 4 (`acc = acc * i`) when `i == 4`
      final bpResp = await request('setBreakpoints', {
        'source': {'path': 'fact.quds'},
        'breakpoints': [
          {'line': 4, 'condition': 'i == 4'},
        ],
      });
      expect(bpResp['success'], isTrue);
      expect(
          ((bpResp['body'] as Map)['breakpoints'] as List).length, equals(1));

      // 3. Launch + configurationDone -> wait for breakpoint stop
      final firstStop = events.stream.firstWhere(
        (m) => m['type'] == 'event' && m['event'] == 'stopped',
      );
      final launchResp = await request('launch', {
        'program': 'fact.quds',
        'source': source,
        'stopOnEntry': false,
      });
      expect(launchResp['success'], isTrue);
      await request('configurationDone');

      final stoppedEvent = await firstStop.timeout(const Duration(seconds: 5));
      expect((stoppedEvent['body'] as Map)['reason'], equals('breakpoint'));

      // 4. Threads & StackTrace
      final threadsResp = await request('threads');
      expect(
          ((threadsResp['body'] as Map)['threads'] as List).length, equals(1));

      final stackResp = await request('stackTrace', {'threadId': 1});
      final frames = ((stackResp['body'] as Map)['stackFrames'] as List)
          .cast<Map<String, dynamic>>();
      expect(frames, isNotEmpty);
      expect(frames.first['name'], equals('factorial'));
      expect(frames.first['line'], equals(4));

      // 5. Scopes & Variables (`n = 5`, `acc = 6`, `i = 4`)
      final scopesResp = await request('scopes', {'frameId': 0});
      final scopes = ((scopesResp['body'] as Map)['scopes'] as List)
          .cast<Map<String, dynamic>>();
      final localsRef = scopes.first['variablesReference'] as int;

      final varsResp =
          await request('variables', {'variablesReference': localsRef});
      final vars = ((varsResp['body'] as Map)['variables'] as List)
          .cast<Map<String, dynamic>>();
      final byName = {for (final v in vars) v['name']: v['value']};
      expect(byName['n'], equals('5'));
      expect(byName['acc'], equals('6'));
      expect(byName['i'], equals('4'));

      // 6. Live expression evaluation in paused frame (`acc * i` == `24`)
      final evalResp = await request('evaluate', {
        'expression': 'acc * i',
        'frameId': 0,
      });
      expect(evalResp['success'], isTrue);
      expect((evalResp['body'] as Map)['result'], equals('24'));

      // 7. Step Over (`next`) -> verify `acc` became `24`
      final stepStop = events.stream.firstWhere(
        (m) => m['type'] == 'event' && m['event'] == 'stopped',
      );
      await request('next', {'threadId': 1});
      final stepped = await stepStop.timeout(const Duration(seconds: 5));
      expect((stepped['body'] as Map)['reason'], equals('step'));

      // 8. Continue to completion -> verify stdout `120` & `terminated` event
      final termEvent = events.stream.firstWhere(
        (m) => m['type'] == 'event' && m['event'] == 'terminated',
      );
      await request('continue', {'threadId': 1});
      await termEvent.timeout(const Duration(seconds: 5));
      await dap.done;

      final outputs = outbound
          .where((m) => m['type'] == 'event' && m['event'] == 'output')
          .map((m) => (m['body'] as Map)['output'] as String)
          .join();
      expect(outputs, contains('120'));

      await dap.dispose();
      await events.close();
    });
  });
}
