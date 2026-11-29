/// Optional plugin contract for extending [QudsWebEngine] / [QudsHttpServer]
/// with external `pub` packages, databases, caches, or native FFI bridges.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';

import '../interpreter/host_bridge.dart';

/// A modular server plugin exposing one or more [QudsHostModule]s to Quds
/// routes and templates, with optional startup/shutdown lifecycle hooks.
class QudsWebPlugin {
  const QudsWebPlugin({
    required this.name,
    this.modules = const [],
    this.onStart,
    this.onStop,
  });

  final String name;
  final List<QudsHostModule> modules;
  final FutureOr<void> Function()? onStart;
  final FutureOr<void> Function()? onStop;
}
