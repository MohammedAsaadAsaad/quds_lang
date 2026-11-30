import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/projects_web_sites.dart';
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

  test(
    'All 6 new Quds Web website templates serve real SSR pages, POST mutations, HTTP 302 redirects, and JSON APIs locally',
    () async {
      // 1. E-Commerce Store
      final shopWs = buildQudsEcommerceWebProject();
      expect(isQudsWebWorkspace(shopWs), isTrue);
      var activeWs = shopWs;
      final ctrl =
          StudioLocalWebServerController(workspaceGetter: () => activeWs);
      expect(await ctrl.start(preferredPort: 0), isTrue, reason: ctrl.lastError);
      final base = ctrl.localUrl!;

      try {
        expect(ctrl.quickRoutes.any((r) => r.$1 == '/cart'), isTrue);
        final shopHome = await _httpRequest('GET', '$base/');
        expect(shopHome.status, 200, reason: shopHome.body);
        expect(shopHome.body, contains('متجر قُدس'));

        final addCart = await _httpRequest(
          'POST',
          '$base/cart/add',
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: 'productId=1',
        );
        expect(addCart.status, 302, reason: addCart.body);
        final cartApi = await _httpRequest('GET', '$base/api/cart');
        expect(cartApi.status, 200, reason: cartApi.body);
        expect(jsonDecode(cartApi.body)['count'], 1);

        // 2. Kanban Board (live workspace switch without dropping port!)
        activeWs = buildQudsKanbanWebProject();
        await ctrl.syncWorkspaceIfNeeded();
        expect(ctrl.quickRoutes.any((r) => r.$1 == '/api/tasks'), isTrue);
        final kanbanHome = await _httpRequest('GET', '$base/');
        expect(kanbanHome.status, 200, reason: kanbanHome.body);
        expect(kanbanHome.body, contains('كانبان'));
        final newTask = await _httpRequest(
          'POST',
          '$base/tasks/create',
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body:
              'title=Deploy+Quds&owner=Ali&priority=${Uri.encodeQueryComponent('عالية')}',
        );
        expect(newTask.status, 302, reason: newTask.body);
        final tasksApi = await _httpRequest('GET', '$base/api/tasks');
        expect(tasksApi.status, 200, reason: tasksApi.body);
        expect(tasksApi.body, contains('Deploy Quds'));

        // 3. Tech Blog CMS
        activeWs = buildQudsBlogWebProject();
        await ctrl.syncWorkspaceIfNeeded();
        final blogHome = await _httpRequest('GET', '$base/');
        expect(blogHome.status, 200, reason: blogHome.body);
        expect(blogHome.body, contains('مدونة قُدس'));
        final postPage = await _httpRequest('GET', '$base/post/quds-web-intro');
        expect(postPage.status, 200, reason: postPage.body);
        expect(postPage.body, contains('Quds Web'));

        // 4. Interactive Quiz Academy LMS
        activeWs = buildQudsAcademyWebProject();
        await ctrl.syncWorkspaceIfNeeded();
        final quizPage = await _httpRequest('GET', '$base/quiz');
        expect(quizPage.status, 200, reason: quizPage.body);
        final submitQuiz = await _httpRequest(
          'POST',
          '$base/quiz/submit',
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: 'student=Ahmad&q1=var&q2=qhtml&q3=ed25519&q4=qweb_new',
        );
        expect(submitQuiz.status, 302, reason: submitQuiz.body);
        final boardApi = await _httpRequest('GET', '$base/api/leaderboard');
        expect(boardApi.status, 200, reason: boardApi.body);
        expect(boardApi.body, contains('Ahmad'));

        // 5. Restaurant & Table Booking
        activeWs = buildQudsRestaurantWebProject();
        await ctrl.syncWorkspaceIfNeeded();
        final restHome = await _httpRequest('GET', '$base/');
        expect(restHome.status, 200, reason: restHome.body);
        expect(restHome.body, contains('مسخّن'));
        final bookPost = await _httpRequest(
          'POST',
          '$base/reserve/create',
          headers: {'content-type': 'application/x-www-form-urlencoded'},
          body: 'guest=Tariq&guests=4&time=21:00',
        );
        expect(bookPost.status, 302, reason: bookPost.body);
        final bookingsApi = await _httpRequest('GET', '$base/api/bookings');
        expect(bookingsApi.status, 200, reason: bookingsApi.body);
        expect(bookingsApi.body, contains('Tariq'));

        // 6. ShortLink Micro-SaaS + Real 302 Click Counter
        activeWs = buildQudsShortLinkWebProject();
        await ctrl.syncWorkspaceIfNeeded();
        final shortHome = await _httpRequest('GET', '$base/');
        expect(shortHome.status, 200, reason: shortHome.body);
        final redir = await _httpRequest('GET', '$base/r/docs');
        expect(redir.status, 302, reason: redir.body);
        expect(redir.headers.value('location'), '/stats');
        final linksApi = await _httpRequest('GET', '$base/api/links');
        expect(linksApi.status, 200);
        final links = (jsonDecode(linksApi.body)['links'] as List)
            .cast<Map<String, dynamic>>();
        final docsLink = links.firstWhere((l) => l['code'] == 'docs');
        expect(docsLink['clicks'], 6);
      } finally {
        await ctrl.stop();
      }
    },
  );
}
