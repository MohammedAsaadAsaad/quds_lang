/// QudsPad — Interactive zero-backend Web Playground for Quds.
library;

import 'package:flutter/material.dart';

import 'qudspad_share_codec.dart';
import 'qudspad_workbench_page.dart';

void main() {
  final shared = extractShareCodeFromUri(Uri.base);
  runApp(QudsPadApp(initialSource: shared));
}

class QudsPadApp extends StatelessWidget {
  const QudsPadApp({
    super.key,
    this.initialSource,
    this.initialArabic = false,
    this.initialDark = true,
  });

  final String? initialSource;
  final bool initialArabic;
  final bool initialDark;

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
      ),
    );
  }
}
