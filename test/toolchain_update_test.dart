@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';
import 'package:quds/src/toolchain_update.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late Directory remote;
  late Directory checkout;
  late Directory author;
  Future<String> git(Directory dir, List<String> args) async {
    final run = await Process.run('git', ['-C', dir.path, ...args]);
    if (run.exitCode != 0) throw StateError('${run.stdout}${run.stderr}');
    return '${run.stdout}'.trim();
  }

  Future<void> commit(Directory dir, String content) async {
    File('${dir.path}/value').writeAsStringSync(content);
    await git(dir, ['add', 'value']);
    await git(dir, [
      '-c',
      'user.name=Test',
      '-c',
      'user.email=test@example.invalid',
      'commit',
      '-m',
      content
    ]);
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('quds-update-');
    remote = Directory('${root.path}/origin')..createSync();
    author = Directory('${root.path}/author')..createSync();
    checkout = Directory('${root.path}/checkout');
    await git(remote, ['init', '--bare', '--initial-branch=main']);
    await git(author, ['init', '--initial-branch=main']);
    await commit(author, 'first');
    await git(author, ['remote', 'add', 'origin', remote.path]);
    await git(author, ['push', 'origin', 'main']);
    await git(root, ['clone', remote.path, checkout.path]);
  });
  tearDown(() => root.deleteSync(recursive: true));
  test('clean checkout fast-forwards and a repeated update is idempotent',
      () async {
    await commit(author, 'second');
    await git(author, ['push', 'origin', 'main']);
    expect(await updateCompilerCheckout(checkout, report: (_) {}), true);
    expect(File('${checkout.path}/value').readAsStringSync(), 'second');
    expect(await updateCompilerCheckout(checkout, report: (_) {}), true);
  });
  test('tracked changes are preserved and block update', () async {
    File('${checkout.path}/value').writeAsStringSync('local');
    expect(await updateCompilerCheckout(checkout, report: (_) {}), false);
    expect(File('${checkout.path}/value').readAsStringSync(), 'local');
  });
  test('divergence preserves both local commit and files', () async {
    await commit(checkout, 'local');
    final head = await git(checkout, ['rev-parse', 'HEAD']);
    await commit(author, 'remote');
    await git(author, ['push', 'origin', 'main']);
    expect(await updateCompilerCheckout(checkout, report: (_) {}), false);
    expect(await git(checkout, ['rev-parse', 'HEAD']), head);
    expect(File('${checkout.path}/value').readAsStringSync(), 'local');
  });
  test('detached checkout may safely fast-forward', () async {
    await git(checkout, ['checkout', '--detach']);
    await commit(author, 'second');
    await git(author, ['push', 'origin', 'main']);
    expect(await updateCompilerCheckout(checkout, report: (_) {}), true);
    expect(File('${checkout.path}/value').readAsStringSync(), 'second');
  });
  test('missing remote fails without installing or altering HEAD', () async {
    final head = await git(checkout, ['rev-parse', 'HEAD']);
    await git(
        checkout, ['remote', 'set-url', 'origin', '${root.path}/missing']);
    expect(await updateCompilerCheckout(checkout, report: (_) {}), false);
    expect(await git(checkout, ['rev-parse', 'HEAD']), head);
  });
  test('archive installation gives an explicit no-update route', () async {
    final archive = Directory('${root.path}/archive')..createSync();
    final messages = <String>[];
    expect(await updateCompilerCheckout(archive, report: messages.add), false);
    expect(messages.join(), contains('--no-update'));
  });

  group('pub.dev version comparison and update notifications', () {
    test('compareQudsVersions handles SemVer and prerelease precedence', () {
      expect(
          compareQudsVersions('0.1.0-alpha.2', '0.1.0-alpha.4'), lessThan(0));
      expect(compareQudsVersions('0.1.0-alpha.10', '0.1.0-alpha.2'),
          greaterThan(0));
      expect(compareQudsVersions('0.1.0-alpha.4', '0.1.0-beta.1'), lessThan(0));
      expect(compareQudsVersions('0.1.0-beta.1', '0.1.0'), lessThan(0));
      expect(compareQudsVersions('0.1.0+1', '0.1.0+2'), 0);
      expect(compareQudsVersions('1.0.0', '0.9.9'), greaterThan(0));
    });

    test('selectLatestPubVersion respects prerelease and stable tracks', () {
      const preOnly = ['0.1.0-alpha.1', '0.1.0-alpha.2', '0.1.0-alpha.4'];
      expect(
        selectLatestPubVersion(preOnly, currentVersion: '0.1.0-alpha.2'),
        '0.1.0-alpha.4',
      );

      const mixed = [
        '0.1.0-alpha.2',
        '0.1.0-alpha.4',
        '0.1.0',
        '0.2.0-alpha.1',
      ];
      expect(
        selectLatestPubVersion(mixed, currentVersion: '0.1.0-alpha.2'),
        '0.1.0',
      );
      expect(
        selectLatestPubVersion(mixed, currentVersion: '0.1.0'),
        '0.1.0',
      );
      expect(
        selectLatestPubVersion(
          mixed,
          currentVersion: '0.1.0',
          includePrerelease: true,
        ),
        '0.2.0-alpha.1',
      );
    });

    test(
        'checkForQudsUpdate queries pub API, caches result, and skips retracted',
        () async {
      var requests = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        requests++;
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'name': 'quds',
            'versions': [
              {'version': '0.1.0-alpha.2'},
              {'version': '0.1.0-alpha.4'},
              {'version': '0.1.0-alpha.5', 'retracted': true},
            ],
          }));
        req.response.close();
      });

      final cacheFile = File('${root.path}/cache/update_check.json');
      final apiUrl = 'http://127.0.0.1:${server.port}/api/packages/quds';

      final first = await checkForQudsUpdate(
        currentVersion: '0.1.0-alpha.2',
        apiUrlOverride: apiUrl,
        cacheFileOverride: cacheFile,
        environment: const {},
      );
      expect(first, isNotNull);
      expect(first!.hasUpdate, isTrue);
      expect(first.latestVersion, '0.1.0-alpha.4');
      expect(first.fromCache, isFalse);
      expect(requests, 1);

      // Second call uses local cache without hitting the HTTP server again.
      final second = await checkForQudsUpdate(
        currentVersion: '0.1.0-alpha.2',
        apiUrlOverride: apiUrl,
        cacheFileOverride: cacheFile,
        environment: const {},
      );
      expect(second, isNotNull);
      expect(second!.hasUpdate, isTrue);
      expect(second.latestVersion, '0.1.0-alpha.4');
      expect(second.fromCache, isTrue);
      expect(requests, 1);

      // Opt-out disables update checks cleanly.
      final optedOut = await checkForQudsUpdate(
        currentVersion: '0.1.0-alpha.2',
        apiUrlOverride: apiUrl,
        cacheFileOverride: cacheFile,
        environment: const {'QUDS_NO_UPDATE_CHECK': '1'},
      );
      expect(optedOut, isNull);
    });

    test('quds --version and quds update --check report newer pub.dev version',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'name': 'quds',
            'versions': [
              {'version': '0.1.0-alpha.4'},
              {'version': '9.9.9'},
            ],
          }));
        req.response.close();
      });

      final home = Directory('${root.path}/cli_home')..createSync();
      final env = <String, String>{
        'HOME': home.path,
        'USERPROFILE': home.path,
        'QUDS_UPDATE_API_URL':
            'http://127.0.0.1:${server.port}/api/packages/quds',
        'CI': '',
      };

      final versionRun = await Process.run(
        Platform.resolvedExecutable,
        ['${Directory.current.path}/bin/quds.dart', '--version'],
        environment: env,
      );
      expect(versionRun.exitCode, 0, reason: '${versionRun.stderr}');
      expect('${versionRun.stdout}', contains('Quds CLI'));
      expect('${versionRun.stderr}', contains('Update available:'));
      expect('${versionRun.stderr}', contains('9.9.9'));
      expect('${versionRun.stderr}', contains('quds update'));

      final checkRun = await Process.run(
        Platform.resolvedExecutable,
        ['${Directory.current.path}/bin/quds.dart', 'update', '--check'],
        environment: env,
      );
      expect(checkRun.exitCode, 0, reason: '${checkRun.stderr}');
      expect('${checkRun.stdout}', contains('Update available:'));
      expect('${checkRun.stdout}', contains('9.9.9'));
      expect('${checkRun.stdout}', contains('quds update'));
    });
  });
}
