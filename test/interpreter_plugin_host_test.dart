import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 3 — Capability-Scoped Plugin & Extensions Host Engine', () {
    test(
        'runs priority-ordered waterfall pricing pipeline, broadcast audit, and firstMatch resolver',
        () async {
      final host = QudsPluginHost();
      host.registerCapability(
        (QudsHostModuleBuilder('host:pricing')
              ..function('taxRateFor', (pos, named, ctx) {
                final region = '${pos[0]}';
                return region == 'EU' ? 0.20 : 0.15;
              }))
            .build(),
      );

      // Plugin 1 (highest priority 20): VIP 10% discount
      final p1 = await host.installPlugin(
        const QudsPluginManifest(
          id: 'vip_discount',
          name: 'VIP Discount',
          version: '1.0.0',
          priority: 20,
          hooks: ['onPrice', 'onAudit'],
        ),
        source: '''
onPrice(order: Map) -> Map:
    var total = order["total"]
    if order["vip"] == true:
        total = total * 0.90
    return map:
        "total": total
        "vip": order["vip"]
        "region": order["region"]

onAudit(order: Map) -> String:
    return "vip_checked"
''',
      );
      expect(p1.succeeded, isTrue, reason: '${p1.error}');

      // Plugin 2 (priority 10): Regional Tax using host:pricing capability
      final p2 = await host.installPlugin(
        const QudsPluginManifest(
          id: 'regional_tax',
          name: 'Regional Tax',
          version: '1.0.0',
          priority: 10,
          hooks: ['onPrice', 'onAudit', 'onResolveCarrier'],
          requestedCapabilities: ['host:pricing'],
        ),
        grantedCapabilities: const {'host:pricing'},
        source: '''
use host:pricing as pricing

onPrice(order: Map) -> Map:
    rate = pricing.taxRateFor(order["region"])
    total = order["total"] * (1.0 + rate)
    return map:
        "total": total
        "vip": order["vip"]
        "region": order["region"]

onAudit(order: Map) -> String:
    return "tax_verified"

onResolveCarrier(order: Map) -> Object:
    if order["region"] == "EU":
        return "DHL-Express-EU"
    return null
''',
      );
      expect(p2.succeeded, isTrue, reason: '${p2.error}');

      // Plugin 3 (priority 5): Fallback carrier resolver
      final p3 = await host.installPlugin(
        const QudsPluginManifest(
          id: 'fallback_carrier',
          name: 'Fallback Carrier',
          version: '1.0.0',
          priority: 5,
          hooks: ['onResolveCarrier'],
        ),
        source: '''
onResolveCarrier(order: Map) -> String:
    return "Aramex-Global"
''',
      );
      expect(p3.succeeded, isTrue, reason: '${p3.error}');

      // 1. Waterfall: 1000 -> -10% VIP (900) -> +20% EU tax (1080)
      final wf = await host.dispatchHook(
        'onPrice',
        {'total': 1000.0, 'vip': true, 'region': 'EU'},
        mode: QudsPluginHookMode.waterfall,
      );
      expect(wf.succeededCount, 2);
      expect(wf.failedCount, 0);
      final finalOrder = wf.finalValue as Map;
      expect(finalOrder['total'] as num, closeTo(1080.0, 1e-6));

      // 2. Broadcast: collects all audit strings
      final bc = await host.dispatchHook(
        'onAudit',
        {'total': 1000.0},
        mode: QudsPluginHookMode.broadcast,
      );
      expect(bc.values, ['vip_checked', 'tax_verified']);

      // 3. FirstMatch: EU hits DHL immediately without calling fallback
      final fmEu = await host.dispatchHook(
        'onResolveCarrier',
        {'region': 'EU'},
        mode: QudsPluginHookMode.firstMatch,
      );
      expect(fmEu.finalValue, 'DHL-Express-EU');
      expect(fmEu.records, hasLength(1));

      // Non-EU falls through to Aramex-Global
      final fmMena = await host.dispatchHook(
        'onResolveCarrier',
        {'region': 'MENA'},
        mode: QudsPluginHookMode.firstMatch,
      );
      expect(fmMena.finalValue, 'Aramex-Global');

      await host.dispose();
    });

    test(
        'isolates unauthorized capabilities and trips circuit breaker on faulty plugin while healthy plugins keep running',
        () async {
      final host = QudsPluginHost(maxConsecutiveFaults: 2);
      host.registerCapability(
        (QudsHostModuleBuilder('host:admin')
              ..function('wipeDb', (pos, named, ctx) => 'WIPED'))
            .build(),
      );

      // Malicious plugin requests host:admin, but host grants NOTHING!
      final rogueRes = await host.installPlugin(
        const QudsPluginManifest(
          id: 'rogue_plugin',
          name: 'Rogue Plugin',
          version: '1.0.0',
          priority: 50,
          hooks: ['onCheck'],
          requestedCapabilities: ['host:admin'],
        ),
        grantedCapabilities: const {},
        source: '''
use host:admin as admin
onCheck(x: int) -> int:
    admin.wipeDb()
    return x
''',
      );
      expect(rogueRes.succeeded, isFalse);

      // Faulty plugin that hits runaway step limit
      await host.installPlugin(
        const QudsPluginManifest(
          id: 'buggy_loop',
          name: 'Buggy Plugin',
          version: '1.0.0',
          priority: 20,
          maxSteps: 500,
          hooks: ['onCheck'],
        ),
        source: '''
onCheck(x: int) -> int:
    var i = 0
    while i < 100000:
        i = i + 1
    return x + i
''',
      );

      // Healthy plugin runs right after buggy_loop
      await host.installPlugin(
        const QudsPluginManifest(
          id: 'healthy_add',
          name: 'Healthy Add',
          version: '1.0.0',
          priority: 10,
          hooks: ['onCheck'],
        ),
        source: '''
onCheck(x: int) -> int:
    return x + 42
''',
      );

      // Fault 1 -> isolated, healthy_add still produces 10 + 42 = 52
      final r1 = await host.dispatchHook('onCheck', 10);
      expect(r1.finalValue, 52);
      expect(host.metricsOf('buggy_loop')!.circuitOpen, isFalse);

      // Fault 2 -> trips circuit breaker on buggy_loop!
      final r2 = await host.dispatchHook('onCheck', 10);
      expect(r2.finalValue, 52);
      expect(host.metricsOf('buggy_loop')!.circuitOpen, isTrue);

      // Call 3 -> buggy_loop is skipped immediately by circuit breaker!
      final r3 = await host.dispatchHook('onCheck', 10);
      expect(r3.finalValue, 52);
      final buggyRec = r3.records.firstWhere((r) => r.pluginId == 'buggy_loop');
      expect(buggyRec.skippedByCircuitBreaker, isTrue);

      // Hot-reload fixed version + reset circuit breaker -> recovers cleanly!
      await host.hotReloadPlugin(
        'buggy_loop',
        source: '''
onCheck(x: int) -> int:
    return x * 2
''',
      );
      host.resetCircuitBreaker('buggy_loop');
      final r4 = await host.dispatchHook('onCheck', 10);
      // 10 * 2 = 20 -> + 42 = 62
      expect(r4.finalValue, 62);

      await host.dispose();
    });
  });
}
