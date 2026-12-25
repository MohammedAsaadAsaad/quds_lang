import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renderDeclarativePosterCardPng produces valid high-res RTL PNG',
      () async {
    // Load Cairo font from runtime/quds_player if available for crisp Arabic shaping
    final cairoFile = File('../../runtime/quds_player/assets/fonts/Cairo.ttf');
    if (cairoFile.existsSync()) {
      final loader = FontLoader('Cairo');
      loader.addFont(
        Future<ByteData>.value(
          ByteData.sublistView(cairoFile.readAsBytesSync()),
        ),
      );
      await loader.load();
    }

    final bannerFile = File(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch/prayer_art/banner_emerald.jpg',
    );
    final bannerBytes =
        bannerFile.existsSync() ? bannerFile.readAsBytesSync() : null;

    final spec = <String, Object?>{
      'width': 1080,
      'height': 1520,
      'rtl': true,
      'fontFamily': 'Cairo',
      'bgGradient': ['#043324', '#06553E', '#0C7D68', '#043324'],
      'goldColor': '#F5C451',
      'accentColor': '#047857',
      'headerImage': 'assets/banner_emerald.jpg',
      'badge': '15 رجب 1448 هـ',
      'title': 'مواقيت الصلاة',
      'subtitle': 'القدس الشريف · فلسطين',
      'metaLine': 'الخميس 24 ديسمبر 2026 · القبلة 157° جنوب شرق',
      'rows': [
        {
          'label': 'الفجر',
          'sub': 'بزوغ الفجر الصادق',
          'value': '05:06 ص',
          'highlight': false,
        },
        {
          'label': 'الشروق',
          'sub': 'طلوع الشمس',
          'value': '06:34 ص',
          'highlight': false,
        },
        {
          'label': 'الظهر',
          'sub': 'زوال الشمس عن كبد السماء',
          'value': '11:39 ص',
          'highlight': false,
        },
        {
          'label': 'العصر',
          'sub': 'مذهب الجمهور',
          'value': '02:24 م',
          'highlight': true,
          'badge': 'الصلاة القادمة',
        },
        {
          'label': 'المغرب',
          'sub': 'غروب قرص الشمس',
          'value': '04:43 م',
          'highlight': false,
        },
        {
          'label': 'العشاء',
          'sub': 'مغيب الشفق الأحمر',
          'value': '06:06 م',
          'highlight': false,
        },
      ],
      'pills': [
        {'label': 'الإمساك', 'value': '04:56 ص'},
        {'label': 'الضحى', 'value': '06:49 ص'},
        {'label': 'منتصف الليل', 'value': '10:55 م'},
        {'label': 'الثلث الأخير', 'value': '01:02 ص'},
      ],
      'quote':
          '﴿ إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا ﴾',
      'quoteSource': 'سورة النساء — آية 103',
      'footer': 'مواقيت الصلاة والأذان برو · القدس / بلاد الشام',
    };

    final png = await renderDeclarativePosterCardPng(
      spec,
      assetLoader: (path) =>
          path == 'assets/banner_emerald.jpg' ? bannerBytes : null,
    );

    expect(png, isNotNull);
    expect(png!.length, greaterThan(10000));
    // Verify PNG magic signature (89 50 4E 47)
    expect(png[0], 0x89);
    expect(png[1], 0x50);
    expect(png[2], 0x4E);
    expect(png[3], 0x47);

    final outDir = Directory(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch',
    );
    if (outDir.existsSync()) {
      File('${outDir.path}/poster_preview.png').writeAsBytesSync(png);
    }
  });

  test('renderDeclarativePosterCardPng renders high-res RTL monthly table PNG',
      () async {
    final cairoFile = File('../../runtime/quds_player/assets/fonts/Cairo.ttf');
    if (cairoFile.existsSync()) {
      final loader = FontLoader('Cairo');
      loader.addFont(
        Future<ByteData>.value(
          ByteData.sublistView(cairoFile.readAsBytesSync()),
        ),
      );
      await loader.load();
    }

    final bannerFile = File(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch/prayer_art/banner_emerald.jpg',
    );
    final bannerBytes =
        bannerFile.existsSync() ? bannerFile.readAsBytesSync() : null;

    const daysAr = [
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
    ];
    final tRows = <Map<String, Object?>>[
      for (var d = 1; d <= 30; d++)
        {
          'cells': [
            daysAr[(d - 1) % 7],
            '$d رمضان',
            '${18 + d > 28 ? '${d - 10} مارس' : '${18 + d} فبراير'}',
            '04:${(55 - d ~/ 2).toString().padLeft(2, '0')} ص',
            '06:${(18 - d ~/ 2).toString().padLeft(2, '0')} ص',
            '11:${(54 - d ~/ 4).toString().padLeft(2, '0')} ص',
            '03:${(12 + d ~/ 3).toString().padLeft(2, '0')} م',
            '05:${(35 + d ~/ 2).toString().padLeft(2, '0')} م',
            '06:${(53 + d ~/ 2).toString().padLeft(2, '0')} م',
          ],
          'highlight': daysAr[(d - 1) % 7] == 'الجمعة',
        },
    ];

    final spec = <String, Object?>{
      'rtl': true,
      'fontFamily': 'Cairo',
      'bgGradient': ['#043324', '#06553E', '#0C7D68', '#043324'],
      'goldColor': '#F5C451',
      'accentColor': '#047857',
      'headerImage': 'assets/banner_emerald.jpg',
      'badge': 'رزنامة شهر رمضان 1448 هـ',
      'title': 'مواقيت الصلاة · رمضان 1448 هـ',
      'subtitle': 'خان يونس · فلسطين',
      'metaLine': '19 فبراير – 20 مارس 2026 م · القدس / بلاد الشام',
      'table': {
        'columns': [
          'اليوم',
          'هجري',
          'ميلادي',
          'الفجر',
          'الشروق',
          'الظهر',
          'العصر',
          'المغرب',
          'العشاء',
        ],
        'weights': [1.05, 1.15, 1.15, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        'boldColumns': [0, 1],
        'rows': tRows,
      },
      'footer': 'مواقيت الصلاة والأذان برو',
    };

    final png = await renderDeclarativePosterCardPng(
      spec,
      assetLoader: (path) =>
          path == 'assets/banner_emerald.jpg' ? bannerBytes : null,
    );

    expect(png, isNotNull);
    expect(png!.length, greaterThan(20000));
    expect(png[0], 0x89);
    expect(png[1], 0x50);
    expect(png[2], 0x4E);
    expect(png[3], 0x47);

    final outDir = Directory(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch',
    );
    if (outDir.existsSync()) {
      File('${outDir.path}/monthly_poster_preview.png').writeAsBytesSync(png);
    }
  });

  test('renderDeclarativePosterCardPng renders spotlight quote + note card cleanly',
      () async {
    final bannerFile = File(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch/mushaf_data/assets/art/banner_classic.jpg',
    );
    final bannerBytes =
        bannerFile.existsSync() ? bannerFile.readAsBytesSync() : null;

    final spec = <String, Object?>{
      'rtl': true,
      'fontFamily': 'Cairo',
      'bgGradient': ['#04241A', '#073F2E', '#0B5843', '#04261C'],
      'goldColor': '#F5C451',
      'accentColor': '#0F6A4A',
      'headerImage': 'assets/art/banner_classic.jpg',
      'badge': 'المصحف الشريف',
      'title': 'سورة البقرة',
      'subtitle': 'الآية ٢٠٦ · صفحة ٣٢ · الجزء ٢',
      'quote':
          '﴿ وَإِذَا قِيلَ لَهُ اتَّقِ اللَّهَ أَخَذَتْهُ الْعِزَّةُ بِالْإِثْمِ فَحَسْبُهُ جَهَنَّمُ وَلَبِئْسَ الْمِهَادُ ﴾',
      'noteTitle': 'التفسير الميسّر',
      'note':
          'وإذا نُصح ذلك المنافق المفسد، وقيل له: اتق الله واحذر عقابه، وكُفَّ عن الفساد في الأرض، لم يقبل النصيحة، بل يحمله الكبر وحميّة الجاهلية على مزيد من الآثام، فحسبه جهنم وكافيته عقاباً، ولبئس الفراش والمستقر هي.',
      'footer': 'المصحف الشريف · قدس',
    };

    final png = await renderDeclarativePosterCardPng(
      spec,
      assetLoader: (path) =>
          path == 'assets/art/banner_classic.jpg' ? bannerBytes : null,
    );

    expect(png, isNotNull);
    expect(png!.length, greaterThan(20000));
    expect(png[0], 0x89);
    expect(png[1], 0x50);
    expect(png[2], 0x4E);
    expect(png[3], 0x47);

    final outDir = Directory(
      '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13/scratch',
    );
    if (outDir.existsSync()) {
      File('${outDir.path}/ayah_poster_preview.png').writeAsBytesSync(png);
    }
  });
}
