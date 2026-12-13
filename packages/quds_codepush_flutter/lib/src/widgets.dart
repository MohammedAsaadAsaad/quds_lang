import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'controller.dart';
import 'kernel_flutter.dart';
import 'sdui_renderer.dart';

class _QudsCodePushScope extends InheritedNotifier<QudsCodePushController> {
  const _QudsCodePushScope({
    required QudsCodePushController controller,
    required super.child,
  }) : super(notifier: controller);
}

/// Top-level Flutter wrapper managing a [QudsCodePushController] lifecycle,
/// automatic boot, background OTA sync, and exposing [QudsCodePushApp.of].
///
/// For the simplest possible setup (one-call MaterialApp + live OTA screen),
/// use [QudsCodePushApp.quick].
class QudsCodePushApp extends StatefulWidget {
  const QudsCodePushApp({
    super.key,
    required this.config,
    required this.builder,
    this.controller,
    this.hostActions = const {},
    this.storage,
    this.transport,
    this.policy,
    this.kernel,
    this.flutterKernel,
  });

  /// Zero-boilerplate shortcut launching a full Material 3 Flutter app backed
  /// by Quds CodePush OTA + `quds:ui` Server-Driven UI in a single call.
  static Widget quick({
    Key? key,
    required String appId,
    String channel = 'prod',
    String nativeVersion = '1.0.0',
    String deviceId = 'default-device',
    String? serverUrl,
    String? trustedPublicKey,
    Uint8List? trustedPublicKeyBytes,
    String? baselineAsset,
    Uint8List? baselineBytes,
    String? devSource,
    String? storageDirectory,
    bool checkOnBoot = true,
    bool autoApplyUpdates = false,
    bool showUpdateBanner = true,
    String title = 'Quds App',
    ThemeData? theme,
    ThemeData? darkTheme,
    ThemeMode themeMode = ThemeMode.system,
    Map<String, Object?> initialState = const {},
    Map<String, QudsHostActionHandler> hostActions = const {},
    Map<String, QudsCustomWidgetBuilder> customWidgets = const {},
    QudsWidgetRegistry? widgetRegistry,
    QudsFlutterKernel? flutterKernel,
    QudsCodePushStorage? storage,
    QudsCodePushTransport? transport,
  }) =>
      QudsCodePushApp(
        key: key,
        config: QudsCodePushConfig(
          appId: appId,
          channel: channel,
          nativeVersion: nativeVersion,
          deviceId: deviceId,
          serverUrl: serverUrl != null && serverUrl.isNotEmpty
              ? Uri.parse(serverUrl)
              : null,
          trustedPublicKeyBase64: trustedPublicKey,
          trustedPublicKeyBytes: trustedPublicKeyBytes,
          baselineAsset: baselineAsset,
          baselineBytes: baselineBytes,
          devSource: devSource,
          storageDirectory: storageDirectory,
          checkOnBoot: checkOnBoot,
          autoApplyUpdates: autoApplyUpdates,
          initialState: initialState,
        ),
        hostActions: hostActions,
        storage: storage,
        transport: transport,
        flutterKernel: flutterKernel,
        builder: (context, controller) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: title,
          theme: theme ??
              ThemeData(
                colorSchemeSeed: const Color(0xFF0D9488),
                useMaterial3: true,
              ),
          darkTheme: darkTheme ??
              ThemeData(
                colorSchemeSeed: const Color(0xFF0D9488),
                brightness: Brightness.dark,
                useMaterial3: true,
              ),
          themeMode: themeMode,
          home: QudsDynamicScreen(
            controller: controller,
            customWidgets: customWidgets,
            widgetRegistry: widgetRegistry,
            flutterKernel: flutterKernel,
            showUpdateBanner: showUpdateBanner,
          ),
        ),
      );

  final QudsCodePushConfig config;
  final Widget Function(BuildContext context, QudsCodePushController controller)
      builder;
  final QudsCodePushController? controller;
  final Map<String, QudsHostActionHandler> hostActions;
  final QudsCodePushStorage? storage;
  final QudsCodePushTransport? transport;
  final QudsExecutionPolicy? policy;
  final QudsKernel? kernel;
  final QudsFlutterKernel? flutterKernel;

  static QudsCodePushController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_QudsCodePushScope>();
    assert(scope != null, 'No QudsCodePushApp found in widget tree.');
    return scope!.notifier!;
  }

  @override
  State<QudsCodePushApp> createState() => _QudsCodePushAppState();
}

class _QudsCodePushAppState extends State<QudsCodePushApp> {
  late final QudsCodePushController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ??
        QudsCodePushController(
          config: widget.config,
          hostActions: widget.hostActions,
          storage: widget.storage,
          transport: widget.transport,
          policy: widget.policy,
          kernel: widget.flutterKernel?.kernel ?? widget.kernel,
        );
    _controller.start();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _QudsCodePushScope(
        controller: _controller,
        child: widget.builder(context, _controller),
      );
}

/// Renders a live Quds `quds:ui` OTA screen with automatic ErrorBoundary
/// rollback, toast notifications, and an optional [QudsUpdateBanner] when a
/// newer signed release is staged and ready to activate.
class QudsDynamicScreen extends StatelessWidget {
  const QudsDynamicScreen({
    super.key,
    this.controller,
    this.customWidgets = const {},
    this.widgetRegistry,
    this.flutterKernel,
    this.showUpdateBanner = true,
    this.loadingBuilder,
    this.errorBuilder,
  });

  final QudsCodePushController? controller;
  final Map<String, QudsCustomWidgetBuilder> customWidgets;
  final QudsWidgetRegistry? widgetRegistry;
  final QudsFlutterKernel? flutterKernel;
  final bool showUpdateBanner;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext context, String error)? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final ctrl = controller ?? QudsCodePushApp.of(context);
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final toast = ctrl.toastMessage;
        if (toast != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            ctrl.clearToast();
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(content: Text(toast)),
            );
          });
        }

        if (ctrl.isBooting && !ctrl.isReady) {
          return loadingBuilder?.call(context) ??
              const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
        }

        final tree = ctrl.currentTree;
        if (tree == null) {
          final err = ctrl.lastError ?? 'No OTA screen available.';
          return errorBuilder?.call(context, err) ??
              Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(err, textAlign: TextAlign.center),
                  ),
                ),
              );
        }

        final banner = showUpdateBanner && ctrl.hasStagedUpdate
            ? QudsUpdateBanner(controller: ctrl)
            : null;

        try {
          final renderer = QudsSduiRenderer(
            onAction: ctrl.dispatchAction,
            customWidgets: customWidgets,
            widgetRegistry: widgetRegistry ?? flutterKernel?.widgets,
            kernel: flutterKernel?.kernel ?? ctrl.kernel,
            topOverlay: banner,
          );
          return renderer.render(context, tree);
        } catch (e) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ctrl.handleWidgetRenderCrash(e);
          });
          return Scaffold(
            body: Center(child: Text('Recovering screen: $e')),
          );
        }
      },
    );
  }
}

/// Non-intrusive top bar shown when a signed `.qbc` OTA release has been
/// downloaded & cryptographically verified and is ready to hot-apply.
class QudsUpdateBanner extends StatelessWidget {
  const QudsUpdateBanner({
    super.key,
    required this.controller,
    this.message = 'Update ready',
    this.actionLabel = 'Apply now',
  });

  final QudsCodePushController controller;
  final String message;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ver = controller.stagedReleaseId ?? '';
    return Material(
      color: cs.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.system_update_alt, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ver.isEmpty ? message : '$message ($ver)',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: cs.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            FilledButton.tonal(
              onPressed: () => controller.applyPendingUpdate(),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
