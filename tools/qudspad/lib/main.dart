/// QudsPad — Interactive zero-backend Web Playground for Quds.
library;

import 'package:flutter/material.dart';

import 'qudspad_examples.dart';
import 'qudspad_share_codec.dart';
import 'qudspad_workbench_page.dart';

void main() {
  final uri = Uri.base;
  final shared = extractShareCodeFromUri(uri);
  final exampleId = uri.queryParameters['example'];
  String? exampleSource;
  if (shared == null && exampleId != null && exampleId.isNotEmpty) {
    for (final ex in qudsPadExamples) {
      if (ex.id == exampleId) {
        exampleSource = ex.source;
        break;
      }
    }
  }
  final embedParam = uri.queryParameters['embed']?.toLowerCase();
  final embedMode = embedParam == '1' || embedParam == 'true';
  runApp(
    QudsPadApp(
      initialSource: shared ?? exampleSource,
      embedMode: embedMode,
    ),
  );
}

class QudsPadApp extends StatelessWidget {
  const QudsPadApp({
    super.key,
    this.initialSource,
    this.initialArabic = false,
    this.initialDark = true,
    this.embedMode = false,
  });

  final String? initialSource;
  final bool initialArabic;
  final bool initialDark;
  final bool embedMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QudsPad — Quds Language Playground',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Cairo',
        colorSchemeSeed: const Color(0xFF10B981),
        brightness: Brightness.dark,
      ),
      home: QudsPadWorkbenchPage(
        initialSource: initialSource,
        initialArabic: initialArabic,
        initialDark: initialDark,
        embedMode: embedMode,
      ),
    );
  }
}
