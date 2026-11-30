import 'dart:io';

import 'package:quds/web_server.dart';
import 'package:test/test.dart';

void main() {
  group('QudsWebStartupRunner & QudsHttpServer startup lifecycle', () {
    late Directory tmpDir;

    setUp(() {
      tmpDir = Directory.systemTemp.createTempSync('quds_startup_test_');
      Directory('${tmpDir.path}/app').createSync(recursive: true);
      File('${tmpDir.path}/app/index.quds').writeAsStringSync('''
onGet(req: Object, res: Object):
    return map:
        "ok": true
''');
    });

    tearDown(() {
      if (tmpDir.existsSync()) {
        tmpDir.deleteSync(recursive: true);
      }
    });

    test(
        'mode: once runs on first boot, skips second boot, and runs on forced trigger',
        () async {
      File('${tmpDir.path}/startup.quds').writeAsStringSync('''
use quds:startup as s

prev = s.readFile("data/boot_count.txt") ?? "0"
nextVal = ((prev.trim() to? int) ?? 0) + 1
s.writeFile("data/boot_count.txt", nextVal.toString())
s.log("Boot count is " + nextVal.toString())
''');

      // 1st server boot -> auto-runs startup.quds
      final server1 = QudsHttpServer(rootDir: tmpDir.path, port: 0);
      await server1.start();
      expect(server1.lastStartupResult?.executed, isTrue);
      expect(server1.lastStartupResult?.ok, isTrue);
      expect(
          File('${tmpDir.path}/data/boot_count.txt').readAsStringSync(), '1');
      await server1.close(force: true);

      // 2nd server boot -> skipped automatically because mode == once
      final server2 = QudsHttpServer(rootDir: tmpDir.path, port: 0);
      await server2.start();
      expect(server2.lastStartupResult?.executed, isFalse);
      expect(server2.lastStartupResult?.skipped, isTrue);
      expect(
          File('${tmpDir.path}/data/boot_count.txt').readAsStringSync(), '1');
      await server2.close(force: true);

      // Manual forced trigger -> executes again
      final forced = await QudsWebStartupRunner.runIfNeeded(
        tmpDir.path,
        force: true,
        trigger: 'panel_api',
      );
      expect(forced.executed, isTrue);
      expect(forced.ok, isTrue);
      expect(forced.state.runCount, 2);
      expect(
          File('${tmpDir.path}/data/boot_count.txt').readAsStringSync(), '2');
    });

    test(
        'mode: every_boot runs on every boot and mode: manual skips automatic boot',
        () async {
      File('${tmpDir.path}/startup.quds').writeAsStringSync('''
use quds:startup as s
prev = s.readFile("count.txt") ?? "0"
s.writeFile("count.txt", (((prev.trim() to? int) ?? 0) + 1).toString())
''');

      QudsWebStartupRunner.updateConfigInYaml(
        tmpDir.path,
        mode: QudsStartupMode.everyBoot,
        script: 'startup.quds',
      );

      final r1 = await QudsWebStartupRunner.runIfNeeded(tmpDir.path);
      final r2 = await QudsWebStartupRunner.runIfNeeded(tmpDir.path);
      expect(r1.executed, isTrue);
      expect(r2.executed, isTrue);
      expect(File('${tmpDir.path}/count.txt').readAsStringSync(), '2');

      // Switch to manual
      QudsWebStartupRunner.updateConfigInYaml(
        tmpDir.path,
        mode: QudsStartupMode.manual,
        script: 'startup.quds',
      );
      final r3 = await QudsWebStartupRunner.runIfNeeded(tmpDir.path);
      expect(r3.skipped, isTrue);
      expect(File('${tmpDir.path}/count.txt').readAsStringSync(), '2');
    });

    test(
        'executes whitelisted craft command and blocks disallowed shell commands',
        () async {
      Directory('${tmpDir.path}/cli/commands').createSync(recursive: true);
      File('${tmpDir.path}/cli/commands/seed_init.quds').writeAsStringSync('''
use quds:cli as cli
commandName = "seed_init"
description = "Seed initial data"

run(args: Object, flags: Object):
    cli.writeFile("seeded.txt", "ready")
    cli.info("Seeded!")
''');

      QudsWebStartupRunner.updateConfigInYaml(
        tmpDir.path,
        mode: QudsStartupMode.once,
        commands: const ['craft seed_init'],
      );

      final okRes = await QudsWebStartupRunner.runIfNeeded(tmpDir.path);
      expect(okRes.ok, isTrue);
      expect(File('${tmpDir.path}/seeded.txt').readAsStringSync(), 'ready');

      // Block arbitrary shell command
      QudsWebStartupRunner.updateConfigInYaml(
        tmpDir.path,
        mode: QudsStartupMode.once,
        commands: const ['rm -rf /'],
        resetRunState: true,
      );
      final blocked = await QudsWebStartupRunner.runIfNeeded(tmpDir.path);
      expect(blocked.ok, isFalse);
      expect(blocked.error, contains('Disallowed startup command'));
    });
  });
}
