import 'dart:convert';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

QudsMiniAppBundle _makeStoreMiniApp({
  required String version,
  required String bannerTitle,
  bool breakSyntax = false,
  List<String> permissions = const ['viz', 'assets', 'host:store'],
}) {
  final ws = QudsWorkspace(
    name: 'flash_deals',
    entryPoint: 'main.quds',
    files: {
      'assets/promo.json': '{"code": "QUDS25", "percent": 25}',
      'screens/promo.quds': breakSyntax
          ? 'this is broken ::: syntax'
          : '''
use quds:viz as viz

renderPromo(app: Object, code: String, pct: int) -> bool:
    app.hero(title: "$bannerTitle", subtitle: "Code: " + code, badge: "v$version")
    app.button(id: "apply_btn", text: "Apply " + code, navTo: "checkout", navParam: code)
    return true
''',
      'main.quds': '''
use quds:viz as viz
use quds:assets as assets
use host:store as store
use screens.promo as promo

route = viz.route("home")
param = viz.routeParam()
data = assets.readJson("assets/promo.json")
rate = store.discountRate(data["code"])

app = viz.app(title: "Flash Deals v$version", route: route, accent: "#38BDF8")
if route == "home":
    promo.renderPromo(app, data["code"], rate)
else if route == "checkout":
    app.hero(title: "Checkout", subtitle: "Applied: " + param, badge: "v$version")
    app.button(id: "back_home", text: "Home", navTo: "home")
app.render()
''',
    },
  );
  return QudsMiniAppBundle(
    manifest: QudsMiniAppManifest(
      id: 'flash_deals',
      name: 'Flash Deals Mini-App',
      version: version,
      permissions: permissions,
    ),
    workspace: ws,
  );
}

void main() {
  group('Pillar 2 — Server-Driven UI, CodePush & Super-App Mini-Apps', () {
    test(
        'installs signed JSON bundle, rejects tampered bundles, and drives multi-screen SDUI navigation',
        () async {
      final host = QudsSuperAppHost();
      host.registerHostModule(
        (QudsHostModuleBuilder('host:store')
              ..function('discountRate', (pos, named, ctx) => 25))
            .build(),
      );

      final v1 =
          _makeStoreMiniApp(version: '1.0.0', bannerTitle: 'Spring Sale');
      expect(v1.verifyIntegrity(), isTrue);

      // Tamper with JSON bundle without updating integrityHash -> MUST be rejected!
      final tamperedMap =
          (jsonDecode(v1.toJsonString()) as Map).cast<String, Object?>();
      final wsMap = (tamperedMap['workspace'] as Map).cast<String, Object?>();
      final filesMap = (wsMap['files'] as Map).cast<String, Object?>();
      filesMap['assets/promo.json'] = '{"code": "HACK99", "percent": 99}';
      final tamperedRes = await host.installBundleJson(jsonEncode(tamperedMap));
      expect(tamperedRes.applied, isFalse);
      expect(tamperedRes.error, contains('Integrity verification failed'));

      // Install authentic bundle from serialized JSON
      final installRes = await host.installBundleJson(v1.toJsonString());
      expect(installRes.applied, isTrue, reason: '${installRes.error}');
      expect(installRes.initialScreen?.route, 'home');
      expect(installRes.initialScreen?.title, 'Flash Deals v1.0.0');

      // Drive Server-Driven UI screen navigation: home -> checkout -> pop -> home
      final app = await host.launch('flash_deals');
      final rCheckout = await app.navigate('checkout', param: 'QUDS25');
      expect(rCheckout.succeeded, isTrue, reason: '${rCheckout.error}');
      expect(app.currentScreen?.route, 'checkout');
      expect(app.currentScreen?.canBack, isTrue);

      final rBack = await app.pop();
      expect(rBack.succeeded, isTrue);
      expect(app.currentScreen?.route, 'home');

      await host.dispose();
    });

    test(
        'enforces manifest permission isolation and performs atomic CodePush update + rollback + surgical hot-patch recovery',
        () async {
      final host = QudsSuperAppHost();
      host.registerHostModule(
        (QudsHostModuleBuilder('host:store')
              ..function('discountRate', (pos, named, ctx) => 30))
            .build(),
      );

      // Untrusted mini-app WITHOUT host:store permission tries to import host:store -> blocked!
      final unauthorized = _makeStoreMiniApp(
        version: '1.0.0',
        bannerTitle: 'Untrusted',
        permissions: const ['viz', 'assets'],
      );
      final deniedRes = await host.installOrUpdate(unauthorized);
      expect(deniedRes.applied, isFalse);
      expect(deniedRes.error, isNotNull);

      // Install v1.0.0, then upgrade via CodePush to v2.0.0
      final v1 = _makeStoreMiniApp(version: '1.0.0', bannerTitle: 'Summer V1');
      final v2 = _makeStoreMiniApp(version: '2.0.0', bannerTitle: 'Winter V2');
      expect((await host.installOrUpdate(v1)).applied, isTrue);
      final up = await host.installOrUpdate(v2);
      expect(up.applied, isTrue);
      expect(up.fromVersion, '1.0.0');
      expect(up.toVersion, '2.0.0');
      expect(host.versionHistory('flash_deals'), ['1.0.0']);

      // Push broken v3.0.0 -> rejected automatically while v2.0.0 stays active!
      final brokenV3 = _makeStoreMiniApp(
        version: '3.0.0',
        bannerTitle: 'Broken',
        breakSyntax: true,
      );
      final failUp = await host.installOrUpdate(brokenV3);
      expect(failUp.applied, isFalse);
      expect(failUp.rolledBack, isTrue);
      expect(host.getBundle('flash_deals')!.manifest.version, '2.0.0');

      // Surgical live hotPatchFile: broken patch rolls back automatically; valid patch applies live!
      final inst = await host.launch('flash_deals');
      final badPatch =
          await inst.hotPatchFile('screens/promo.quds', 'invalid +++ syntax');
      expect(badPatch.applied, isFalse);
      expect(badPatch.rolledBack, isTrue);
      expect(inst.currentScreen?.title, 'Flash Deals v2.0.0');

      final goodPatch = await inst.hotPatchFile(
        'screens/promo.quds',
        '''
use quds:viz as viz

renderPromo(app: Object, code: String, pct: int) -> bool:
    app.hero(title: "HotPatched Live Banner", subtitle: "Code: " + code, badge: "v2.0.1")
    return true
''',
        newVersion: '2.0.1',
      );
      expect(goodPatch.applied, isTrue, reason: '${goodPatch.error}');
      expect(inst.manifest.version, '2.0.1');
      expect(
        '${inst.currentScreen?.blocks.first['title']}',
        'HotPatched Live Banner',
      );

      // Explicit rollback back to v1.0.0
      final rb = await host.rollback('flash_deals');
      expect(rb.applied, isTrue);
      expect(rb.rolledBack, isTrue);
      expect(rb.toVersion, '1.0.0');
      expect(rb.initialScreen?.title, 'Flash Deals v1.0.0');

      await host.dispose();
    });
  });
}
