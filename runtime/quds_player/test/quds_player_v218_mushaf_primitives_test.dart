import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

/// Builds a minimal valid standard ZIP archive (Deflate method 8) with pure dart:io.
Uint8List _buildTestZip(Map<String, List<int>> entries) {
  final out = BytesBuilder(copy: false);
  final cd = BytesBuilder(copy: false);
  var count = 0;

  for (final e in entries.entries) {
    final nameBytes = utf8.encode(e.key);
    final raw = e.value;
    final comp = ZLibEncoder(raw: true).convert(raw);
    final localOffset = out.length;

    // Local file header (30 bytes + name)
    final lh = ByteData(30);
    lh.setUint32(0, 0x04034b50, Endian.little);
    lh.setUint16(4, 20, Endian.little);
    lh.setUint16(6, 0, Endian.little);
    lh.setUint16(8, 8, Endian.little); // deflate
    lh.setUint16(10, 0, Endian.little);
    lh.setUint16(12, 0, Endian.little);
    lh.setUint32(14, 0, Endian.little);
    lh.setUint32(18, comp.length, Endian.little);
    lh.setUint32(22, raw.length, Endian.little);
    lh.setUint16(26, nameBytes.length, Endian.little);
    lh.setUint16(28, 0, Endian.little);
    out.add(lh.buffer.asUint8List());
    out.add(nameBytes);
    out.add(comp);

    // Central directory header (46 bytes + name)
    final ch = ByteData(46);
    ch.setUint32(0, 0x02014b50, Endian.little);
    ch.setUint16(4, 20, Endian.little);
    ch.setUint16(6, 20, Endian.little);
    ch.setUint16(8, 0, Endian.little);
    ch.setUint16(10, 8, Endian.little);
    ch.setUint16(12, 0, Endian.little);
    ch.setUint16(14, 0, Endian.little);
    ch.setUint32(16, 0, Endian.little);
    ch.setUint32(20, comp.length, Endian.little);
    ch.setUint32(24, raw.length, Endian.little);
    ch.setUint16(28, nameBytes.length, Endian.little);
    ch.setUint16(30, 0, Endian.little);
    ch.setUint16(32, 0, Endian.little);
    ch.setUint16(34, 0, Endian.little);
    ch.setUint16(36, 0, Endian.little);
    ch.setUint32(38, 0, Endian.little);
    ch.setUint32(42, localOffset, Endian.little);
    cd.add(ch.buffer.asUint8List());
    cd.add(nameBytes);
    count++;
  }

  final cdOffset = out.length;
  final cdBytes = cd.toBytes();
  out.add(cdBytes);

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(4, 0, Endian.little);
  eocd.setUint16(6, 0, Endian.little);
  eocd.setUint16(8, count, Endian.little);
  eocd.setUint16(10, count, Endian.little);
  eocd.setUint32(12, cdBytes.length, Endian.little);
  eocd.setUint32(16, cdOffset, Endian.little);
  eocd.setUint16(20, 0, Endian.little);
  out.add(eocd.buffer.asUint8List());

  return out.toBytes();
}

// 1x1 transparent PNG
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  group('Quds Player v2.18.0 generic platform primitives', () {
    test('http_get_text, download_file, and streaming flattened ZIP extraction', () async {
      final prevHttp = HttpOverrides.current;
      HttpOverrides.global = null;
      final tmp = Directory.systemTemp.createTempSync('quds_v218_dl_');
      final zipBytes = _buildTestZip({
        'width_1024/page001.png': _kTinyPng,
        'width_1024/page002.png': _kTinyPng,
        '../evil.txt': utf8.encode('escape'),
      });
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) {
        if (req.uri.path == '/api/timings.json') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'ok': true, 'surah': 1}));
          req.response.close();
        } else if (req.uri.path == '/page003.png') {
          req.response.add(_kTinyPng);
          req.response.close();
        } else if (req.uri.path == '/pages.zip') {
          req.response.headers.contentLength = zipBytes.length;
          req.response.add(zipBytes);
          req.response.close();
        } else {
          req.response.statusCode = 404;
          req.response.close();
        }
      });

      try {
        final base = 'http://127.0.0.1:${server.port}';

        // 1. http_get_text
        final txtRes = await QappHostCapabilityBridge.invoke(
          packageId: 'org.test.dl',
          instanceId: 'inst1',
          workDirPath: tmp.path,
          deniedCapabilities: const <String>{},
          capability: '',
          action: 'http_get_text',
          payload: {'url': '$base/api/timings.json'},
        );
        expect(txtRes['ok'], isTrue);
        expect(txtRes['statusCode'], 200);
        expect(jsonDecode('${txtRes['body']}'), {'ok': true, 'surah': 1});

        // 2. download_file + workdir_file_exists
        final dlRes = await QappHostCapabilityBridge.invoke(
          packageId: 'org.test.dl',
          instanceId: 'inst1',
          workDirPath: tmp.path,
          deniedCapabilities: const <String>{},
          capability: '',
          action: 'download_file',
          payload: {'url': '$base/page003.png', 'relPath': 'pages/page003.png'},
        );
        expect(dlRes['ok'], isTrue);
        expect(dlRes['bytes'], _kTinyPng.length);

        final existsRes = await QappHostCapabilityBridge.invoke(
          packageId: 'org.test.dl',
          instanceId: 'inst1',
          workDirPath: tmp.path,
          deniedCapabilities: const <String>{},
          capability: '',
          action: 'workdir_file_exists',
          payload: {'relPath': 'pages/page003.png'},
        );
        expect(existsRes['exists'], isTrue);

        // 3. download_zip_start + polling download_zip_progress + workdir_dir_count
        final startRes = await QappHostCapabilityBridge.invoke(
          packageId: 'org.test.dl',
          instanceId: 'inst1',
          workDirPath: tmp.path,
          deniedCapabilities: const <String>{},
          capability: '',
          action: 'download_zip_start',
          payload: {
            'taskId': 'bundle_pages',
            'url': '$base/pages.zip',
            'targetDir': 'pages',
            'flatten': true,
          },
        );
        expect(startRes['started'], isTrue);

        Map<String, Object?> prog = const {};
        for (var i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          prog = await QappHostCapabilityBridge.invoke(
            packageId: 'org.test.dl',
            instanceId: 'inst1',
            workDirPath: tmp.path,
            deniedCapabilities: const <String>{},
            capability: '',
            action: 'download_zip_progress',
            payload: {'taskId': 'bundle_pages'},
          );
          if (prog['status'] == 'done' || prog['status'] == 'error') break;
        }
        expect(prog['status'], 'done');
        expect(prog['percent'], 100);
        expect(File('${tmp.path}/pages/page001.png').existsSync(), isTrue);
        expect(File('${tmp.path}/pages/page002.png').existsSync(), isTrue);
        expect(File('${tmp.path}/evil.txt').existsSync(), isFalse);

        final cntRes = await QappHostCapabilityBridge.invoke(
          packageId: 'org.test.dl',
          instanceId: 'inst1',
          workDirPath: tmp.path,
          deniedCapabilities: const <String>{},
          capability: '',
          action: 'workdir_dir_count',
          payload: {'relDir': 'pages', 'suffix': '.png'},
        );
        expect(cntRes['count'], 3);
      } finally {
        HttpOverrides.global = prevHttp;
        await server.close(force: true);
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      }
    });

    test('seekable media playback, status, seek, pause, and resume delegate bridge', () async {
      var lastStartMs = -1;
      var curPos = 0;
      var paused = false;
      var playing = false;

      QappHostCapabilityBridge.setPlatformDelegate(
        QappPlatformCapabilityDelegate(
          onPlayMediaSeekable: (pkg, url, title, body, stopLabel, startMs) async {
            lastStartMs = startMs;
            curPos = startMs;
            playing = true;
            paused = false;
            return {'ok': true, 'played': true, 'startMs': startMs};
          },
          onGetAudioStatus: () async => {
            'ok': true,
            'playing': playing,
            'paused': paused,
            'preparing': false,
            'positionMs': curPos,
            'durationMs': 180000,
          },
          onSeekAudio: (ms) async {
            curPos = ms;
            return true;
          },
          onPauseAudio: () async {
            playing = false;
            paused = true;
            return true;
          },
          onResumeAudio: () async {
            playing = true;
            paused = false;
            return true;
          },
        ),
      );

      final playRes = await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: 'alarms',
        action: 'audio_play_file',
        payload: {
          'soundFile': 'https://example.com/recitation.mp3',
          'title': 'Track',
          'startMs': 42500,
        },
      );
      expect(playRes['ok'], isTrue);
      expect(lastStartMs, 42500);

      final st1 = await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_get_status',
        payload: const {},
      );
      expect(st1['playing'], isTrue);
      expect(st1['positionMs'], 42500);

      await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_seek',
        payload: {'positionMs': 91000},
      );
      await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_pause',
        payload: const {},
      );
      final st2 = await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_get_status',
        payload: const {},
      );
      expect(st2['paused'], isTrue);
      expect(st2['positionMs'], 91000);

      await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_resume',
        payload: const {},
      );
      final st3 = await QappHostCapabilityBridge.invoke(
        packageId: 'org.test.audio',
        instanceId: 'a1',
        workDirPath: '',
        deniedCapabilities: const <String>{},
        capability: '',
        action: 'audio_get_status',
        payload: const {},
      );
      expect(st3['playing'], isTrue);

      QappHostCapabilityBridge.setPlatformDelegate(
        const QappPlatformCapabilityDelegate(),
      );
    });

    testWidgets('ui.image loads fileBytesLoader, renders highlights & invert, and dispatches normalized tap coords', (tester) async {
      String? tappedAction;
      Map<String, Object?>? tappedPayload;

      final renderer = QudsSduiRenderer.fromHandler(
        onAction: (action, payload) async {
          tappedAction = action;
          tappedPayload = payload;
        },
        fileBytesLoader: (relPath) =>
            relPath == 'pages/page001.png' ? _kTinyPng : null,
      );

      final tree = {
        'type': 'image',
        'file': 'pages/page001.png',
        'aspectRatio': 1.0,
        'width': 200,
        'height': 200,
        'invert': true,
        'onTap': 'page_tap',
        'onTapCoords': true,
        'payload': {'page': 1},
        'highlights': [
          {'x0': 0.1, 'y0': 0.2, 'x1': 0.9, 'y1': 0.3, 'color': '#66F59E0B'},
        ],
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (ctx) => renderer.render(ctx, tree),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(ColorFiltered), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      final center = tester.getCenter(find.byType(Image));
      await tester.tapAt(center);
      await tester.pump();

      expect(tappedAction, 'page_tap');
      expect(tappedPayload?['page'], 1);
      final nx = (tappedPayload?['nx'] as num).toDouble();
      final ny = (tappedPayload?['ny'] as num).toDouble();
      expect(nx, closeTo(0.5, 0.05));
      expect(ny, closeTo(0.5, 0.05));
    });
  });
}
