/// General-purpose declarative high-resolution PNG card / poster renderer for
/// `.qapp` packages using pure Flutter `dart:ui` (`PictureRecorder`, `Canvas`,
/// `TextPainter`, and `ui.decodeImageFromList`).
///
/// Renders any declarative card spec (`bgGradient`, optional embedded
/// `headerImage`, `badge`, `title`, `subtitle`, `metaLine`, `rows`, `pills`,
/// `quote`, `quoteSource`, `footer`) into a crisp PNG byte buffer suitable for
/// native OS image sharing or export.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Synchronous loader resolving a package-relative asset path (e.g.
/// `'assets/banner_emerald.jpg'`) into raw image bytes.
typedef QudsPosterAssetLoader = Uint8List? Function(String assetPath);

Color _parseHexColor(Object? raw, Color fallback) {
  if (raw is int) return Color(raw);
  if (raw is! String) return fallback;
  var hex = raw.trim();
  if (hex.startsWith('#')) hex = hex.substring(1);
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return fallback;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed != null ? Color(parsed) : fallback;
}

Future<ui.Image?> _decodeImageBytes(Uint8List? bytes) async {
  if (bytes == null || bytes.isEmpty) return null;
  try {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, (ui.Image img) {
      if (!completer.isCompleted) completer.complete(img);
    });
    return await completer.future.timeout(const Duration(seconds: 4));
  } catch (_) {
    return null;
  }
}

void _drawEightPointStar(
  Canvas canvas,
  Offset center,
  double outerR,
  double innerR,
  Paint paint,
) {
  final path = Path();
  const points = 16;
  for (var i = 0; i < points; i++) {
    final angle = -math.pi / 2 + (i * math.pi * 2 / points);
    final r = i.isEven ? outerR : innerR;
    final dx = center.dx + r * math.cos(angle);
    final dy = center.dy + r * math.sin(angle);
    if (i == 0) {
      path.moveTo(dx, dy);
    } else {
      path.lineTo(dx, dy);
    }
  }
  path.close();
  canvas.drawPath(path, paint);
}

void _drawGeometricWatermark(
  Canvas canvas,
  double width,
  double height,
  Color goldColor,
) {
  final strokePaint = Paint()
    ..color = goldColor.withValues(alpha: 0.055)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  const step = 140.0;
  for (var y = 60.0; y < height; y += step) {
    for (var x = 60.0; x < width; x += step) {
      final c = Offset(x, y);
      _drawEightPointStar(canvas, c, 40.0, 20.0, strokePaint);
      canvas.drawCircle(c, 11.0, strokePaint);
    }
  }
}

void _drawDoubleFrame(
  Canvas canvas,
  double width,
  double height,
  Color goldColor,
) {
  final outerRect = RRect.fromRectAndRadius(
    Rect.fromLTWH(20, 20, width - 40, height - 40),
    const Radius.circular(36),
  );
  final innerRect = RRect.fromRectAndRadius(
    Rect.fromLTWH(30, 30, width - 60, height - 60),
    const Radius.circular(28),
  );
  canvas.drawRRect(
    outerRect,
    Paint()
      ..color = goldColor.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4,
  );
  canvas.drawRRect(
    innerRect,
    Paint()
      ..color = goldColor.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2,
  );

  // Corner 8-point star ornaments
  final starFill = Paint()
    ..color = goldColor.withValues(alpha: 0.78)
    ..style = PaintingStyle.fill;
  final corners = [
    const Offset(46, 46),
    Offset(width - 46, 46),
    Offset(46, height - 46),
    Offset(width - 46, height - 46),
  ];
  for (final c in corners) {
    _drawEightPointStar(canvas, c, 12.0, 5.5, starFill);
  }
}

void _drawImageCover(
  Canvas canvas,
  ui.Image image,
  Rect dstRect,
  Radius radius,
) {
  final srcW = image.width.toDouble();
  final srcH = image.height.toDouble();
  if (srcW <= 0 || srcH <= 0) return;

  final dstAspect = dstRect.width / dstRect.height;
  final srcAspect = srcW / srcH;

  Rect srcRect;
  if (srcAspect > dstAspect) {
    final cropW = srcH * dstAspect;
    srcRect = Rect.fromLTWH((srcW - cropW) / 2, 0, cropW, srcH);
  } else {
    final cropH = srcW / dstAspect;
    srcRect = Rect.fromLTWH(0, (srcH - cropH) / 2, srcW, cropH);
  }

  canvas.save();
  canvas.clipRRect(RRect.fromRectAndRadius(dstRect, radius));
  canvas.drawImageRect(
    image,
    srcRect,
    dstRect,
    Paint()..filterQuality = FilterQuality.high,
  );
  canvas.restore();
}

TextPainter _layoutText(
  String text, {
  required double fontSize,
  required Color color,
  required String fontFamily,
  FontWeight fontWeight = FontWeight.w600,
  TextDirection textDirection = TextDirection.rtl,
  TextAlign textAlign = TextAlign.right,
  int maxLines = 1,
  double? maxWidth,
  double? height,
  List<Shadow>? shadows,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        shadows: shadows,
      ),
    ),
    textDirection: textDirection,
    textAlign: textAlign,
    maxLines: maxLines,
    ellipsis: '…',
  );
  tp.layout(minWidth: 0, maxWidth: maxWidth ?? double.infinity);
  return tp;
}

/// Renders a declarative card/poster [spec] into a high-resolution PNG byte
/// buffer (`Uint8List`). Returns `null` only if PNG encoding fails.
Future<Uint8List?> renderDeclarativePosterCardPng(
  Map<String, Object?> spec, {
  QudsPosterAssetLoader? assetLoader,
}) async {
  final rawTable = spec['table'];
  final hasTable = rawTable is Map &&
      rawTable['columns'] is List &&
      (rawTable['columns'] as List).isNotEmpty;

  final defaultW = hasTable ? 1440 : 1080;
  var defaultH = 1520;
  if (hasTable) {
    final tRows =
        rawTable['rows'] is List ? (rawTable['rows'] as List).length : 0;
    final hasPills =
        spec['pills'] is List && (spec['pills'] as List).isNotEmpty;
    final rowH = tRows > 25 ? 52.0 : 62.0;
    defaultH = (56 +
            244 +
            42 +
            16 +
            60 +
            tRows * rowH +
            18 +
            (hasPills ? 116 : 0) +
            92)
        .round();
  }

  final width = ((spec['width'] as num?)?.toInt() ?? defaultW).clamp(640, 2160);
  final height =
      ((spec['height'] as num?)?.toInt() ?? defaultH).clamp(800, 3600);
  final w = width.toDouble();
  final h = height.toDouble();
  final isRtl = spec['rtl'] != false;
  final dir = isRtl ? TextDirection.rtl : TextDirection.ltr;
  final fontFamily = '${spec['fontFamily'] ?? 'Cairo'}'.trim().isEmpty
      ? 'Cairo'
      : '${spec['fontFamily']}'.trim();

  // Palette colors
  final rawGrad = spec['bgGradient'];
  final gradColors = <Color>[
    if (rawGrad is List && rawGrad.length >= 2)
      for (final c in rawGrad) _parseHexColor(c, const Color(0xFF063A2A))
    else ...const [
      Color(0xFF032319),
      Color(0xFF064331),
      Color(0xFF095947),
      Color(0xFF04261C),
    ],
  ];
  final goldColor = _parseHexColor(spec['goldColor'], const Color(0xFFF5C451));
  final accentColor =
      _parseHexColor(spec['accentColor'], const Color(0xFF10B981));
  final textColor = _parseHexColor(spec['textColor'], const Color(0xFFFFFFFF));
  final subTextColor =
      _parseHexColor(spec['subTextColor'], const Color(0xFFD5E6DF));

  // Optional embedded header artwork
  final headerImagePath = '${spec['headerImage'] ?? ''}'.trim();
  ui.Image? headerImg;
  if (headerImagePath.isNotEmpty && assetLoader != null) {
    headerImg = await _decodeImageBytes(assetLoader(headerImagePath));
  }

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  // 1. Rich vertical background gradient + radial ambient glow
  final bgStops = List<double>.generate(
    gradColors.length,
    (i) => gradColors.length == 1 ? 0.0 : i / (gradColors.length - 1),
  );
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(w * 0.2, 0),
        Offset(w * 0.8, h),
        gradColors,
        bgStops,
      ),
  );
  canvas.drawCircle(
    Offset(w * 0.5, h * 0.16),
    w * 0.62,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(w * 0.5, h * 0.16),
        w * 0.62,
        [
          goldColor.withValues(alpha: 0.14),
          const Color(0x00000000),
        ],
      ),
  );

  // 2. Subtle Islamic geometric lattice watermark + double golden frame
  _drawGeometricWatermark(canvas, w, h, goldColor);
  _drawDoubleFrame(canvas, w, h, goldColor);

  final sidePad = hasTable ? 48.0 : 56.0;
  final innerW = w - sidePad * 2;

  // 3. Top Hero Banner Card (with embedded artwork + contrast scrim + titles)
  const heroTop = 56.0;
  final heroH = hasTable ? 244.0 : 356.0;
  final heroRect = Rect.fromLTWH(sidePad, heroTop, innerW, heroH);
  const heroRadius = Radius.circular(30);

  // Drop shadow behind hero card
  canvas.drawRRect(
    RRect.fromRectAndRadius(heroRect.shift(const Offset(0, 10)), heroRadius),
    Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
  );

  if (headerImg != null) {
    _drawImageCover(canvas, headerImg, heroRect, heroRadius);
    // Rich dark vignette scrim for crisp Arabic legibility
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(heroRect, heroRadius));
    canvas.drawRect(
      heroRect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(w / 2, heroTop),
          Offset(w / 2, heroTop + heroH),
          [
            const Color(0x66041010),
            const Color(0x99041412),
            const Color(0xE8041410),
          ],
          const [0.0, 0.45, 1.0],
        ),
    );
    canvas.restore();
  } else {
    canvas.drawRRect(
      RRect.fromRectAndRadius(heroRect, heroRadius),
      Paint()
        ..shader = ui.Gradient.linear(
          heroRect.topLeft,
          heroRect.bottomRight,
          [
            gradColors.first.withValues(alpha: 0.95),
            accentColor.withValues(alpha: 0.65),
          ],
        ),
    );
  }

  // Golden border around hero card
  canvas.drawRRect(
    RRect.fromRectAndRadius(heroRect, heroRadius),
    Paint()
      ..color = goldColor.withValues(alpha: 0.68)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2,
  );

  // Badge pill inside hero top
  final badgeText = '${spec['badge'] ?? ''}'.trim();
  final titleText = '${spec['title'] ?? ''}'.trim();
  final subtitleText = '${spec['subtitle'] ?? ''}'.trim();
  final metaLineText = '${spec['metaLine'] ?? ''}'.trim();

  var curHeroY = heroTop + (hasTable ? 18.0 : 34.0);
  if (badgeText.isNotEmpty) {
    final badgeTp = _layoutText(
      badgeText,
      fontSize: hasTable ? 19 : 22,
      fontWeight: FontWeight.w800,
      color: const Color(0xFFFDE68A),
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxWidth: innerW - 120,
    );
    final pillW = badgeTp.width + (hasTable ? 44 : 52);
    final pillH = hasTable ? 36.0 : 44.0;
    final pillRect = Rect.fromLTWH(
      (w - pillW) / 2,
      curHeroY,
      pillW,
      pillH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, Radius.circular(pillH / 2)),
      Paint()..color = const Color(0xA6071814),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, Radius.circular(pillH / 2)),
      Paint()
        ..color = goldColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    badgeTp.paint(
      canvas,
      Offset(
        pillRect.left + (pillW - badgeTp.width) / 2,
        pillRect.top + (pillH - badgeTp.height) / 2,
      ),
    );
    curHeroY += pillH + (hasTable ? 10 : 22);
  } else {
    curHeroY += hasTable ? 18 : 28;
  }

  // Hero Title
  if (titleText.isNotEmpty) {
    final titleTp = _layoutText(
      titleText,
      fontSize: hasTable ? 42 : 50,
      fontWeight: FontWeight.w900,
      color: textColor,
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxWidth: innerW - 64,
      shadows: const [
        Shadow(
          color: Color(0xAA000000),
          offset: Offset(0, 3),
          blurRadius: 12,
        ),
      ],
    );
    titleTp.paint(canvas, Offset((w - titleTp.width) / 2, curHeroY));
    curHeroY += titleTp.height + (hasTable ? 6 : 10);
  }

  // Hero Subtitle (e.g. City · Country)
  if (subtitleText.isNotEmpty) {
    final subTp = _layoutText(
      subtitleText,
      fontSize: hasTable ? 26 : 30,
      fontWeight: FontWeight.w800,
      color: goldColor,
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxWidth: innerW - 64,
      shadows: const [
        Shadow(
          color: Color(0xAA000000),
          offset: Offset(0, 2),
          blurRadius: 8,
        ),
      ],
    );
    subTp.paint(canvas, Offset((w - subTp.width) / 2, curHeroY));
    curHeroY += subTp.height + (hasTable ? 6 : 12);
  }

  // Hero Meta Line (e.g. Gregorian / Hijri date range)
  if (metaLineText.isNotEmpty) {
    final metaTp = _layoutText(
      metaLineText,
      fontSize: hasTable ? 20 : 22,
      fontWeight: FontWeight.w600,
      color: subTextColor,
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxWidth: innerW - 60,
    );
    metaTp.paint(canvas, Offset((w - metaTp.width) / 2, curHeroY));
  }

  // Decorative gold ornament divider below hero
  final divY = heroTop + heroH + (hasTable ? 20.0 : 24.0);
  final divLinePaint = Paint()
    ..color = goldColor.withValues(alpha: 0.42)
    ..strokeWidth = 1.6;
  canvas.drawLine(
      Offset(sidePad + 24, divY), Offset(w / 2 - 42, divY), divLinePaint);
  canvas.drawLine(
      Offset(w / 2 + 42, divY), Offset(w - sidePad - 24, divY), divLinePaint);
  _drawEightPointStar(
    canvas,
    Offset(w / 2, divY),
    12,
    5.5,
    Paint()..color = goldColor,
  );
  canvas.drawCircle(
    Offset(w / 2 - 26, divY),
    3.5,
    Paint()..color = goldColor.withValues(alpha: 0.7),
  );
  canvas.drawCircle(
    Offset(w / 2 + 26, divY),
    3.5,
    Paint()..color = goldColor.withValues(alpha: 0.7),
  );

  // 4. Main Content Panel (either Declarative Multi-Column Table OR Schedule Rows)
  final rowsTop = divY + (hasTable ? 18.0 : 22.0);
  double nextY;

  if (hasTable) {
    final rawCols = rawTable['columns'] as List;
    final colHeaders = <String>[for (final c in rawCols) '$c'];
    final colCount = colHeaders.length;
    final rawWeights =
        rawTable['weights'] is List ? rawTable['weights'] as List : null;
    final weights = <double>[
      for (var i = 0; i < colCount; i++)
        (rawWeights != null && i < rawWeights.length && rawWeights[i] is num)
            ? (rawWeights[i] as num).toDouble().clamp(0.4, 4.0)
            : 1.0,
    ];
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

    final rawBoldCols = rawTable['boldColumns'] is List
        ? (rawTable['boldColumns'] as List)
            .whereType<num>()
            .map((e) => e.toInt())
            .toSet()
        : const <int>{0, 1};

    final rawTRows =
        rawTable['rows'] is List ? rawTable['rows'] as List : const [];
    final tRows = <Map<String, Object?>>[];
    for (final r in rawTRows) {
      if (r is Map) {
        tRows.add({for (final e in r.entries) '${e.key}': e.value});
      } else if (r is List) {
        tRows.add({'cells': r});
      }
    }

    final hasPills =
        spec['pills'] is List && (spec['pills'] as List).isNotEmpty;
    final reservedBottom = 96.0 + (hasPills ? 132.0 : 0.0);
    final maxTablePanelH = (h - rowsTop - reservedBottom).clamp(240.0, 3200.0);
    const theadH = 58.0;
    const theadBodyGap = 6.0;
    const padV = 10.0;
    const padH = 14.0;
    final tInnerW = innerW - padH * 2;
    final rCount = tRows.isEmpty ? 1 : tRows.length;
    final tRowH = ((maxTablePanelH - theadH - theadBodyGap - padV * 2) / rCount)
        .clamp(36.0, 68.0);
    final actualPanelH =
        theadH + theadBodyGap + tRowH * tRows.length + padV * 2;
    final panelRect = Rect.fromLTWH(sidePad, rowsTop, innerW, actualPanelH);
    const panelRadius = Radius.circular(26);

    // Glassmorphic table backdrop + golden outer border
    canvas.drawRRect(
      RRect.fromRectAndRadius(panelRect, panelRadius),
      Paint()..color = const Color(0x5E04120F),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(panelRect, panelRadius),
      Paint()
        ..color = goldColor.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Compute exact RTL or LTR column rectangles
    final colLefts = List<double>.filled(colCount, 0.0);
    final colWidths = List<double>.filled(colCount, 0.0);
    if (isRtl) {
      var cursorRight = sidePad + innerW - padH;
      for (var c = 0; c < colCount; c++) {
        final cw = tInnerW * (weights[c] / totalWeight);
        cursorRight -= cw;
        colLefts[c] = cursorRight;
        colWidths[c] = cw;
      }
    } else {
      var cursorLeft = sidePad + padH;
      for (var c = 0; c < colCount; c++) {
        final cw = tInnerW * (weights[c] / totalWeight);
        colLefts[c] = cursorLeft;
        colWidths[c] = cw;
        cursorLeft += cw;
      }
    }

    // Table header bar
    final theadRect = Rect.fromLTWH(
      sidePad + padH,
      rowsTop + padV,
      tInnerW,
      theadH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(theadRect, const Radius.circular(16)),
      Paint()
        ..shader = ui.Gradient.linear(
          theadRect.centerLeft,
          theadRect.centerRight,
          [
            goldColor.withValues(alpha: 0.24),
            accentColor.withValues(alpha: 0.34),
            goldColor.withValues(alpha: 0.24),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(theadRect, const Radius.circular(16)),
      Paint()
        ..color = goldColor.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final headFontSize = colCount >= 9 ? 21.0 : (colCount >= 7 ? 23.0 : 25.0);
    for (var c = 0; c < colCount; c++) {
      final hTp = _layoutText(
        colHeaders[c],
        fontSize: headFontSize,
        fontWeight: FontWeight.w900,
        color: const Color(0xFFFDE68A),
        fontFamily: fontFamily,
        textDirection: dir,
        textAlign: TextAlign.center,
        maxWidth: colWidths[c] - 8,
      );
      hTp.paint(
        canvas,
        Offset(
          colLefts[c] + (colWidths[c] - hTp.width) / 2,
          theadRect.top + (theadH - hTp.height) / 2,
        ),
      );
    }

    // Data rows
    final bodyTop = theadRect.bottom + theadBodyGap;
    final cellFontSize = (tRowH * 0.43).clamp(18.0, 24.0);
    final vSepPaint = Paint()
      ..color = goldColor.withValues(alpha: 0.12)
      ..strokeWidth = 1.0;
    final hSepPaint = Paint()
      ..color = const Color(0x16FFFFFF)
      ..strokeWidth = 1.0;

    for (var r = 0; r < tRows.length; r++) {
      final rowMap = tRows[r];
      final rawCells =
          rowMap['cells'] is List ? rowMap['cells'] as List : const [];
      final isHi = rowMap['highlight'] == true;
      final isAcc = rowMap['accent'] == true;
      final ry = bodyTop + r * tRowH;
      final rRect = Rect.fromLTWH(sidePad + padH, ry, tInnerW, tRowH - 2.0);
      final rRRect = RRect.fromRectAndRadius(rRect, const Radius.circular(10));

      if (isHi) {
        canvas.drawRRect(
          rRRect,
          Paint()
            ..shader = ui.Gradient.linear(
              rRect.centerLeft,
              rRect.centerRight,
              [
                goldColor.withValues(alpha: 0.24),
                goldColor.withValues(alpha: 0.34),
                goldColor.withValues(alpha: 0.24),
              ],
              const [0.0, 0.5, 1.0],
            ),
        );
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color = goldColor.withValues(alpha: 0.72)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
      } else if (isAcc) {
        canvas.drawRRect(
          rRRect,
          Paint()..color = accentColor.withValues(alpha: 0.26),
        );
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color = accentColor.withValues(alpha: 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      } else {
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color =
                r.isEven ? const Color(0x14FFFFFF) : const Color(0x06FFFFFF),
        );
      }

      for (var c = 0; c < colCount; c++) {
        final cellText = c < rawCells.length ? '${rawCells[c] ?? ''}' : '';
        if (cellText.isEmpty) continue;
        final isBoldCol = rawBoldCols.contains(c) || isHi || isAcc;
        final cellColor = isHi
            ? (c <= 1 ? const Color(0xFFFDE68A) : const Color(0xFFFFFFFF))
            : (c == 0
                ? const Color(0xFFFDE68A)
                : (c == 2 && colCount >= 9 ? subTextColor : textColor));
        final cTp = _layoutText(
          cellText,
          fontSize: c == 2 && colCount >= 9 ? cellFontSize - 1.5 : cellFontSize,
          fontWeight: isBoldCol ? FontWeight.w800 : FontWeight.w600,
          color: cellColor,
          fontFamily: fontFamily,
          textDirection: dir,
          textAlign: TextAlign.center,
          maxWidth: colWidths[c] - 6,
        );
        cTp.paint(
          canvas,
          Offset(
            colLefts[c] + (colWidths[c] - cTp.width) / 2,
            rRect.top + (rRect.height - cTp.height) / 2,
          ),
        );
      }

      if (r < tRows.length - 1 && !isHi) {
        canvas.drawLine(
          Offset(rRect.left + 8, ry + tRowH - 1.0),
          Offset(rRect.right - 8, ry + tRowH - 1.0),
          hSepPaint,
        );
      }
    }

    // Subtle vertical column dividers spanning body rows
    if (tRows.isNotEmpty) {
      final sepTop = bodyTop + 2.0;
      final sepBottom = bodyTop + tRows.length * tRowH - 4.0;
      for (var c = 1; c < colCount; c++) {
        final sx = isRtl ? colLefts[c - 1] : colLefts[c];
        canvas.drawLine(Offset(sx, sepTop), Offset(sx, sepBottom), vSepPaint);
      }
    }

    nextY = panelRect.bottom + 18.0;
  } else {
    final rawRows = spec['rows'];
    final rows = <Map<String, Object?>>[
      if (rawRows is List)
        for (final r in rawRows)
          if (r is Map) {for (final e in r.entries) '${e.key}': e.value},
    ];

    final rowCount = rows.isEmpty ? 1 : rows.length;
    const panelPadV = 18.0;
    const panelPadH = 20.0;
    const rowGap = 10.0;
    const panelH = 626.0;
    final panelRect = Rect.fromLTWH(sidePad, rowsTop, innerW, panelH);

    // Glassmorphic panel backdrop
    canvas.drawRRect(
      RRect.fromRectAndRadius(panelRect, const Radius.circular(30)),
      Paint()..color = const Color(0x5204120F),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(panelRect, const Radius.circular(30)),
      Paint()
        ..color = goldColor.withValues(alpha: 0.36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final availRowsH = panelH - panelPadV * 2 - rowGap * (rowCount - 1);
    final rowH = (availRowsH / rowCount).clamp(64.0, 110.0);

    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final label = '${r['label'] ?? ''}'.trim();
      final value = '${r['value'] ?? ''}'.trim();
      final sub = '${r['sub'] ?? ''}'.trim();
      final rBadge = '${r['badge'] ?? ''}'.trim();
      final isHi = r['highlight'] == true;

      final ry = rowsTop + panelPadV + i * (rowH + rowGap);
      final rowRect = Rect.fromLTWH(
        sidePad + panelPadH,
        ry,
        innerW - panelPadH * 2,
        rowH,
      );
      final rRRect =
          RRect.fromRectAndRadius(rowRect, const Radius.circular(20));

      if (isHi) {
        canvas.drawRRect(
          rRRect,
          Paint()
            ..shader = ui.Gradient.linear(
              rowRect.centerLeft,
              rowRect.centerRight,
              [
                goldColor.withValues(alpha: 0.32),
                accentColor.withValues(alpha: 0.38),
                goldColor.withValues(alpha: 0.28),
              ],
              const [0.0, 0.5, 1.0],
            ),
        );
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color = goldColor.withValues(alpha: 0.92)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
      } else {
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color =
                i.isEven ? const Color(0x18FFFFFF) : const Color(0x0BFFFFFF),
        );
        canvas.drawRRect(
          rRRect,
          Paint()
            ..color = const Color(0x1EFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      }

      // Star / dot ornament on start edge
      final edgeX = isRtl ? rowRect.right - 34.0 : rowRect.left + 34.0;
      if (isHi) {
        _drawEightPointStar(
          canvas,
          Offset(edgeX, rowRect.center.dy),
          13.0,
          6.0,
          Paint()..color = goldColor,
        );
      } else {
        canvas.drawCircle(
          Offset(edgeX, rowRect.center.dy),
          6.0,
          Paint()..color = goldColor.withValues(alpha: 0.55),
        );
      }

      // Value (time) on opposite edge
      final valTp = _layoutText(
        value,
        fontSize: isHi ? 38 : 34,
        fontWeight: FontWeight.w900,
        color: isHi ? const Color(0xFFFDE68A) : textColor,
        fontFamily: fontFamily,
        textDirection: dir,
        textAlign: isRtl ? TextAlign.left : TextAlign.right,
        maxWidth: rowRect.width * 0.42,
      );
      final valX =
          isRtl ? rowRect.left + 28.0 : rowRect.right - 28.0 - valTp.width;
      valTp.paint(
        canvas,
        Offset(valX, rowRect.top + (rowH - valTp.height) / 2),
      );

      // Label (+ optional sub) on start side
      final labelMaxW = rowRect.width * 0.50;
      final lblTp = _layoutText(
        label,
        fontSize: isHi ? 33 : 30,
        fontWeight: FontWeight.w800,
        color: isHi ? const Color(0xFFFFFFFF) : textColor,
        fontFamily: fontFamily,
        textDirection: dir,
        textAlign: isRtl ? TextAlign.right : TextAlign.left,
        maxWidth: labelMaxW,
      );

      if (sub.isNotEmpty) {
        final subTp = _layoutText(
          sub,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: isHi ? const Color(0xFFFDE68A) : subTextColor,
          fontFamily: fontFamily,
          textDirection: dir,
          textAlign: isRtl ? TextAlign.right : TextAlign.left,
          maxWidth: labelMaxW,
        );
        final totalTextH = lblTp.height + subTp.height + 2;
        final startY = rowRect.top + (rowH - totalTextH) / 2;
        final lblX =
            isRtl ? rowRect.right - 64.0 - lblTp.width : rowRect.left + 64.0;
        final subX =
            isRtl ? rowRect.right - 64.0 - subTp.width : rowRect.left + 64.0;
        lblTp.paint(canvas, Offset(lblX, startY));
        subTp.paint(canvas, Offset(subX, startY + lblTp.height + 2));
      } else {
        final lblX =
            isRtl ? rowRect.right - 64.0 - lblTp.width : rowRect.left + 64.0;
        lblTp.paint(
          canvas,
          Offset(lblX, rowRect.top + (rowH - lblTp.height) / 2),
        );
      }

      // Optional highlight badge pill in center
      if (rBadge.isNotEmpty) {
        final bTp = _layoutText(
          rBadge,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: const Color(0xFF0A1F18),
          fontFamily: fontFamily,
          textDirection: dir,
          textAlign: TextAlign.center,
          maxWidth: 210,
        );
        final bw = bTp.width + 26;
        const bh = 34.0;
        final bx = rowRect.center.dx - bw / 2;
        final by = rowRect.top + (rowH - bh) / 2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, bw, bh),
            const Radius.circular(17),
          ),
          Paint()..color = goldColor,
        );
        bTp.paint(
          canvas,
          Offset(bx + (bw - bTp.width) / 2, by + (bh - bTp.height) / 2),
        );
      }
    }

    nextY = rowsTop + panelH + 22.0;
  }

  // 5. Secondary Info Strip (e.g. Imsak, Duha, Midnight, Last Third)
  final rawPills = spec['pills'];
  final pills = <Map<String, Object?>>[
    if (rawPills is List)
      for (final p in rawPills)
        if (p is Map) {for (final e in p.entries) '${e.key}': e.value},
  ];

  if (pills.isNotEmpty) {
    const pillH = 112.0;
    const pillGap = 14.0;
    final pCount = pills.length.clamp(1, 5);
    final pillW = (innerW - pillGap * (pCount - 1)) / pCount;

    for (var i = 0; i < pCount; i++) {
      final idx = isRtl ? (pCount - 1 - i) : i;
      final p = pills[idx];
      final pLbl = '${p['label'] ?? ''}'.trim();
      final pVal = '${p['value'] ?? ''}'.trim();
      final px = sidePad + i * (pillW + pillGap);
      final pRect = Rect.fromLTWH(px, nextY, pillW, pillH);
      final pRRect = RRect.fromRectAndRadius(pRect, const Radius.circular(22));

      canvas.drawRRect(pRRect, Paint()..color = const Color(0x5204120F));
      canvas.drawRRect(
        pRRect,
        Paint()
          ..color = goldColor.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );

      final lblTp = _layoutText(
        pLbl,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: subTextColor,
        fontFamily: fontFamily,
        textDirection: dir,
        textAlign: TextAlign.center,
        maxWidth: pillW - 18,
      );
      final valTp = _layoutText(
        pVal,
        fontSize: 27,
        fontWeight: FontWeight.w900,
        color: const Color(0xFFFDE68A),
        fontFamily: fontFamily,
        textDirection: dir,
        textAlign: TextAlign.center,
        maxWidth: pillW - 18,
      );
      final blockH = lblTp.height + valTp.height + 6;
      final topStart = pRect.top + (pillH - blockH) / 2;
      lblTp.paint(canvas, Offset(px + (pillW - lblTp.width) / 2, topStart));
      valTp.paint(
        canvas,
        Offset(px + (pillW - valTp.width) / 2, topStart + lblTp.height + 6),
      );
    }
    nextY += pillH + 22.0;
  }

  // 6. Framed Quote / Wisdom Card
  final quoteText = '${spec['quote'] ?? ''}'.trim();
  final quoteSrc = '${spec['quoteSource'] ?? ''}'.trim();
  if (quoteText.isNotEmpty) {
    final quoteH = (h - nextY - 84.0).clamp(112.0, 176.0);
    final qRect = Rect.fromLTWH(sidePad, nextY, innerW, quoteH);
    final qRRect = RRect.fromRectAndRadius(qRect, const Radius.circular(24));

    canvas.drawRRect(qRRect, Paint()..color = const Color(0x5C041410));
    canvas.drawRRect(
      qRRect,
      Paint()
        ..color = goldColor.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final qTp = _layoutText(
      quoteText,
      fontSize: 25,
      fontWeight: FontWeight.w800,
      color: textColor,
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxLines: 2,
      maxWidth: innerW - 64,
      height: 1.4,
    );
    final srcTp = quoteSrc.isNotEmpty
        ? _layoutText(
            quoteSrc,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: goldColor,
            fontFamily: fontFamily,
            textDirection: dir,
            textAlign: TextAlign.center,
            maxWidth: innerW - 64,
          )
        : null;
    final totalQH = qTp.height + (srcTp != null ? srcTp.height + 8 : 0);
    final qStartY = qRect.top + (quoteH - totalQH) / 2;
    qTp.paint(canvas, Offset((w - qTp.width) / 2, qStartY));
    if (srcTp != null) {
      srcTp.paint(
        canvas,
        Offset((w - srcTp.width) / 2, qStartY + qTp.height + 8),
      );
    }
  }

  // 7. Minimal Clean Footer with crisp vector 8-point stars
  final footerText = '${spec['footer'] ?? 'Quds Runtime'}'.trim();
  if (footerText.isNotEmpty) {
    final fTp = _layoutText(
      footerText,
      fontSize: 19,
      fontWeight: FontWeight.w700,
      color: goldColor.withValues(alpha: 0.85),
      fontFamily: fontFamily,
      textDirection: dir,
      textAlign: TextAlign.center,
      maxWidth: innerW - 80,
    );
    final fx = (w - fTp.width) / 2;
    final fy = h - 70;
    final starY = fy + fTp.height / 2;
    final starPaint = Paint()..color = goldColor.withValues(alpha: 0.88);
    fTp.paint(canvas, Offset(fx, fy));
    _drawEightPointStar(canvas, Offset(fx - 22, starY), 8.5, 4.0, starPaint);
    _drawEightPointStar(
      canvas,
      Offset(fx + fTp.width + 22, starY),
      8.5,
      4.0,
      starPaint,
    );
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  } finally {
    image.dispose();
    headerImg?.dispose();
  }
}
