import 'package:flutter/material.dart';

import 'ui/quds_circuit_workbench.dart';

void main() {
  runApp(const QudsCircuitLabApp());
}

/// Standalone Flutter application hosting **Quds Circuit Lab** —
/// built cleanly on `QudsKernel` + `QudsFlutterKernel` + `QudsEditorEngine`.
class QudsCircuitLabApp extends StatelessWidget {
  const QudsCircuitLabApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Quds Circuit Lab',
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          fontFamily: 'Cairo',
          colorSchemeSeed: const Color(0xFF0EA5E9),
          scaffoldBackgroundColor: const Color(0xFF0B1117),
        ),
        home: const QudsCircuitWorkbench(),
      );
}
