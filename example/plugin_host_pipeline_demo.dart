/// Pure-Dart CLI Example — Pillar 3: Sandboxed Plugin & Extensions Host Engine.
/// Run with: `dart run example/plugin_host_pipeline_demo.dart`
library;

import 'package:quds/interpreter.dart';

Future<void> main() async {
  final host = QudsPluginHost(maxConsecutiveFaults: 2);
  host.registerCapability(
    (QudsHostModuleBuilder('host:rates')
          ..function(
              'vatFor', (pos, named, ctx) => '${pos[0]}' == 'SA' ? 0.15 : 0.10))
        .build(),
  );

  await host.installPlugin(
    const QudsPluginManifest(
      id: 'loyalty_discount',
      name: 'Loyalty 15% Plugin',
      version: '1.0.0',
      priority: 20,
      hooks: ['onCalculateTotal', 'onAudit'],
    ),
    source: '''
onCalculateTotal(order: Map) -> Map:
    var amount = order["amount"]
    if order["tier"] == "GOLD":
        amount = amount * 0.85
    return map:
        "amount": amount
        "tier": order["tier"]
        "country": order["country"]

onAudit(order: Map) -> String:
    return "loyalty_ok"
''',
  );

  await host.installPlugin(
    const QudsPluginManifest(
      id: 'vat_plugin',
      name: 'Regional VAT Plugin',
      version: '1.0.0',
      priority: 10,
      hooks: ['onCalculateTotal', 'onAudit'],
      requestedCapabilities: ['host:rates'],
    ),
    grantedCapabilities: const {'host:rates'},
    source: '''
use host:rates as rates

onCalculateTotal(order: Map) -> Map:
    vat = rates.vatFor(order["country"])
    return map:
        "amount": order["amount"] * (1.0 + vat)
        "tier": order["tier"]
        "country": order["country"]

onAudit(order: Map) -> String:
    return "vat_ok"
''',
  );

  final order = {'amount': 1000.0, 'tier': 'GOLD', 'country': 'SA'};
  final priced = await host.dispatchHook(
    'onCalculateTotal',
    order,
    mode: QudsPluginHookMode.waterfall,
  );
  final audited = await host.dispatchHook(
    'onAudit',
    order,
    mode: QudsPluginHookMode.broadcast,
  );

  print(
      '[Waterfall Price] input=1000 -> final=${(priced.finalValue as Map)['amount']}');
  print('[Broadcast Audit] verdicts=${audited.values}');

  await host.dispose();
}
