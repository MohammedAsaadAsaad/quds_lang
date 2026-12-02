/// Headless Web Host CLI command suite for `quds web` / `qweb`:
/// - `quds web site <add|list|info|start|stop|restart|recycle|remove|bind|unbind|vdir|rewrite|header|ip>`
/// - `quds web pool <add|list|info|recycle|remove>`
/// - `quds web gateway <start|status|reload|stop>`
/// - `quds web service <generate|web-config>`
///
/// Designed for 100% headless server administration (Linux SSH, Windows Server
/// Core, Docker, CI/CD) with `--json` output on query commands.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../interpreter/host_bridge.dart';
import '../interpreter/session.dart';
import 'edge_gateway.dart';
import 'host_catalog.dart';
import 'io_server.dart';
import 'server_manager.dart';
import 'service_exporter.dart';
import 'web_config.dart';
import 'web_engine.dart';
import 'web_test_client.dart';

/// Runs `quds web site|pool|gateway|service ...` and returns a POSIX exit code.
Future<int> runQudsWebHostCli(
  String subcommand,
  List<String> args, {
  String? registryDir,
  String? qudsCliEntrypoint,
  StringSink? out,
  StringSink? err,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final catalog = QudsHostCatalog(registryDir: registryDir);
  final client = QudsGatewayClient(registryDir: catalog.registryDir);

  switch (subcommand) {
    case 'site':
    case 'sites':
      return _handleSite(args, catalog, client, stdoutSink, stderrSink);
    case 'pool':
    case 'pools':
      return _handlePool(args, catalog, client, stdoutSink, stderrSink);
    case 'gateway':
    case 'gw':
      return _handleGateway(
        args,
        catalog,
        client,
        qudsCliEntrypoint,
        stdoutSink,
        stderrSink,
      );
    case 'service':
    case 'svc':
      return _handleService(args, catalog, stdoutSink, stderrSink);
    default:
      stderrSink.writeln('Unknown web host subcommand: $subcommand');
      return 64;
  }
}

// =============================================================================
// `quds web site ...`
// =============================================================================

Future<int> _handleSite(
  List<String> args,
  QudsHostCatalog catalog,
  QudsGatewayClient client,
  StringSink out,
  StringSink err,
) async {
  void printUsage(StringSink sink) {
    sink.writeln('Usage: quds web site <action> [args...]');
    sink.writeln(
      '  add <name> --root <dir> [--host <h[:port]> ...] [--pool <pool>] [--mode full|api] [--force-https] [--no-autostart] [--port <internalPort>]',
    );
    sink.writeln('  list [--json]');
    sink.writeln('  info <name> [--json]');
    sink.writeln('  start <name>');
    sink.writeln('  stop <name>');
    sink.writeln('  restart <name>');
    sink.writeln(
        '  recycle <name>                          Zero-downtime rolling recycle');
    sink.writeln('  remove <name>');
    sink.writeln(
        '  bind <name> <host[:port] | https://host[:port]> [--tls-cert <pem> --tls-key <pem>]');
    sink.writeln('  unbind <name> <host[:port] | https://host[:port]>');
    sink.writeln('  vdir add <name> <urlPrefix> <physicalDir> [--browse]');
    sink.writeln('  vdir remove <name> <urlPrefix>');
    sink.writeln(
        '  rewrite add <name> <ruleName> <regex> <target> [--type rewrite|redirect301|redirect302]');
    sink.writeln('  rewrite remove <name> <ruleName>');
    sink.writeln('  header set <name> <Header-Name> <value>');
    sink.writeln('  header unset <name> <Header-Name>');
    sink.writeln(
        '  header strip <name> <Header-Name>       Remove upstream header');
    sink.writeln('  ip allow <name> <ip|cidr>');
    sink.writeln('  ip deny <name> <ip|cidr>');
    sink.writeln('  ip remove <name> <allow|deny> <ip|cidr>');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(out);
    return 0;
  }

  final action = args.first;
  final rest = args.skip(1).toList();
  final asJson = rest.contains('--json');

  try {
    switch (action) {
      case 'list':
      case 'ls':
        final sites = catalog.listSites();
        final gwStatus = await client.status();
        final liveMap = <String, Map<String, Object?>>{};
        if (gwStatus != null && gwStatus['sites'] is List) {
          for (final item in gwStatus['sites'] as List) {
            if (item is Map && item['name'] != null) {
              liveMap['${item['name']}'] = item.cast<String, Object?>();
            }
          }
        }
        if (asJson) {
          out.writeln(const JsonEncoder.withIndent('  ').convert({
            'ok': true,
            'sites': [
              for (final s in sites)
                {
                  ...s.toJson(),
                  if (liveMap.containsKey(s.name)) 'live': liveMap[s.name],
                },
            ],
          }));
          return 0;
        }
        if (sites.isEmpty) {
          out.writeln('No sites registered in ${catalog.catalogFile.path}.');
          out.writeln(
              'Add one with: quds web site add <name> --root <dir> --host <domain>');
          return 0;
        }
        out.writeln(
          '${'NAME'.padRight(18)} ${'STATE'.padRight(11)} ${'POOL'.padRight(16)} ${'BINDINGS'.padRight(28)} ROOT',
        );
        for (final s in sites) {
          final liveState =
              liveMap[s.name]?['state']?.toString() ?? s.state.name;
          final binds = s.bindings.isEmpty
              ? '(none)'
              : s.bindings
                  .map((b) =>
                      '${b.normalizedProtocol}://${b.normalizedHost}:${b.port}')
                  .join(', ');
          out.writeln(
            '${s.name.padRight(18)} ${liveState.padRight(11)} ${s.pool.padRight(16)} ${binds.padRight(28)} ${s.rootDir}',
          );
        }
        return 0;

      case 'info':
      case 'show':
        final clean = rest.where((a) => a != '--json').toList();
        if (clean.isEmpty) {
          err.writeln('Usage: quds web site info <name> [--json]');
          return 64;
        }
        final site = catalog.getSite(clean.first);
        if (site == null) {
          err.writeln('Site "${clean.first}" not found.');
          return 1;
        }
        if (asJson) {
          out.writeln(
              const JsonEncoder.withIndent('  ').convert(site.toJson()));
          return 0;
        }
        out.writeln('Site:         ${site.name}');
        out.writeln('Root:         ${site.rootDir}');
        out.writeln('App Pool:     ${site.pool}');
        out.writeln(
            'Mode:         ${site.mode == QudsWebMode.apiOnly ? 'api' : 'full'}');
        out.writeln('State:        ${site.state.name}');
        out.writeln('Enabled:      ${site.enabled}');
        out.writeln('Auto-Start:   ${site.autoStart}');
        out.writeln('Force HTTPS:  ${site.forceHttps}');
        out.writeln(
            'Bindings:     ${site.bindings.map((b) => b.key).join(', ')}');
        if (site.virtualDirs.isNotEmpty) {
          out.writeln('Virtual Dirs:');
          for (final v in site.virtualDirs) {
            out.writeln(
                '  ${v.normalizedPrefix} -> ${v.physicalPath}${v.directoryBrowsing ? ' (browse)' : ''}');
          }
        }
        if (site.rewriteRules.isNotEmpty) {
          out.writeln('Rewrite Rules:');
          for (final r in site.rewriteRules) {
            out.writeln(
                '  [${r.name}] ${r.type.name}: ${r.pattern} -> ${r.target}');
          }
        }
        if (site.customHeaders.isNotEmpty) {
          out.writeln('Custom Headers:');
          site.customHeaders.forEach((k, v) => out.writeln('  $k: $v'));
        }
        if (site.removeHeaders.isNotEmpty) {
          out.writeln('Strip Headers: ${site.removeHeaders.join(', ')}');
        }
        if (site.ipAllow.isNotEmpty) {
          out.writeln('IP Allow:     ${site.ipAllow.join(', ')}');
        }
        if (site.ipDeny.isNotEmpty) {
          out.writeln('IP Deny:      ${site.ipDeny.join(', ')}');
        }
        return 0;

      case 'add':
      case 'create':
        if (rest.isEmpty) {
          err.writeln(
            'Usage: quds web site add <name> --root <dir> [--host <h[:port]> ...] [--pool <pool>] [--mode full|api] [--force-https]',
          );
          return 64;
        }
        final name = rest.first;
        String? rootDir;
        var pool = QudsAppPoolConfig.defaultPoolName;
        var mode = QudsWebMode.full;
        var forceHttps = false;
        var autoStart = true;
        var internalPort = 0;
        final hostSpecs = <String>[];

        for (var i = 1; i < rest.length; i++) {
          final a = rest[i];
          if ((a == '--root' || a == '--dir') && i + 1 < rest.length) {
            rootDir = rest[++i];
          } else if (a.startsWith('--root=')) {
            rootDir = a.substring('--root='.length);
          } else if (a == '--pool' && i + 1 < rest.length) {
            pool = rest[++i];
          } else if (a.startsWith('--pool=')) {
            pool = a.substring('--pool='.length);
          } else if ((a == '--host' || a == '--bind') && i + 1 < rest.length) {
            hostSpecs.add(rest[++i]);
          } else if (a.startsWith('--host=')) {
            hostSpecs.add(a.substring('--host='.length));
          } else if (a == '--mode' && i + 1 < rest.length) {
            final m = rest[++i].toLowerCase();
            mode = (m == 'api' || m == 'apionly')
                ? QudsWebMode.apiOnly
                : QudsWebMode.full;
          } else if (a == '--force-https') {
            forceHttps = true;
          } else if (a == '--no-autostart') {
            autoStart = false;
          } else if (a == '--port' && i + 1 < rest.length) {
            internalPort = int.tryParse(rest[++i]) ?? 0;
          } else if (a == '--json') {
            // handled
          } else {
            err.writeln('Unknown option for `site add`: $a');
            return 64;
          }
        }
        if (rootDir == null || rootDir.trim().isEmpty) {
          err.writeln('Missing required `--root <dir>` option.');
          return 64;
        }
        final bindings = hostSpecs.isEmpty
            ? [QudsSiteBinding(protocol: 'http', host: '$name.local', port: 80)]
            : [for (final h in hostSpecs) QudsSiteBinding.parse(h)];

        final saved = catalog.upsertSite(
          QudsSiteDefinition(
            name: name,
            rootDir: rootDir,
            pool: pool,
            mode: mode,
            bindings: bindings,
            internalPort: internalPort,
            autoStart: autoStart,
            forceHttps: forceHttps,
          ),
        );
        await client.reload();
        if (asJson) {
          out.writeln(const JsonEncoder.withIndent('  ')
              .convert({'ok': true, 'site': saved.toJson()}));
        } else {
          out.writeln(
            'Registered site "${saved.name}" -> ${saved.rootDir} '
            '(pool: ${saved.pool}, bindings: ${saved.bindings.map((b) => b.key).join(', ')})',
          );
        }
        return 0;

      case 'remove':
      case 'rm':
      case 'delete':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web site remove <name>');
          return 64;
        }
        final name = rest.first;
        await client.stopSite(name);
        final removed = catalog.removeSite(name);
        await client.reload();
        if (!removed) {
          err.writeln('Site "$name" not found.');
          return 1;
        }
        out.writeln('Removed site "$name".');
        return 0;

      case 'start':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web site start <name>');
          return 64;
        }
        final name = rest.first;
        if (catalog.getSite(name) == null) {
          err.writeln('Site "$name" not found.');
          return 1;
        }
        catalog.updateSite(name, (s) => s.copyWith(enabled: true));
        final res = await client.startSite(name);
        if (res == null) {
          out.writeln(
              'Enabled site "$name" in catalog (no live gateway running; start with `quds web gateway start`).');
        } else if (res['ok'] == true) {
          out.writeln('Started site "$name".');
        } else {
          err.writeln('Failed to start site "$name": ${res['error']}');
          return 1;
        }
        return 0;

      case 'stop':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web site stop <name>');
          return 64;
        }
        final name = rest.first;
        if (catalog.getSite(name) == null) {
          err.writeln('Site "$name" not found.');
          return 1;
        }
        final res = await client.stopSite(name);
        catalog.updateSite(
            name, (s) => s.copyWith(state: QudsSiteState.stopped));
        if (res == null) {
          out.writeln('Marked site "$name" stopped (no live gateway running).');
        } else {
          out.writeln('Stopped site "$name".');
        }
        return 0;

      case 'restart':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web site restart <name>');
          return 64;
        }
        final name = rest.first;
        if (catalog.getSite(name) == null) {
          err.writeln('Site "$name" not found.');
          return 1;
        }
        await client.stopSite(name);
        final res = await client.startSite(name);
        if (res == null) {
          out.writeln(
              'No live gateway running; start with `quds web gateway start`.');
          return 1;
        }
        out.writeln('Restarted site "$name".');
        return 0;

      case 'recycle':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web site recycle <name>');
          return 64;
        }
        final name = rest.first;
        if (catalog.getSite(name) == null) {
          err.writeln('Site "$name" not found.');
          return 1;
        }
        final res = await client.recycleSite(name);
        if (res == null) {
          err.writeln('No live gateway running to recycle "$name".');
          return 1;
        }
        if (res['ok'] == true) {
          out.writeln('Recycled site "$name" with zero downtime.');
          return 0;
        }
        err.writeln(
            'Recycle failed for "$name": ${res['error'] ?? 'unhealthy new worker'}');
        return 1;

      case 'bind':
        if (rest.length < 2) {
          err.writeln(
            'Usage: quds web site bind <name> <host[:port] | https://host[:port]> [--tls-cert <pem> --tls-key <pem>]',
          );
          return 64;
        }
        String? cert;
        String? key;
        for (var i = 2; i < rest.length; i++) {
          if (rest[i] == '--tls-cert' && i + 1 < rest.length) {
            cert = rest[++i];
          } else if (rest[i] == '--tls-key' && i + 1 < rest.length) {
            key = rest[++i];
          }
        }
        final binding = QudsSiteBinding.parse(
          rest[1],
          tlsCertPath: cert,
          tlsKeyPath: key,
        );
        catalog.addBinding(rest[0], binding);
        await client.reload();
        out.writeln('Added binding ${binding.key} to site "${rest[0]}".');
        return 0;

      case 'unbind':
        if (rest.length < 2) {
          err.writeln('Usage: quds web site unbind <name> <host[:port]>');
          return 64;
        }
        final binding = QudsSiteBinding.parse(rest[1]);
        catalog.removeBinding(rest[0], binding);
        await client.reload();
        out.writeln('Removed binding ${binding.key} from site "${rest[0]}".');
        return 0;

      case 'vdir':
        if (rest.length < 3) {
          err.writeln(
              'Usage: quds web site vdir <add|remove> <site> <urlPrefix> [physicalDir] [--browse]');
          return 64;
        }
        final op = rest[0];
        final siteName = rest[1];
        final prefix = rest[2];
        if (op == 'add') {
          if (rest.length < 4) {
            err.writeln(
                'Usage: quds web site vdir add <site> <urlPrefix> <physicalDir> [--browse]');
            return 64;
          }
          final browse = rest.contains('--browse');
          catalog.addVirtualDir(
            siteName,
            QudsVirtualDir(
              urlPrefix: prefix,
              physicalPath: rest[3],
              directoryBrowsing: browse,
            ),
          );
          out.writeln(
              'Added virtual directory $prefix -> ${rest[3]} on "$siteName".');
          return 0;
        } else if (op == 'remove' || op == 'rm') {
          catalog.removeVirtualDir(siteName, prefix);
          out.writeln('Removed virtual directory $prefix from "$siteName".');
          return 0;
        }
        err.writeln('Unknown vdir action: $op');
        return 64;

      case 'rewrite':
        if (rest.length < 3) {
          err.writeln(
            'Usage: quds web site rewrite add <site> <ruleName> <regex> <target> [--type rewrite|redirect301|redirect302]',
          );
          return 64;
        }
        final op = rest[0];
        final siteName = rest[1];
        final ruleName = rest[2];
        if (op == 'add') {
          if (rest.length < 5) {
            err.writeln(
              'Usage: quds web site rewrite add <site> <ruleName> <regex> <target> [--type rewrite|redirect301|redirect302]',
            );
            return 64;
          }
          var type = QudsRewriteType.rewrite;
          for (var i = 5; i < rest.length; i++) {
            if (rest[i] == '--type' && i + 1 < rest.length) {
              final t = rest[++i].toLowerCase();
              if (t == 'redirect301' || t == '301') {
                type = QudsRewriteType.redirect301;
              } else if (t == 'redirect302' || t == '302') {
                type = QudsRewriteType.redirect302;
              }
            }
          }
          catalog.addRewriteRule(
            siteName,
            QudsRewriteRule(
              name: ruleName,
              pattern: rest[3],
              target: rest[4],
              type: type,
            ),
          );
          out.writeln('Added ${type.name} rule "$ruleName" on "$siteName".');
          return 0;
        } else if (op == 'remove' || op == 'rm') {
          catalog.removeRewriteRule(siteName, ruleName);
          out.writeln('Removed rewrite rule "$ruleName" from "$siteName".');
          return 0;
        }
        err.writeln('Unknown rewrite action: $op');
        return 64;

      case 'header':
        if (rest.length < 3) {
          err.writeln(
              'Usage: quds web site header <set|unset|strip> <site> <Header-Name> [value]');
          return 64;
        }
        final op = rest[0];
        final siteName = rest[1];
        final key = rest[2];
        if (op == 'set') {
          if (rest.length < 4) {
            err.writeln(
                'Usage: quds web site header set <site> <Header-Name> <value>');
            return 64;
          }
          catalog.setHeader(siteName, key, rest.skip(3).join(' '));
          out.writeln('Set header "$key" on "$siteName".');
          return 0;
        } else if (op == 'unset' || op == 'remove') {
          catalog.removeCustomHeader(siteName, key);
          out.writeln('Removed custom header "$key" from "$siteName".');
          return 0;
        } else if (op == 'strip') {
          catalog.addStripHeader(siteName, key);
          out.writeln('Configured header strip "$key" on "$siteName".');
          return 0;
        }
        err.writeln('Unknown header action: $op');
        return 64;

      case 'ip':
        if (rest.length < 3) {
          err.writeln(
              'Usage: quds web site ip <allow|deny|remove> <site> <ip|cidr>');
          return 64;
        }
        final op = rest[0];
        final siteName = rest[1];
        if (op == 'allow') {
          catalog.addIpRule(siteName, cidrOrIp: rest[2], allow: true);
          out.writeln('Added IP allow "${rest[2]}" on "$siteName".');
          return 0;
        } else if (op == 'deny') {
          catalog.addIpRule(siteName, cidrOrIp: rest[2], allow: false);
          out.writeln('Added IP deny "${rest[2]}" on "$siteName".');
          return 0;
        } else if (op == 'remove' || op == 'rm') {
          if (rest.length < 4) {
            err.writeln(
                'Usage: quds web site ip remove <site> <allow|deny> <ip|cidr>');
            return 64;
          }
          final isAllow = rest[2].toLowerCase() == 'allow';
          catalog.removeIpRule(siteName, cidrOrIp: rest[3], allow: isAllow);
          out.writeln(
              'Removed IP ${isAllow ? 'allow' : 'deny'} "${rest[3]}" from "$siteName".');
          return 0;
        }
        err.writeln('Unknown ip action: $op');
        return 64;

      default:
        err.writeln('Unknown `quds web site` action: $action');
        printUsage(err);
        return 64;
    }
  } on Object catch (e) {
    err.writeln('Error: $e');
    return 1;
  }
}

// =============================================================================
// `quds web pool ...`
// =============================================================================

Future<int> _handlePool(
  List<String> args,
  QudsHostCatalog catalog,
  QudsGatewayClient client,
  StringSink out,
  StringSink err,
) async {
  void printUsage(StringSink sink) {
    sink.writeln('Usage: quds web pool <action> [args...]');
    sink.writeln(
      '  add <name> [--workers <n>] [--max-memory-mb <mb>] [--recycle-minutes <m>] [--recycle-requests <n>] [--rapid-fail <max>:<windowSec>] [--health-path </_quds/ready>] [--drain-ms <ms>]',
    );
    sink.writeln('  list [--json]');
    sink.writeln('  info <name> [--json]');
    sink.writeln(
        '  recycle <name>                          Zero-downtime recycle all sites in pool');
    sink.writeln('  remove <name>');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(out);
    return 0;
  }

  final action = args.first;
  final rest = args.skip(1).toList();
  final asJson = rest.contains('--json');

  try {
    switch (action) {
      case 'list':
      case 'ls':
        final pools = catalog.listPools();
        if (asJson) {
          out.writeln(const JsonEncoder.withIndent('  ').convert({
            'ok': true,
            'pools': [for (final p in pools) p.toJson()],
          }));
          return 0;
        }
        out.writeln(
          '${'POOL'.padRight(20)} ${'WORKERS'.padRight(8)} ${'MAX_MEM'.padRight(10)} ${'RECYCLE_MIN'.padRight(12)} ${'RAPID_FAIL'.padRight(12)} HEALTH',
        );
        for (final p in pools) {
          out.writeln(
            '${p.name.padRight(20)} ${'${p.workers}'.padRight(8)} ${'${p.maxMemoryMb}MB'.padRight(10)} ${'${p.recycleIntervalMinutes}m'.padRight(12)} ${'${p.rapidFailMaxCrashes}/${p.rapidFailWindowSeconds}s'.padRight(12)} ${p.healthCheckPath}',
          );
        }
        return 0;

      case 'info':
      case 'show':
        final clean = rest.where((a) => a != '--json').toList();
        if (clean.isEmpty) {
          err.writeln('Usage: quds web pool info <name> [--json]');
          return 64;
        }
        final pool = catalog.getPool(clean.first);
        if (pool == null) {
          err.writeln('App pool "${clean.first}" not found.');
          return 1;
        }
        if (asJson) {
          out.writeln(
              const JsonEncoder.withIndent('  ').convert(pool.toJson()));
          return 0;
        }
        out.writeln('Pool:               ${pool.name}');
        out.writeln('Workers:            ${pool.workers}');
        out.writeln('Max Memory (MB):    ${pool.maxMemoryMb}');
        out.writeln('Recycle Interval:   ${pool.recycleIntervalMinutes} min');
        out.writeln('Recycle Requests:   ${pool.recycleMaxRequests}');
        out.writeln('Auto Restart:       ${pool.autoRestart}');
        out.writeln(
            'Rapid-Fail Limit:   ${pool.rapidFailMaxCrashes} crashes / ${pool.rapidFailWindowSeconds}s');
        out.writeln('Health Check Path:  ${pool.healthCheckPath}');
        out.writeln('Graceful Drain:     ${pool.gracefulDrainMs}ms');
        return 0;

      case 'add':
      case 'create':
      case 'set':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web pool add <name> [options]');
          return 64;
        }
        final name = rest.first;
        final existing = catalog.getPool(name) ?? QudsAppPoolConfig(name: name);
        var workers = existing.workers;
        var maxMem = existing.maxMemoryMb;
        var recycleMin = existing.recycleIntervalMinutes;
        var recycleReq = existing.recycleMaxRequests;
        var autoRestart = existing.autoRestart;
        var rapidMax = existing.rapidFailMaxCrashes;
        var rapidWin = existing.rapidFailWindowSeconds;
        var healthPath = existing.healthCheckPath;
        var drainMs = existing.gracefulDrainMs;

        for (var i = 1; i < rest.length; i++) {
          final a = rest[i];
          if (a == '--workers' && i + 1 < rest.length) {
            workers = int.parse(rest[++i]);
          } else if (a == '--max-memory-mb' && i + 1 < rest.length) {
            maxMem = int.parse(rest[++i]);
          } else if (a == '--recycle-minutes' && i + 1 < rest.length) {
            recycleMin = int.parse(rest[++i]);
          } else if (a == '--recycle-requests' && i + 1 < rest.length) {
            recycleReq = int.parse(rest[++i]);
          } else if (a == '--no-auto-restart') {
            autoRestart = false;
          } else if (a == '--rapid-fail' && i + 1 < rest.length) {
            final parts = rest[++i].split(':');
            rapidMax = int.parse(parts[0]);
            if (parts.length > 1) rapidWin = int.parse(parts[1]);
          } else if (a == '--health-path' && i + 1 < rest.length) {
            healthPath = rest[++i];
          } else if (a == '--drain-ms' && i + 1 < rest.length) {
            drainMs = int.parse(rest[++i]);
          } else if (a == '--json') {
            // handled
          } else {
            err.writeln('Unknown option for `pool add`: $a');
            return 64;
          }
        }
        final saved = catalog.upsertPool(
          QudsAppPoolConfig(
            name: name,
            workers: workers,
            maxMemoryMb: maxMem,
            recycleIntervalMinutes: recycleMin,
            recycleMaxRequests: recycleReq,
            autoRestart: autoRestart,
            rapidFailMaxCrashes: rapidMax,
            rapidFailWindowSeconds: rapidWin,
            healthCheckPath: healthPath,
            gracefulDrainMs: drainMs,
          ),
        );
        if (asJson) {
          out.writeln(const JsonEncoder.withIndent('  ')
              .convert({'ok': true, 'pool': saved.toJson()}));
        } else {
          out.writeln(
            'Saved app pool "${saved.name}" '
            '(workers: ${saved.workers}, maxMem: ${saved.maxMemoryMb}MB, rapidFail: ${saved.rapidFailMaxCrashes}/${saved.rapidFailWindowSeconds}s).',
          );
        }
        return 0;

      case 'recycle':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web pool recycle <name>');
          return 64;
        }
        final res = await client.recyclePool(rest.first);
        if (res == null) {
          err.writeln('No live gateway running.');
          return 1;
        }
        final recycled = (res['recycled'] as List?)?.join(', ') ?? '';
        out.writeln(
          recycled.isEmpty
              ? 'No active sites in pool "${rest.first}" needed recycling.'
              : 'Recycled sites in pool "${rest.first}": $recycled',
        );
        return 0;

      case 'remove':
      case 'rm':
        if (rest.isEmpty) {
          err.writeln('Usage: quds web pool remove <name>');
          return 64;
        }
        final ok = catalog.removePool(rest.first);
        if (!ok) {
          err.writeln('App pool "${rest.first}" not found.');
          return 1;
        }
        out.writeln('Removed app pool "${rest.first}".');
        return 0;

      default:
        err.writeln('Unknown `quds web pool` action: $action');
        printUsage(err);
        return 64;
    }
  } on Object catch (e) {
    err.writeln('Error: $e');
    return 1;
  }
}

// =============================================================================
// `quds web gateway ...`
// =============================================================================

Future<int> _handleGateway(
  List<String> args,
  QudsHostCatalog catalog,
  QudsGatewayClient client,
  String? qudsCliEntrypoint,
  StringSink out,
  StringSink err,
) async {
  void printUsage(StringSink sink) {
    sink.writeln('Usage: quds web gateway <action> [options]');
    sink.writeln(
      '  start [--host 0.0.0.0] [--http-port 8080] [--https-port <p> --tls-cert <pem> --tls-key <pem>] [--in-process]',
    );
    sink.writeln('  status [--json]');
    sink.writeln('  reload');
    sink.writeln('  stop');
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(out);
    return 0;
  }

  final action = args.first;
  final rest = args.skip(1).toList();
  final asJson = rest.contains('--json');

  switch (action) {
    case 'status':
      final st = await client.status();
      if (st == null) {
        if (asJson) {
          out.writeln(jsonEncode({'ok': true, 'running': false}));
        } else {
          out.writeln('Quds Edge Gateway is NOT running.');
        }
        return 0;
      }
      if (asJson) {
        out.writeln(const JsonEncoder.withIndent('  ').convert(st));
        return 0;
      }
      out.writeln('Quds Edge Gateway: RUNNING (PID ${st['pid']})');
      out.writeln('  HTTP:   http://${st['httpHost']}:${st['httpPort']}');
      if ((st['httpsPort'] as num? ?? 0) > 0) {
        out.writeln('  HTTPS:  https://${st['httpHost']}:${st['httpsPort']}');
      }
      out.writeln('  Uptime: ${st['uptimeSeconds']}s');
      final sites = st['sites'];
      if (sites is List && sites.isNotEmpty) {
        out.writeln('  Sites:');
        for (final item in sites) {
          if (item is Map) {
            out.writeln(
              '    - ${item['name']} [${item['state']}] pool=${item['pool']} '
              'upstream=127.0.0.1:${item['upstreamPort']} reqs=${item['requestsHandled']} recycles=${item['totalRecycles']}',
            );
          }
        }
      }
      return 0;

    case 'reload':
      final res = await client.reload();
      if (res == null) {
        err.writeln('Quds Edge Gateway is not running.');
        return 1;
      }
      out.writeln(
          'Reloaded Quds Edge Gateway configuration from ${catalog.catalogFile.path}.');
      return 0;

    case 'stop':
      final res = await client.stop();
      if (res == null) {
        err.writeln('Quds Edge Gateway is not running.');
        return 1;
      }
      out.writeln('Sent graceful stop signal to Quds Edge Gateway.');
      return 0;

    case 'start':
      var host = '0.0.0.0';
      var httpPort = 8080;
      int? httpsPort;
      String? tlsCert;
      String? tlsKey;
      var inProcess = false;

      for (var i = 0; i < rest.length; i++) {
        final a = rest[i];
        if (a == '--host' && i + 1 < rest.length) {
          host = rest[++i];
        } else if ((a == '--http-port' || a == '--port') &&
            i + 1 < rest.length) {
          httpPort = int.parse(rest[++i]);
        } else if (a == '--https-port' && i + 1 < rest.length) {
          httpsPort = int.parse(rest[++i]);
        } else if (a == '--tls-cert' && i + 1 < rest.length) {
          tlsCert = rest[++i];
        } else if (a == '--tls-key' && i + 1 < rest.length) {
          tlsKey = rest[++i];
        } else if (a == '--in-process') {
          inProcess = true;
        } else {
          err.writeln('Unknown option for `gateway start`: $a');
          return 64;
        }
      }

      final gw = QudsEdgeGateway(
        catalog: catalog,
        registry: QudsWebServerRegistry(registryDir: catalog.registryDir),
        httpHost: host,
        httpPort: httpPort,
        httpsPort: httpsPort,
        tlsCertPath: tlsCert,
        tlsKeyPath: tlsKey,
        qudsCliEntrypoint: qudsCliEntrypoint,
        inProcessWorkers: inProcess,
        onLog: out.writeln,
      );
      await gw.start();
      out.writeln('Press Ctrl+C to stop Quds Edge Gateway gracefully.');

      final done = Completer<void>();
      Future<void> shutdown() async {
        if (done.isCompleted) return;
        done.complete();
        await gw.close(force: false);
        out.writeln('Quds Edge Gateway stopped.');
      }

      final sigInt =
          ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown()));
      StreamSubscription<ProcessSignal>? sigTerm;
      if (!Platform.isWindows) {
        sigTerm =
            ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown()));
      }
      await done.future;
      await sigInt.cancel();
      await sigTerm?.cancel();
      return 0;

    default:
      err.writeln('Unknown `quds web gateway` action: $action');
      printUsage(err);
      return 64;
  }
}

// =============================================================================
// `quds web service ...`
// =============================================================================

Future<int> _handleService(
  List<String> args,
  QudsHostCatalog catalog,
  StringSink out,
  StringSink err,
) async {
  void printUsage(StringSink sink) {
    sink.writeln('Usage: quds web service <action> [options]');
    sink.writeln(
      '  generate [--target systemd|windows|launchd] [--name quds-web] [--quds-bin quds] [--http-port 80] [--https-port <p>] [--tls-cert <pem> --tls-key <pem>] [--user <osUser>] [--out <file>]',
    );
    sink.writeln(
      '  web-config [siteDir] [--mode managed-process|reverse-proxy] [--quds-bin C:\\quds\\quds.exe] [--upstream-port 8080] [--out <file>]',
    );
  }

  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    printUsage(out);
    return 0;
  }

  final action = args.first;
  final rest = args.skip(1).toList();

  if (action == 'generate' || action == 'gen') {
    var target = Platform.isWindows
        ? QudsServiceTarget.windows
        : Platform.isMacOS
            ? QudsServiceTarget.launchd
            : QudsServiceTarget.systemd;
    var name = 'quds-web';
    var qudsBin = 'quds';
    var httpPort = 80;
    int? httpsPort;
    String? tlsCert;
    String? tlsKey;
    String? user;
    String? outPath;

    for (var i = 0; i < rest.length; i++) {
      final a = rest[i];
      if (a == '--target' && i + 1 < rest.length) {
        final t = rest[++i].toLowerCase();
        target = switch (t) {
          'systemd' || 'linux' => QudsServiceTarget.systemd,
          'windows' || 'win' => QudsServiceTarget.windows,
          'launchd' || 'macos' || 'darwin' => QudsServiceTarget.launchd,
          _ => throw ArgumentError(
              'Unsupported target "$t". Use systemd|windows|launchd.'),
        };
      } else if (a == '--name' && i + 1 < rest.length) {
        name = rest[++i];
      } else if (a == '--quds-bin' && i + 1 < rest.length) {
        qudsBin = rest[++i];
      } else if (a == '--http-port' && i + 1 < rest.length) {
        httpPort = int.parse(rest[++i]);
      } else if (a == '--https-port' && i + 1 < rest.length) {
        httpsPort = int.parse(rest[++i]);
      } else if (a == '--tls-cert' && i + 1 < rest.length) {
        tlsCert = rest[++i];
      } else if (a == '--tls-key' && i + 1 < rest.length) {
        tlsKey = rest[++i];
      } else if (a == '--user' && i + 1 < rest.length) {
        user = rest[++i];
      } else if (a == '--out' && i + 1 < rest.length) {
        outPath = rest[++i];
      } else {
        err.writeln('Unknown option for `service generate`: $a');
        return 64;
      }
    }

    final exported = QudsServiceExporter.generateOsService(
      target: target,
      serviceName: name,
      qudsExecutable: qudsBin,
      httpPort: httpPort,
      httpsPort: httpsPort,
      tlsCertPath: tlsCert,
      tlsKeyPath: tlsKey,
      registryDir: catalog.registryDir,
      user: user,
    );
    if (outPath != null) {
      final f = File(outPath);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(exported.content);
      out.writeln('Wrote ${f.path}');
      out.writeln('Install: ${exported.installHint}');
    } else {
      out.write(exported.content);
    }
    return 0;
  }

  if (action == 'web-config') {
    var siteDir = '.';
    var mode = QudsWebConfigMode.managedProcess;
    var qudsBin = r'C:\quds\quds.exe';
    var upstreamPort = 8080;
    String? outPath;

    for (var i = 0; i < rest.length; i++) {
      final a = rest[i];
      if (a == '--mode' && i + 1 < rest.length) {
        final m = rest[++i].toLowerCase();
        mode = (m == 'reverse-proxy' || m == 'proxy')
            ? QudsWebConfigMode.reverseProxy
            : QudsWebConfigMode.managedProcess;
      } else if (a == '--quds-bin' && i + 1 < rest.length) {
        qudsBin = rest[++i];
      } else if (a == '--upstream-port' && i + 1 < rest.length) {
        upstreamPort = int.parse(rest[++i]);
      } else if (a == '--out' && i + 1 < rest.length) {
        outPath = rest[++i];
      } else if (!a.startsWith('-')) {
        siteDir = a;
      } else {
        err.writeln('Unknown option for `service web-config`: $a');
        return 64;
      }
    }

    final exported = QudsServiceExporter.generateWebConfig(
      siteDir: siteDir,
      mode: mode,
      qudsExecutable: qudsBin,
      upstreamPort: upstreamPort,
    );
    if (outPath != null) {
      final f = File(outPath);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(exported.content);
      out.writeln('Wrote ${f.path}');
      out.writeln('Hint: ${exported.installHint}');
    } else {
      out.write(exported.content);
    }
    return 0;
  }

  err.writeln('Unknown `quds web service` action: $action');
  printUsage(err);
  return 64;
}

/// Runs in-memory Quds Web integration tests (`tests/*_test.quds`) for a
/// project directory without opening any TCP port (`quds web test [dir]`).
Future<int> runQudsWebTestRunner(
  List<String> args, {
  StringSink? out,
  StringSink? err,
}) async {
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  var projectDir = '.';
  var asJson = false;

  for (final a in args) {
    if (a == '-h' || a == '--help') {
      stdoutSink.writeln('Usage: quds web test [projectDir] [--json]');
      return 0;
    } else if (a == '--json') {
      asJson = true;
    } else if (!a.startsWith('-')) {
      projectDir = a;
    } else {
      stderrSink.writeln('Unknown option for `quds web test`: $a');
      return 64;
    }
  }

  final absDir = Directory(projectDir).absolute;
  if (!absDir.existsSync()) {
    stderrSink.writeln('Project directory does not exist: ${absDir.path}');
    return 1;
  }

  final testsDir = Directory('${absDir.path}${Platform.pathSeparator}tests');
  final testFiles = <File>[];
  if (testsDir.existsSync()) {
    for (final entity in testsDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('_test.quds')) {
        testFiles.add(entity);
      }
    }
  }
  testFiles.sort((a, b) => a.path.compareTo(b.path));

  final engine = QudsWebEngine(
    files: DirectoryWebFileSource(absDir.path),
    systemEnv: Platform.environment,
  );
  final client = QudsWebTestClient(engine);

  final results = <Map<String, Object?>>[];
  var passed = 0;
  var failed = 0;

  try {
    if (testFiles.isEmpty) {
      // Built-in smoke check: verify OpenAPI spec generation & home/health route.
      final openapi = await client.get('/_quds/openapi.json');
      final ok = openapi.statusCode == 200;
      results.add({
        'file': '(builtin-smoke)',
        'ok': ok,
        'status': openapi.statusCode,
      });
      if (ok) {
        passed++;
      } else {
        failed++;
      }
    } else {
      for (final file in testFiles) {
        final sw = Stopwatch()..start();
        final session = QudsSession();
        session.registerHostModule(_buildWebTestHostModule(client));
        try {
          final res = await session.run(
            file.readAsStringSync(),
            file: file.path,
          );
          sw.stop();
          if (res.succeeded) {
            passed++;
            results.add({
              'file': file.path,
              'ok': true,
              'durationMs': sw.elapsedMilliseconds,
            });
          } else {
            failed++;
            results.add({
              'file': file.path,
              'ok': false,
              'error': '${res.error}',
              'durationMs': sw.elapsedMilliseconds,
            });
          }
        } catch (e) {
          sw.stop();
          failed++;
          results.add({
            'file': file.path,
            'ok': false,
            'error': '$e',
            'durationMs': sw.elapsedMilliseconds,
          });
        } finally {
          await session.dispose();
        }
      }
    }
  } finally {
    await engine.shutdown();
  }

  if (asJson) {
    stdoutSink.writeln(const JsonEncoder.withIndent('  ').convert({
      'ok': failed == 0,
      'passed': passed,
      'failed': failed,
      'results': results,
    }));
  } else {
    for (final r in results) {
      final mark = r['ok'] == true ? 'PASS' : 'FAIL';
      stdoutSink.writeln(
          '[$mark] ${r['file']}${r['error'] != null ? ' — ${r['error']}' : ''}');
    }
    stdoutSink.writeln('Summary: $passed passed, $failed failed.');
  }
  return failed == 0 ? 0 : 1;
}

QudsHostModule _buildWebTestHostModule(QudsWebTestClient client) {
  Map<String, Object?> respToMap(QudsTestResponse r) {
    Object? parsedJson;
    try {
      parsedJson = r.json();
    } catch (_) {}
    return {
      'status': r.statusCode,
      'text': r.text,
      'json': parsedJson,
      'headers': r.headers,
      'contentType': r.contentType,
    };
  }

  final b = QudsHostModule.builder(
    'quds:web_test',
    description:
        'In-memory HTTP integration test client for Quds Web projects.',
  );
  b.function(
    'get',
    (p, n, c) async {
      final path = p.isNotEmpty ? '${p[0]}' : '/';
      final headers = n['headers'] is Map
          ? (n['headers'] as Map).map((k, v) => MapEntry('$k', '$v'))
          : const <String, String>{};
      return respToMap(await client.get(path, headers: headers));
    },
    isSync: false,
  );
  b.function(
    'post',
    (p, n, c) async {
      final path = p.isNotEmpty ? '${p[0]}' : '/';
      final body = p.length > 1 ? p[1] : n['json'];
      final headers = n['headers'] is Map
          ? (n['headers'] as Map).map((k, v) => MapEntry('$k', '$v'))
          : const <String, String>{};
      return respToMap(
        await client.post(path, jsonBody: body, headers: headers),
      );
    },
    isSync: false,
  );
  b.function('setBearer', (p, n, c) {
    client.setBearerToken(p.isNotEmpty ? p[0]?.toString() : null);
    return null;
  });
  b.function('clearCookies', (p, n, c) {
    client.clearCookies();
    return null;
  });
  b.function('assertEq', (p, n, c) {
    if (p.length < 2 || p[0] != p[1]) {
      throw StateError(
        'Assertion failed: expected ${p.length > 1 ? p[1] : null}, got ${p.isNotEmpty ? p[0] : null}',
      );
    }
    return true;
  });
  b.function('assertTrue', (p, n, c) {
    if (p.isEmpty || p[0] != true) {
      throw StateError(
        p.length > 1 ? '${p[1]}' : 'Assertion failed: expected true',
      );
    }
    return true;
  });
  return b.build();
}
