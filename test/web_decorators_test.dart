import 'dart:convert';

import 'package:quds/web.dart';
import 'package:test/test.dart';

void main() {
  group('QUDS-116 Quds Web Declarative Decorators', () {
    test(
        'top-level @web.get, @web.post, @web.withHeader, @web.requireFields, and @router.get coexist with imperative routes',
        () async {
      final fs = MemoryWebFileSource({
        'routes.quds': '''
use quds:web as web

@web.get("/api/ping")
@web.withHeader("X-Powered-By", "Quds-Decorators")
ping():
  return map:
    "ok": true
    "engine": "quds-116"

@web.get("/api/users/:id")
getUser(req: Object):
  return map:
    "id": req.param("id")

@web.post("/api/orders")
@web.requireFields(["item", "qty"])
createOrder(req: Object, res: Object):
  res.status(201)
  return map:
    "item": req.input("item")
    "qty": req.input("qty")

api = web.router("/api/v1")

@api.get("/health")
health():
  return map:
    "status": "healthy"

# Backward-compatible imperative 2-arg registration still works!
legacyHandler(req: Object, res: Object):
  return map:
    "legacy": true

api.get("/legacy", legacyHandler)
''',
      });

      final engine = QudsWebEngine(
        files: fs,
        modeOverride: QudsWebMode.apiOnly,
      );

      final rPing =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/api/ping'));
      expect(rPing.statusCode, 200, reason: rPing.bodyText);
      expect(rPing.headers['x-powered-by'], 'Quds-Decorators');
      final jPing = jsonDecode(rPing.bodyText) as Map<String, Object?>;
      expect(jPing['ok'], isTrue);
      expect(jPing['engine'], 'quds-116');

      final rUser = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/api/users/42'));
      expect(rUser.statusCode, 200, reason: rUser.bodyText);
      expect((jsonDecode(rUser.bodyText) as Map)['id'], '42');

      // Missing required field -> 422
      final rBadOrder = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/api/orders',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'item': 'Coffee'}),
      ));
      expect(rBadOrder.statusCode, 422, reason: rBadOrder.bodyText);
      expect((jsonDecode(rBadOrder.bodyText) as Map)['missing'], ['qty']);

      // Valid payload -> 201
      final rOkOrder = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/api/orders',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'item': 'Coffee', 'qty': 2}),
      ));
      expect(rOkOrder.statusCode, 201, reason: rOkOrder.bodyText);
      final jOrder = jsonDecode(rOkOrder.bodyText) as Map<String, Object?>;
      expect(jOrder['item'], 'Coffee');
      expect(jOrder['qty'], 2);

      final rHealth = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/api/v1/health'));
      expect(rHealth.statusCode, 200, reason: rHealth.bodyText);
      expect((jsonDecode(rHealth.bodyText) as Map)['status'], 'healthy');

      final rLegacy = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/api/v1/legacy'));
      expect(rLegacy.statusCode, 200, reason: rLegacy.bodyText);
      expect((jsonDecode(rLegacy.bodyText) as Map)['legacy'], isTrue);
    });

    test('@web.controller mounts class methods with @web.auth role guards',
        () async {
      final fs = MemoryWebFileSource({
        'routes.quds': '''
use quds:web as web

@web.post("/login")
login(req: Object):
  role = req.input("role", "member")
  account = map:
    "id": 7
    "name": "Amina"
    "role": role
  web.login(account)
  return map:
    "loggedIn": true
    "role": role

@web.controller("/api/v2/tasks")
class TaskController:
  var prefix: String = "TASK"

  @web.get("/")
  listAll(req: Object):
    return map:
      "prefix": this.prefix
      "items": ["Design", "Ship"]

  @web.get("/secret")
  @web.auth(role: "admin")
  secretStats(req: Object):
    return map:
      "classified": true
      "prefix": this.prefix
''',
      });

      final engine = QudsWebEngine(
        files: fs,
        modeOverride: QudsWebMode.apiOnly,
      );

      // Public controller endpoint
      final rList = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/api/v2/tasks'));
      expect(rList.statusCode, 200, reason: rList.bodyText);
      final jList = jsonDecode(rList.bodyText) as Map<String, Object?>;
      expect(jList['prefix'], 'TASK');
      expect(jList['items'], ['Design', 'Ship']);

      // Unauthenticated -> 401
      final r401 = await engine
          .handle(QudsWebRequest(method: 'GET', path: '/api/v2/tasks/secret'));
      expect(r401.statusCode, 401, reason: r401.bodyText);

      // Login as member -> 403 on admin-only endpoint
      final rLoginMember = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/login',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'role': 'member'}),
      ));
      expect(rLoginMember.statusCode, 200, reason: rLoginMember.bodyText);
      final memberCookie = rLoginMember.setCookies.first;

      final r403 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/api/v2/tasks/secret',
        cookies: {memberCookie.name: memberCookie.value},
      ));
      expect(r403.statusCode, 403, reason: r403.bodyText);

      // Login as admin -> 200 on admin-only controller method!
      final rLoginAdmin = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/login',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'role': 'admin'}),
      ));
      expect(rLoginAdmin.statusCode, 200, reason: rLoginAdmin.bodyText);
      final adminCookie = rLoginAdmin.setCookies.first;

      final r200 = await engine.handle(QudsWebRequest(
        method: 'GET',
        path: '/api/v2/tasks/secret',
        cookies: {adminCookie.name: adminCookie.value},
      ));
      expect(r200.statusCode, 200, reason: r200.bodyText);
      final jSecret = jsonDecode(r200.bodyText) as Map<String, Object?>;
      expect(jSecret['classified'], isTrue);
      expect(jSecret['prefix'], 'TASK');
    });

    test(
        'routes.quds auto-binds web cleanly when explicit use quds:web was omitted (no HTTP 500)',
        () async {
      final fs = MemoryWebFileSource({
        'quds_web.yaml': 'mode: web\n',
        'routes.quds': '''
@web.post("/patients/create_profile")
@web.requireFields(["name", "hr"])
@web.withHeader("X-Powered-By", "Quds-Web")
createProfile(req: Object, res: Object):
    res.status(201)
    return map:
        "ok": true
        "patient": req.input("name")
        "hr": req.input("hr")
''',
        'app/index.qhtml': '''
<h1>مرحباً</h1>
''',
      });

      final engine = QudsWebEngine(files: fs);

      // Visiting `/` must return HTTP 200 (never HTTP 500 from routes.quds probe)
      final home =
          await engine.handle(QudsWebRequest(method: 'GET', path: '/'));
      expect(home.statusCode, 200, reason: home.bodyText);
      expect(home.bodyText, contains('مرحباً'));

      // Explicit POST route in routes.quds must work and return HTTP 201
      final created = await engine.handle(QudsWebRequest(
        method: 'POST',
        path: '/patients/create_profile',
        headers: const {'content-type': 'application/json'},
        rawBody: jsonEncode({'name': 'أحمد', 'hr': 76}),
      ));
      expect(created.statusCode, 201, reason: created.bodyText);
      expect(created.headers['x-powered-by'], 'Quds-Web');
      final body = jsonDecode(created.bodyText) as Map<String, Object?>;
      expect(body['ok'], isTrue);
      expect(body['patient'], 'أحمد');
    });
  });
}
