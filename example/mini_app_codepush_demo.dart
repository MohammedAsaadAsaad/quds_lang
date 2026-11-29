/// Pure-Dart CLI Example — Pillar 2: Server-Driven UI, CodePush & Super-App Mini-Apps.
/// Run with: `dart run example/mini_app_codepush_demo.dart`
library;

import 'package:quds/interpreter.dart';

Future<void> main() async {
  final host = QudsSuperAppHost();
  host.registerHostModule(
    (QudsHostModuleBuilder('host:store')
          ..function('activeDiscount', (pos, named, ctx) => 20))
        .build(),
  );

  final bundle = QudsMiniAppBundle(
    manifest: const QudsMiniAppManifest(
      id: 'ramadan_offers',
      name: 'Ramadan Flash Offers',
      version: '1.0.0',
      permissions: ['viz', 'assets', 'host:store'],
    ),
    workspace: QudsWorkspace(
      name: 'ramadan_offers',
      entryPoint: 'main.quds',
      files: {
        'screens/home.quds': '''
use quds:viz as viz

renderHome(app: Object, discount: int) -> bool:
    app.hero(title: "عروض فورية v1.0", subtitle: "خصم حصري: " + discount.toString() + "%", badge: "LIVE")
    app.button(id: "go_deals", text: "تصفح العروض", navTo: "deals", navParam: "VIP")
    return true
''',
        'main.quds': '''
use quds:viz as viz
use host:store as store
use screens.home as home

route = viz.route("home")
param = viz.routeParam()
disc = store.activeDiscount()

app = viz.app(title: "SuperApp · Offers", route: route)
if route == "home":
    home.renderHome(app, disc)
else:
    app.hero(title: "عروض الفئة: " + param, subtitle: "تم التوجيه ديناميكيًا من المفسّر", badge: "SDUI")
app.render()
''',
      },
    ),
  );

  final install = await host.installBundleJson(bundle.toJsonString());
  print(
    '[Install] applied=${install.applied} version=${install.toVersion} route=${install.initialScreen?.route}',
  );

  final inst = await host.launch('ramadan_offers');
  await inst.navigate('deals', param: 'VIP');
  print(
    '[Navigate] route=${inst.currentScreen?.route} canBack=${inst.currentScreen?.canBack} hero=${inst.currentScreen?.blocks.first['title']}',
  );
  await inst.pop();

  // Broken CodePush hot-patch -> automatically rolled back!
  final broken =
      await inst.hotPatchFile('screens/home.quds', 'broken ??? code');
  print(
      '[Broken HotPatch] applied=${broken.applied} rolledBack=${broken.rolledBack}');

  // Valid live CodePush hot-patch -> instantly live without app-store rebuild!
  final patched = await inst.hotPatchFile(
    'screens/home.quds',
    '''
use quds:viz as viz

renderHome(app: Object, discount: int) -> bool:
    app.hero(title: "عروض فورية محدّثة حيًا v1.1 ⚡", subtitle: "خصم: " + discount.toString() + "%", badge: "HOT-PATCHED")
    return true
''',
    newVersion: '1.1.0',
  );
  print(
    '[Live HotPatch] applied=${patched.applied} version=${inst.manifest.version} hero=${inst.currentScreen?.blocks.first['title']}',
  );

  await host.dispose();
}
