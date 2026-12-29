import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('quds:lan general-purpose offline LAN/Hotspot module', () {
    test('two pure Quds sessions host, connect over localhost WebSocket, send/broadcast & poll', () async {
      final hostSession = QudsSession(policy: QudsExecutionPolicy.scientific());
      final clientSession = QudsSession(policy: QudsExecutionPolicy.scientific());

      try {
        final hostRes = await hostSession.run('''
use quds:lan as lan
info = await lan.host(appId: "test.lan.chat", roomName: "Test Room", hostName: "Alice", maxPeers: 4, port: 0, discovery: false)
info
''');
        expect(hostRes.succeeded, isTrue, reason: '${hostRes.error}');
        final hostInfo = hostRes.value as Map;
        expect(hostInfo['ok'], isTrue);
        final port = (hostInfo['port'] as num).toInt();
        expect(port, greaterThan(0));

        final clientRes = await clientSession.run('''
use quds:lan as lan
connected = await lan.connect(ip: "127.0.0.1", port: $port)
msg = map:
  "kind": "hello"
  "user": "Bob"
sent = lan.send(data: msg)
[connected, sent]
''');
        expect(clientRes.succeeded, isTrue, reason: '${clientRes.error}');
        expect(clientRes.value, equals([true, true]));

        await Future<void>.delayed(const Duration(milliseconds: 120));

        // Host polls peer_joined + message and replies privately to peerId!
        final hostPoll = await hostSession.run('''
use quds:lan as lan
evs = lan.poll()
var joinedId = ""
var helloUser = ""
for ev in evs:
  if ev["type"] == "peer_joined":
    joinedId = "{ev['peerId']}"
  if ev["type"] == "message":
    d = ev["data"]
    helloUser = "{d['user']}"
    reply = map:
      "kind": "welcome"
      "secret": "PRIVATE_FOR_BOB"
    lan.send(peerId: "{ev['peerId']}", data: reply)
[joinedId.isNotEmpty, helloUser]
''');
        expect(hostPoll.succeeded, isTrue, reason: '${hostPoll.error}');
        expect(hostPoll.value, equals([true, 'Bob']));

        await Future<void>.delayed(const Duration(milliseconds: 120));

        // Client receives private welcome message!
        final clientPoll = await clientSession.run('''
use quds:lan as lan
evs = lan.poll()
var secret = ""
for ev in evs:
  if ev["type"] == "message":
    d = ev["data"]
    secret = "{d['secret']}"
secret
''');
        expect(clientPoll.succeeded, isTrue, reason: '${clientPoll.error}');
        expect(clientPoll.value, equals('PRIVATE_FOR_BOB'));
      } finally {
        await clientSession.run('use quds:lan as lan\nawait lan.stop()');
        await hostSession.run('use quds:lan as lan\nawait lan.stop()');
      }
    });
  });
}
