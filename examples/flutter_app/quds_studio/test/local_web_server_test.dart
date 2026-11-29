import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/projects_web_studio.dart';
import 'package:quds_studio/studio_web_server.dart';

class _RealLoopbackHttpOverrides extends HttpOverrides {}

Future<({int status, String body, HttpHeaders headers})> _httpRequest(
  String method,
  String url, {
  Map<String, String>? headers,
  String? body,
}) async {
  return HttpOverrides.runWithHttpOverrides(() async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(method, Uri.parse(url));
      req.followRedirects = false;
      headers?.forEach(req.headers.set);
      if (body != null) {
        req.add(utf8.encode(body));
      }
      final res = await req.close();
      final text = await utf8.decodeStream(res);
      return (status: res.statusCode, body: text, headers: res.headers);
    } finally {
      client.close(force: true);
    }
  }, _RealLoopbackHttpOverrides());
}

void main() {
  test(
    'StudioLocalWebServerController serves full Quds Med Portal on loopback with live hot-swap, SSR SVG, POST endpoints, and ETag/304 cache invalidation',
    () async {
      final ws = buildQudsMedWebServerProject();
      expect(isQudsWebWorkspace(ws), isTrue);

      final ctrl = StudioLocalWebServerController(workspaceGetter: () => ws);
      final started = await ctrl.start(preferredPort: 0);
      expect(started, isTrue, reason: ctrl.lastError);
      expect(ctrl.isRunning, isTrue);
      final base = ctrl.localUrl!;
      expect(base, startsWith('http://127.0.0.1:'));

      try {
        // 1. Dashboard SSR
        final home = await _httpRequest('GET', '$base/');
        expect(home.status, 200, reason: home.body);
        expect(home.body, contains('بوابة قُدس الطبية'));
        expect(home.body, contains('خالد منصور'));
        expect(home.body, contains('mobile-bottom-nav'));
        expect(home.body, contains('HMAC:'));

        // 2. Static CSS asset
        final css = await _httpRequest('GET', '$base/css/portal.css');
        expect(css.status, 200, reason: css.body);
        expect(css.body, contains('.mobile-bottom-nav'));

        // 3. Patients index & detail EHR
        final patientsPage = await _httpRequest('GET', '$base/patients');
        expect(patientsPage.status, 200, reason: patientsPage.body);
        expect(patientsPage.body, contains('فاطمة الزهراء'));

        final detail = await _httpRequest('GET', '$base/patients/101');
        expect(detail.status, 200, reason: detail.body);
        expect(detail.body, contains('خالد منصور'));
        expect(detail.body, contains('HMAC-SHA256'));

        // 4. NEWS2 Triage Calculator
        final triage = await _httpRequest(
          'GET',
          '$base/triage?hr=134&spo2=89&bp=86&gfr=38',
        );
        expect(triage.status, 200, reason: triage.body);
        expect(triage.body, contains('badge-CRITICAL'));

        // 5. Pharmacy & Renal-adjusted Prescription POST
        final pharm = await _httpRequest('GET', '$base/pharmacy');
        expect(pharm.status, 200, reason: pharm.body);
        expect(pharm.body, contains('Vancomycin IV'));

        final rxPost = await _httpRequest(
          'POST',
          '$base/pharmacy/prescribe',
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'patientId': 104,
            'drug': 'Cefepime IV',
            'baseDoseMg': 2000,
            'frequency': 'كل 12 ساعة',
          }),
        );
        expect(rxPost.status, 201, reason: rxPost.body);
        final rxJson = jsonDecode(rxPost.body) as Map<String, dynamic>;
        expect(rxJson['ok'], isTrue);
        // Patient #104 has eGFR=36 -> factor 0.5 -> 2000 * 0.5 = 1000mg
        expect((rxJson['prescription'] as Map)['adjustedDoseMg'], 1000);

        // 6. Server-rendered SVG charts via quds:viz
        final analytics = await _httpRequest('GET', '$base/analytics');
        expect(analytics.status, 200, reason: analytics.body);
        expect(analytics.body, contains('<svg'));

        // 7. Create Patient Profile POST -> GET newly created EHR
        final created = await _httpRequest(
          'POST',
          '$base/patients/create_profile',
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'name': 'ليلى محمود',
            'department': 'العناية القلبية CCU',
            'age': 49,
            'hr': 126,
            'spo2': 90,
            'bp': 92,
            'dia': 58,
          }),
        );
        expect(created.status, 201);
        final createdJson = jsonDecode(created.body) as Map<String, dynamic>;
        expect(createdJson['ok'], isTrue);
        expect(createdJson['tier'], 'CRITICAL');
        final newId = (createdJson['patient'] as Map)['id'];
        final newEhr = await _httpRequest('GET', '$base/patients/$newId');
        expect(newEhr.status, 200);
        expect(newEhr.body, contains('ليلى محمود'));

        // 8. REST API + ETag + 304 + Cache Version Bump
        final api1 = await _httpRequest('GET', '$base/api/patients');
        expect(api1.status, 200);
        final etag = api1.headers.value(HttpHeaders.etagHeader);
        expect(etag, isNotNull);
        final apiJson1 = jsonDecode(api1.body) as Map<String, dynamic>;
        expect(apiJson1['cache_version'], 'v1');

        final api304 = await _httpRequest(
          'GET',
          '$base/api/patients',
          headers: {'if-none-match': etag!},
        );
        expect(api304.status, 304);

        ctrl.bumpCacheVersion();
        expect(ctrl.cacheVersion, 'v2');

        final apiAfterBump = await _httpRequest(
          'GET',
          '$base/api/patients',
          headers: {'if-none-match': etag},
        );
        expect(apiAfterBump.status, 200);
        final apiJson2 = jsonDecode(apiAfterBump.body) as Map<String, dynamic>;
        expect(apiJson2['cache_version'], 'v2');

        // 9. CSV Export
        final csv = await _httpRequest('GET', '$base/api/export.csv');
        expect(csv.status, 200);
        expect(csv.body, startsWith('id,name,department,bed'));
        expect(csv.body, contains('ليلى محمود'));

        // 10. Live Hot-Swap: editing app/index.qhtml in workspace takes effect immediately!
        final originalIndex = ws.readFile('app/index.qhtml')!;
        ws.writeFile(
          'app/index.qhtml',
          originalIndex.replaceFirst(
            'غرفة القيادة السريرية — بوابة قُدس الطبية',
            'تحديث حي فوري من محرّر Quds Studio!',
          ),
        );
        final homeEdited = await _httpRequest('GET', '$base/');
        expect(homeEdited.status, 200);
        expect(
            homeEdited.body, contains('تحديث حي فوري من محرّر Quds Studio!'));

        // 11. Favicon fast-path returns 204 instantly without running SSR 404
        final fav = await _httpRequest('GET', '$base/favicon.ico');
        expect(fav.status, 204);

        // 12. Warm navigation benchmark across all 5 mobile tabs
        final navSw = Stopwatch()..start();
        for (final p in [
          '/',
          '/patients',
          '/triage',
          '/pharmacy',
          '/analytics'
        ]) {
          final r = await _httpRequest('GET', '$base$p');
          expect(r.status, 200, reason: '$p failed: ${r.body}');
        }
        navSw.stop();
        // ignore: avoid_print
        print(
            'Warm 5-page navigation total: ${navSw.elapsedMilliseconds}ms (avg ${(navSw.elapsedMilliseconds / 5).toStringAsFixed(1)}ms/page)');
        expect(navSw.elapsedMilliseconds, lessThan(1500));

        expect(ctrl.totalRequests, greaterThanOrEqualTo(15));
        expect(ctrl.logs, isNotEmpty);
      } finally {
        await ctrl.stop();
        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'QudsStudioWebServerCard renders stopped and running local URL controls cleanly',
    (tester) async {
      final ws = buildQudsMedWebServerProject();
      final ctrl = StudioLocalWebServerController(workspaceGetter: () => ws);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                child: QudsStudioWebServerCard(
                  controller: ctrl,
                  isArabic: true,
                  isDark: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(
          find.byKey(const Key('quds_studio_web_server_card')), findsOneWidget);
      expect(
          find.byKey(const Key('btn_start_local_web_server')), findsOneWidget);

      await tester.runAsync(() => ctrl.start(preferredPort: 0));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('quds_web_local_url_text')), findsOneWidget);
      expect(
          find.byKey(const Key('btn_open_local_web_browser')), findsOneWidget);
      expect(find.byKey(const Key('btn_copy_local_web_url')), findsOneWidget);
      expect(find.byKey(const Key('btn_bump_web_cache')), findsOneWidget);
      expect(
          find.byKey(const Key('btn_stop_local_web_server')), findsOneWidget);

      await tester.runAsync(() => ctrl.stop());
      await tester.pumpAndSettle();
      expect(
          find.byKey(const Key('btn_start_local_web_server')), findsOneWidget);
    },
  );
}
