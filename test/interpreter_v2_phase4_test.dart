import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Point 12: In-Memory Indexed Table & Query Engine (quds:table)', () {
    test(
        'supports O(1) hash indexes, where, join, aggregate, orderBy, and compact persistence',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:table as tbl

users = tbl.create("users")
users.createIndex("id")

u1 = map:
  "id": 1
  "name": "Ahmad"
  "city": "Gaza"

u2 = map:
  "id": 2
  "name": "Lina"
  "city": "Amman"

u3 = map:
  "id": 3
  "name": "Omar"
  "city": "Gaza"

users.insertAll([u1, u2, u3])

o1 = map:
  "oid": 101
  "userId": 1
  "amount": 150.0

o2 = map:
  "oid": 102
  "userId": 3
  "amount": 250.0

o3 = map:
  "oid": 103
  "userId": 2
  "amount": 90.0

orders = tbl.create("orders", [o1, o2, o3])

// O(1) indexed lookup
found = users.findBy("id", 2)

// Relational join + city revenue aggregation + descending sort
joined = orders.join(users, "userId", "id")
byCity = joined.aggregate("city", "amount", op: "sum", as: "revenue").orderBy("revenue", desc: true)

// Compact binary persistence round-trip
b64 = users.encodeBase64()
restored = tbl.decodeBase64(b64)
restoredFound = restored.findBy("id", 3)

[found[0]["name"], users.indexHits, byCity.rows[0]["city"], byCity.rows[0]["revenue"], restored.length, restoredFound[0]["name"], restored.indexHits]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], 'Lina');
      expect(out[1], 1); // O(1) hash index hit!
      expect(out[2], 'Gaza');
      expect(out[3], closeTo(400.0, 1e-6)); // 150 + 250
      expect(out[4], 3);
      expect(out[5], 'Omar');
      expect(out[6], 1); // index preserved across persistence!
    });
  });

  group(
      'Point 13: Procedural Texture & Heightmap Shader Generator (quds:shader)',
      () {
    test(
        'generates procedural preset textures, custom Quds pixel shaders, BMP data URIs, and 3D heightmap meshes',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:shader as sh
use quds:math as m

plasma = sh.preset("plasma", 16, 16, t: 0.5)
uri = plasma.toDataUri()
px = plasma.pixelAt(8, 8)

// Custom Quds pixel shader kernel (u, v, t) -> [r, g, b]
grad = sh.render(8, 8, (u, v, t) -> [u, v, 0.5])
corner = grad.pixelAt(7, 7)

// Custom 3D heightmap -> displaced triangle mesh
hm = sh.heightmap(6, 6, (u, v, t) -> m.sin(u * 3.14159) * m.cos(v * 3.14159))
mesh = sh.toMesh(hm, 6, 6, scaleY: 2.0)

[plasma.byteLength, uri.startsWith("data:image/bmp;base64,"), px.length, corner[0], corner[1], hm.length, mesh["vertexCount"], mesh["triangleCount"]]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], 16 * 16 * 4); // 1024 RGBA bytes
      expect(out[1], isTrue);
      expect(out[2], 4);
      expect(out[3], 255); // u=1.0 -> 255
      expect(out[4], 255); // v=1.0 -> 255
      expect(out[5], 36); // 6x6 Float32Array
      expect(out[6], 36); // 36 vertices
      expect(out[7], 50); // 5x5 quads * 2 triangles = 50
    });
  });

  group(
      'Point 14: Live Capability Audit Trail & Timed / One-Time Capability Leases',
      () {
    test(
        'enforces one-time & TTL leases, records file:line audit entries, and supports instant revocation',
        () async {
      var fakeClockMicros = 1000000000;
      final audit = QudsCapabilityAuditLog(clockMicros: () => fakeClockMicros);

      final secureModule = QudsHostModuleBuilder(
        'host:vault',
        description: 'Sensitive vault operations',
      )
          .function(
            'readSecret',
            (pos, named, ctx) => 'SECRET_${pos[0]}',
            capability: 'vault.read',
          )
          .build();

      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(auditLog: audit),
        hostModules: [secureModule],
      );
      addTearDown(session.dispose);

      // 1. Denied initially (and logged in audit trail with line number!)
      final denied1 = await session.run(
        'use host:vault as v\nv.readSecret("k1")',
        file: 'app.quds',
      );
      expect(denied1.succeeded, isFalse);
      expect(audit.entries.length, 1);
      expect(audit.entries.first.allowed, isFalse);
      expect(audit.entries.first.file, 'app.quds');
      expect(audit.entries.first.line, 2);

      // 2. Grant a 1-time lease -> 1st call succeeds, 2nd call automatically denied!
      final oneTime = audit.grantLease('vault.read', maxUses: 1);
      final ok1 = await session.run(
        'use host:vault as v\nv.readSecret("k2")',
        file: 'app.quds',
      );
      expect(ok1.succeeded, isTrue, reason: '${ok1.error}');
      expect(ok1.value, 'SECRET_k2');
      expect(oneTime.remainingUses, 0);

      final denied2 = await session.run(
        'use host:vault as v\nv.readSecret("k3")',
        file: 'app.quds',
      );
      expect(denied2.succeeded, isFalse);

      // 3. Grant a 5-second timed TTL lease -> succeeds while valid, denied after expiry!
      audit.grantLease('vault.read', ttl: const Duration(seconds: 5));
      fakeClockMicros += 2 * 1000000; // +2s -> still active
      final ok2 = await session.run('use host:vault as v\nv.readSecret("k4")');
      expect(ok2.succeeded, isTrue);

      fakeClockMicros += 10 * 1000000; // +10s -> expired!
      final expired =
          await session.run('use host:vault as v\nv.readSecret("k5")');
      expect(expired.succeeded, isFalse);

      // 4. Instant revoke test
      audit.grantLease('vault.read', ttl: const Duration(minutes: 5));
      expect(audit.revokeCapability('vault.read'), 1);
      final revoked =
          await session.run('use host:vault as v\nv.readSecret("k6")');
      expect(revoked.succeeded, isFalse);

      // 5. Audit introspection from Quds code via quds:audit
      final inspect = await session.run('use quds:audit as au\nau.count()');
      expect(inspect.succeeded, isTrue);
      expect(inspect.value, 6);
    });
  });

  group('Point 15: Sandboxed AI Tool-Calling & MCP Runtime (@tool / quds:mcp)',
      () {
    test(
        'extracts @tool JSON Schema, validates argument types, enforces capabilities, and executes sandboxed calls',
        () async {
      final audit = QudsCapabilityAuditLog();
      final session = QudsSession(
        policy: QudsExecutionPolicy.standard(auditLog: audit),
      );
      addTearDown(session.dispose);

      const toolSrc = '''
@tool("Calculates total invoice with VAT", readOnly: true)
calcInvoice(subtotal: double, vatRate: double) -> double:
  return subtotal * (1.0 + vatRate)

@tool("Transfers funds", capability: "bank.transfer", readOnly: false)
transferFunds(amount: double, target: String) -> String:
  return "SENT:" + "{amount}:" + target
''';
      final init = await session.run(toolSrc, file: 'tools.quds');
      expect(init.succeeded, isTrue, reason: '${init.error}');

      final registered =
          session.registerAnnotatedMcpTools(toolSrc, file: 'tools.quds');
      expect(registered.length, 2);

      // Inspect generated MCP JSON Schema
      final schemas = session.mcpRegistry.listToolSchemas();
      final invSchema = schemas.firstWhere((s) => s['name'] == 'calcInvoice');
      final inputSchema = invSchema['inputSchema'] as Map<String, Object?>;
      expect(inputSchema['required'], ['subtotal', 'vatRate']);

      // Call via quds:mcp: 1) Valid call, 2) Bad argument type rejected, 3) Unprivileged capability rejected, 4) Granted lease succeeds!
      final r1 = await session.run('''
use quds:mcp as mcp

a1 = map:
  "subtotal": 200.0
  "vatRate": 0.15

a2 = map:
  "subtotal": "NOT_A_NUMBER"
  "vatRate": 0.15

a3 = map:
  "amount": 50.0
  "target": "ACC-9"

okCall = mcp.call("calcInvoice", a1)
badType = mcp.call("calcInvoice", a2)
deniedCap = mcp.call("transferFunds", a3)
[okCall["isError"], okCall["structuredContent"], badType["isError"], deniedCap["isError"], deniedCap["capabilityDenied"]]
''');
      expect(r1.succeeded, isTrue, reason: '${r1.error}');
      final out = r1.value as List;
      expect(out[0], isFalse);
      expect(out[1], closeTo(230.0, 1e-6));
      expect(out[2], isTrue); // strict type check caught "NOT_A_NUMBER"!
      expect(out[3], isTrue); // capability guard blocked bank.transfer!
      expect(out[4], 'bank.transfer');

      // Now grant a 1-time lease for bank.transfer and retry!
      audit.grantLease('bank.transfer', maxUses: 1);
      final r2 = await session.run('''
use quds:mcp as mcp
args = map:
  "amount": 50.0
  "target": "ACC-9"
res = mcp.call("transferFunds", args)
[res["isError"], res["structuredContent"], mcp.history().length]
''');
      expect(r2.succeeded, isTrue, reason: '${r2.error}');
      final out2 = r2.value as List;
      expect(out2[0], isFalse);
      expect(out2[1], 'SENT:50.0:ACC-9');
      expect(out2[2], 4);
    });
  });
}
