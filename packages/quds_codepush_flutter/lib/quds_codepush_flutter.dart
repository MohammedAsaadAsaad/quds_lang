/// **Quds CodePush Flutter** — Zero-fork Flutter OTA + Server-Driven UI
/// powered by Ed25519-signed `.qbc` bytecode and `quds:ui`.
///
/// Works seamlessly in both **Quds Flutter apps** (`quds create --f --codepush`)
/// and standard **Dart Flutter apps**.
library quds_codepush_flutter;

export 'package:quds/interpreter.dart'
    show
        QbcBundle,
        QbcCodec,
        QudsCodePushBootResult,
        QudsCodePushClient,
        QudsCodePushState,
        QudsCodePushStorage,
        QudsCodePushSyncResult,
        QudsCodePushTransport,
        QudsHostHandle,
        QudsHostHandleStore,
        QudsKernel,
        QudsKernelBuilder,
        QudsKernelContext,
        QudsKernelModuleSchema,
        QudsKernelSchema,
        QudsMemoryCodePushStorage,
        QudsWidgetDescriptor,
        QudsWidgetPropSpec,
        buildQudsUiModule,
        decodeBase64UrlStrict;

export 'src/canvas_viewport_widgets.dart'
    show QudsInteractiveCanvasWidget, QudsInteractiveViewport3DWidget;
export 'src/arcade_engine/arcade_engine.dart';
export 'src/hand_engine/hand_engine.dart';
export 'src/serpent_engine/serpent_engine.dart';
export 'src/space_engine/space_engine.dart';
export 'src/graph_board_widget.dart' show QudsGraphBoardWidget;
export 'src/ink_pad_widget.dart' show QudsInkPadWidget;
export 'src/controller.dart'
    show QudsCodePushConfig, QudsCodePushController, QudsHostActionHandler;
export 'src/kernel_flutter.dart'
    show
        QudsFlutterKernel,
        QudsKernelHostView,
        QudsRichWidgetBuilder,
        QudsWidgetContext,
        QudsWidgetRegistry;
export 'src/platform_storage.dart'
    show createDefaultCodePushStorage, createDefaultCodePushTransport;
export 'src/poster_card_renderer.dart'
    show QudsPosterAssetLoader, renderDeclarativePosterCardPng;
export 'src/qapp_font_loader.dart'
    show QudsPackageFontLoader, registerQappBundledFonts;
export 'src/qapp_lifecycle_observer.dart' show QappLifecycleObserver;
export 'src/quds_home_widget_engine.dart'
    show
        QudsRenderedHomeWidget,
        classifyQudsWidgetSize,
        computeSafeWidgetPixelRatio,
        dispatchQappHomeWidgetAction,
        handleNativeHomeWidgetAction,
        handleNativeHomeWidgetRenderBatch,
        inspectQappHomeWidgetSchema,
        qappBytesSupportHomeWidget,
        qudsHomeWidgetBackgroundMain,
        registerQudsHomeWidgetForegroundBridge,
        renderFlutterWidgetOffscreenToPng,
        renderQappHomeWidget,
        renderQudsSduiTreeToPng;
export 'src/sdui_renderer.dart'
    show QudsCustomWidgetBuilder, QudsSduiActionDispatcher, QudsSduiRenderer;
export 'src/widgets.dart'
    show QudsCodePushApp, QudsDynamicScreen, QudsUpdateBanner;
