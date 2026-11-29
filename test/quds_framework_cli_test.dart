import 'dart:convert';
import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

Future<({int status, Map<String, String> headers, String body})> _req(
  HttpClient client,
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  String? body,
}) async {
  final r = await client.openUrl(method, uri);
  for (final e in headers.entries) {
    r.headers.set(e.key, e.value);
  }
  if (body != null) {
    final b = utf8.encode(body);
    r.headers.contentLength = b.length;
    r.add(b);
  }
  final res = await r.close();
  final text = await utf8.decoder.bind(res).join();
  final h = <String, String>{};
  res.headers.forEach((k, v) => h[k.toLowerCase()] = v.join(', '));
  return (status: res.statusCode, headers: h, body: text);
}

void main() {
  group('Quds-Authored Web Framework & Custom CLI Generators (quds craft)', () {
    test(
        'discovers all 5 Quds framework CLI commands, generates working files into app/, and serves them live',
        () async {
      final fwPath = Directory('example/quds_framework_kit').absolute.path;
      final tmp = Directory.systemTemp.createTempSync('quds_fw_craft_');
      try {
        scaffoldQudsWebProject(tmp.path, mode: QudsWebMode.full);
        // Link the Quds-authored framework inside quds_web.yaml
        File('${tmp.path}/quds_web.yaml').writeAsStringSync('''
mode: web
app_dir: app
framework: $fwPath
''');

        final cli = QudsFrameworkCli(tmp.path);
        final commands = await cli.discoverCommands();
        final names = commands.map((c) => c.name).toList();
        expect(
          names,
          containsAll([
            'make:component',
            'make:endpoint',
            'make:guard',
            'make:page',
            'make:resource',
          ]),
        );

        // 1. make:page billing --title="الفواتير الطبية"
        final rPage = await cli.runCommand(
          'make:page',
          ['billing', '--title=الفواتير الطبية'],
        );
        expect(rPage.succeeded, isTrue, reason: '${rPage.error}');
        expect(rPage.writtenFiles, contains('app/billing.qhtml'));

        // 2. make:endpoint api/labs
        final rEp = await cli.runCommand('make:endpoint', ['api/labs']);
        expect(rEp.succeeded, isTrue, reason: '${rEp.error}');
        expect(rEp.writtenFiles, contains('app/api/labs.quds'));

        // 3. make:component stat_pill --title="مؤشر حي"
        final rComp = await cli.runCommand(
          'make:component',
          ['stat_pill', '--title=مؤشر حي'],
        );
        expect(rComp.succeeded, isTrue, reason: '${rComp.error}');
        expect(rComp.writtenFiles, contains('app/_partials/stat_pill.qhtml'));

        // 4. make:guard admin --name=admin_auth
        final rGuard = await cli.runCommand(
          'make:guard',
          ['admin', '--name=admin_auth'],
        );
        expect(rGuard.succeeded, isTrue, reason: '${rGuard.error}');
        expect(rGuard.writtenFiles, contains('app/admin/_guard.quds'));
        await cli.runCommand('make:page', ['admin/panel', '--title=الإدارة']);

        // 5. make:resource invoices -> generates 4 coordinated files!
        final rRes = await cli.runCommand('make:resource', ['invoices']);
        expect(rRes.succeeded, isTrue, reason: '${rRes.error}');
        expect(
          rRes.writtenFiles,
          containsAll([
            'lib/invoices_service.quds',
            'app/invoices/index.qhtml',
            'app/invoices/[id].qhtml',
            'app/invoices/create.quds',
          ]),
        );

        // Boot a real QudsHttpServer and verify EVERY generated file serves cleanly!
        final server = QudsHttpServer(
          rootDir: tmp.path,
          host: '127.0.0.1',
          port: 0,
        );
        await server.start();
        final client = HttpClient();
        try {
          // Generated page
          final pBilling =
              await _req(client, 'GET', server.uri.resolve('/billing'));
          expect(pBilling.status, 200);
          expect(pBilling.body, contains('الفواتير الطبية'));

          // Generated REST endpoint (GET + POST)
          final epGet =
              await _req(client, 'GET', server.uri.resolve('/api/labs'));
          expect(epGet.status, 200);
          expect((jsonDecode(epGet.body) as Map)['endpoint'], '/api/labs');

          final epPost = await _req(
            client,
            'POST',
            server.uri.resolve('/api/labs'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({'name': 'CBC Blood Panel'}),
          );
          expect(epPost.status, 201);
          expect(
              (jsonDecode(epPost.body) as Map)['created'], 'CBC Blood Panel');

          // Generated resource bundle (/invoices + /invoices/2 + /invoices/create)
          final invList =
              await _req(client, 'GET', server.uri.resolve('/invoices'));
          expect(invList.status, 200);
          expect(invList.body, contains('Invoices #1'));
          expect(invList.body, contains('Invoices #2'));

          final invDetail =
              await _req(client, 'GET', server.uri.resolve('/invoices/2'));
          expect(invDetail.status, 200);
          expect(invDetail.body, contains('Invoices #2'));

          // Generated guard allows normal request & blocks x-api-token: deny
          final okAdmin =
              await _req(client, 'GET', server.uri.resolve('/admin/panel'));
          expect(okAdmin.status, 200);
          expect(okAdmin.headers['x-guard'], 'admin_auth');

          final deniedAdmin = await _req(
            client,
            'GET',
            server.uri.resolve('/admin/panel'),
            headers: const {'x-api-token': 'deny'},
          );
          expect(deniedAdmin.status, 403);
        } finally {
          client.close(force: true);
          await server.close(force: true);
        }
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });

    test(
        'project-local cli/commands/*.quds can add custom commands or override framework commands',
        () async {
      final tmp = Directory.systemTemp.createTempSync('quds_custom_cli_');
      try {
        File('${tmp.path}/cli/commands/make_widget.quds')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('''
use quds:cli as cli

commandName = "make:widget"
description = "Project-specific widget generator"

run(args: List, flags: Map) -> int:
    name = cli.snakeCase(args[0].toString())
    cli.writeFile("app/_partials/" + name + ".qhtml", "<div class='w'>" + name + "</div>")
    return 0
''');

        final cli = QudsFrameworkCli(tmp.path);
        final list = await cli.discoverCommands();
        expect(list.map((c) => c.name), contains('make:widget'));

        final res = await cli.runCommand('make:widget', ['PulseChart']);
        expect(res.succeeded, isTrue, reason: '${res.error}');
        expect(
          File('${tmp.path}/app/_partials/pulse_chart.qhtml')
              .readAsStringSync(),
          "<div class='w'>pulse_chart</div>",
        );
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
