import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import 'package:quds/interpreter.dart';

import 'canvas_viewport_widgets.dart';
import 'graph_board_widget.dart';
import 'ink_pad_widget.dart';
import 'kernel_flutter.dart';

/// Dispatch callback passed into custom widgets and SDUI event handlers.
typedef QudsSduiActionDispatcher = Future<void> Function(
  String action, [
  Map<String, Object?> payload,
]);

/// Builder for host-registered custom Flutter widgets referenced via
/// `ui.custom(name: "...", props: ...)`.
typedef QudsCustomWidgetBuilder = Widget Function(
  BuildContext context,
  Map<String, Object?> props,
  QudsSduiActionDispatcher dispatch,
);

/// Pure Material 3 Flutter renderer turning declarative `quds:ui` node maps
/// into native Flutter widgets with automatic Light/Dark theme & RTL support.
class QudsSduiRenderer {
  const QudsSduiRenderer({
    required this.onAction,
    this.customWidgets = const {},
    this.widgetRegistry,
    this.kernel,
    this.topOverlay,
    this.assetLoader,
    this.fileBytesLoader,
  });

  /// Ergonomic constructor accepting a fixed 2-argument `(action, payload)`
  /// handler (ideal for Quds 1.2 callers).
  factory QudsSduiRenderer.fromHandler({
    required Future<void> Function(String action, Map<String, Object?> payload)
        onAction,
    Map<String, QudsCustomWidgetBuilder> customWidgets = const {},
    QudsWidgetRegistry? widgetRegistry,
    QudsKernel? kernel,
    Widget? topOverlay,
    Uint8List? Function(String assetPath)? assetLoader,
    Uint8List? Function(String relativePath)? fileBytesLoader,
  }) =>
      QudsSduiRenderer(
        onAction: (action, [payload = const {}]) => onAction(action, payload),
        customWidgets: customWidgets,
        widgetRegistry: widgetRegistry,
        kernel: kernel,
        topOverlay: topOverlay,
        assetLoader: assetLoader,
        fileBytesLoader: fileBytesLoader,
      );

  final QudsSduiActionDispatcher onAction;
  final Map<String, QudsCustomWidgetBuilder> customWidgets;
  final QudsWidgetRegistry? widgetRegistry;
  final QudsKernel? kernel;
  final Widget? topOverlay;
  final Uint8List? Function(String assetPath)? assetLoader;
  final Uint8List? Function(String relativePath)? fileBytesLoader;

  Widget render(BuildContext context, Map<Object?, Object?> node) {
    final type = '${node['type'] ?? 'text'}';
    final hasExplicitDir = node['rtl'] is bool &&
        type != 'page' &&
        type != 'scaffold' &&
        type != 'expanded' &&
        type != 'flexible' &&
        type != 'positioned' &&
        type != 'spacer';
    if (hasExplicitDir) {
      return Directionality(
        textDirection:
            node['rtl'] == true ? TextDirection.rtl : TextDirection.ltr,
        child: Builder(
          builder: (innerCtx) => _renderByType(innerCtx, node, type),
        ),
      );
    }
    return _renderByType(context, node, type);
  }

  Widget _renderByType(
    BuildContext context,
    Map<Object?, Object?> node,
    String type,
  ) {
    switch (type) {
      case 'page':
      case 'scaffold':
        return _buildPage(context, node);
      case 'popScope':
        return _buildPopScope(context, node);
      case 'column':
        return _buildColumn(context, node);
      case 'row':
        return _buildRow(context, node);
      case 'stack':
        return _buildStack(context, node);
      case 'positioned':
        final alignX = _asDouble(node['alignX']);
        final alignY = _asDouble(node['alignY']);
        if (alignX != null || alignY != null) {
          return Positioned.fill(
            child: Align(
              alignment: Alignment(
                (alignX ?? 0.0).clamp(-1.0, 1.0),
                (alignY ?? 0.0).clamp(-1.0, 1.0),
              ),
              child: _renderChild(context, node['child']),
            ),
          );
        }
        return Positioned(
          top: _asDouble(node['top']),
          bottom: _asDouble(node['bottom']),
          left: _asDouble(node['left']),
          right: _asDouble(node['right']),
          child: _renderChild(context, node['child']),
        );
      case 'safeArea':
        return SafeArea(
          top: node['top'] != false,
          bottom: node['bottom'] != false,
          child: _renderChild(context, node['child']),
        );
      case 'expanded':
        return Expanded(
          flex: (_asInt(node['flex']) ?? 1).clamp(1, 12),
          child: _renderChild(context, node['child']),
        );
      case 'flexible':
        return Flexible(
          flex: (_asInt(node['flex']) ?? 1).clamp(1, 12),
          child: _renderChild(context, node['child']),
        );
      case 'ltr':
        return Directionality(
          textDirection: TextDirection.ltr,
          child: _renderChild(context, node['child']),
        );
      case 'box':
        return _buildBox(context, node);
      case 'scrollRow':
        return _buildScrollRow(context, node);
      case 'reorderableRow':
        return _buildReorderableRow(context, node);
      case 'qrCode':
        return _buildQrCode(context, node);
      case 'center':
        return Center(child: _renderChild(context, node['child']));
      case 'padding':
        return _buildPadding(context, node);
      case 'sizedBox':
        return SizedBox(
          width: _asDouble(node['width']),
          height: _asDouble(node['height']),
          child: node['child'] is Map
              ? render(context, node['child'] as Map<Object?, Object?>)
              : null,
        );
      case 'spacer':
        return Spacer(flex: (_asInt(node['flex']) ?? 1).clamp(1, 12));
      case 'divider':
        return Divider(
          height: _asDouble(node['height']),
          thickness: _asDouble(node['thickness']),
        );
      case 'list':
      case 'listView':
        return _buildList(context, node);
      case 'grid':
        return _buildGrid(context, node);
      case 'text':
        return _buildText(context, node);
      case 'icon':
        return Icon(
          _resolveIcon('${node['name'] ?? 'star'}'),
          size: _asDouble(node['size']) ?? 20,
          color: _parseColor(node['color']),
        );
      case 'bar':
        return _buildBar(context, node);
      case 'circleProgress':
        return _buildCircleProgress(context, node);
      case 'heading':
        return _buildHeading(context, node);
      case 'card':
        return _buildCard(context, node);
      case 'banner':
        return _buildBanner(context, node);
      case 'badge':
        return _buildBadge(context, node);
      case 'chip':
        return _buildChip(context, node);
      case 'metric':
        return _buildMetric(context, node);
      case 'listTile':
        return _buildListTile(context, node);
      case 'progress':
        return _buildProgress(context, node);
      case 'image':
        return _buildImage(context, node);
      case 'button':
        return _buildButton(context, node);
      case 'iconButton':
        return _buildIconButton(context, node);
      case 'textField':
        return _buildTextField(context, node);
      case 'toggle':
      case 'switchTile':
        return _buildToggle(context, node);
      case 'switchInput':
      case 'switch':
        return _buildSwitch(context, node);
      case 'slider':
        return _buildSlider(context, node);
      case 'dropdown':
      case 'select':
        return _buildDropdown(context, node);
      case 'tabs':
        return _buildTabs(context, node);
      case 'segmentedTabs':
        return _buildSegmentedTabs(context, node);
      case 'formula':
        return _buildFormula(context, node);
      case 'ticker':
        return _buildTicker(context, node);
      case 'bookPager':
        return _buildBookPager(context, node);
      case 'dialog':
        return _buildDialog(context, node);
      case 'transition':
        return _buildTransition(context, node);
      case 'canvas':
        return QudsInteractiveCanvasWidget(
          key: node['key'] != null ? ValueKey(node['key']) : null,
          node: node,
          onAction: onAction,
        );
      case 'graphBoard':
        return QudsGraphBoardWidget(
          key: node['key'] != null ? ValueKey(node['key']) : null,
          node: node,
          onAction: onAction,
        );
      case 'inkPad':
        return QudsInkPadWidget(
          key: node['key'] != null ? ValueKey(node['key']) : null,
          node: node,
          onAction: onAction,
        );
      case 'viewport3d':
        return QudsInteractiveViewport3DWidget(
          key: node['key'] != null ? ValueKey(node['key']) : null,
          node: node,
          onAction: onAction,
        );
      case 'custom':
        return _buildCustom(context, node);
      default:
        return Text('${node['text'] ?? ''}');
    }
  }

  Widget _renderChild(BuildContext context, Object? raw) {
    if (raw is Map<Object?, Object?>) return render(context, raw);
    if (raw is String) return Text(raw);
    return const SizedBox.shrink();
  }

  List<Widget> _renderChildren(BuildContext context, Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item != null) _renderChild(context, item),
    ];
  }

  Widget _buildPage(BuildContext context, Map<Object?, Object?> node) {
    final themeMode = '${node['theme'] ?? ''}'.toLowerCase();
    Widget built = Builder(
      builder: (innerCtx) => _buildPageInner(innerCtx, node),
    );
    if (themeMode == 'light' || themeMode == 'dark') {
      final isLight = themeMode == 'light';
      final seed = _parseColor(node['accentColor']) ??
          (isLight ? const Color(0xFF2563EB) : const Color(0xFF14B8A6));
      final base = Theme.of(context);
      final cardBg =
          isLight ? const Color(0xFFFFFFFF) : const Color(0xFF111827);
      final cardBorder =
          isLight ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
      final cs = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: isLight ? Brightness.light : Brightness.dark,
        surface: cardBg,
      );
      built = Theme(
        data: ThemeData(
          useMaterial3: true,
          brightness: isLight ? Brightness.light : Brightness.dark,
          fontFamily: base.textTheme.bodyMedium?.fontFamily,
          colorScheme: cs,
          scaffoldBackgroundColor: _parseColor(node['bg']) ??
              (isLight ? const Color(0xFFF5F7FB) : const Color(0xFF080D14)),
          cardTheme: CardThemeData(
            color: cardBg,
            surfaceTintColor: Colors.transparent,
            elevation: isLight ? 1.5 : 0.0,
            shadowColor: isLight
                ? const Color(0xFF0F172A).withValues(alpha: 0.08)
                : Colors.transparent,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: cardBorder, width: 1.0),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor:
                isLight ? const Color(0xFFFFFFFF) : const Color(0xFF0F172A),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: seed, width: 1.6),
            ),
          ),
        ),
        child: built,
      );
    }
    if (node['rtl'] is bool) {
      built = Directionality(
        textDirection:
            node['rtl'] == true ? TextDirection.rtl : TextDirection.ltr,
        child: built,
      );
    }
    return _wrapPopScope(
      built,
      canPopRaw: node['canPop'],
      onBackRaw: node['onBack'] ?? node['onPop'] ?? node['onPopInvoked'],
      payloadRaw: node['backPayload'],
      dialogNode: node['dialog'] is Map<Object?, Object?>
          ? node['dialog'] as Map<Object?, Object?>
          : null,
    );
  }

  Widget _buildPopScope(BuildContext context, Map<Object?, Object?> node) {
    final child = _renderChild(context, node['child']);
    return _wrapPopScope(
      child,
      canPopRaw: node['canPop'],
      onBackRaw: node['onBack'] ?? node['onPop'] ?? node['onPopInvoked'],
      payloadRaw: node['payload'] ?? node['backPayload'],
    );
  }

  Widget _wrapPopScope(
    Widget child, {
    required Object? canPopRaw,
    required Object? onBackRaw,
    required Object? payloadRaw,
    Map<Object?, Object?>? dialogNode,
  }) {
    // If an open declarative modal dialog is displayed with an onDismiss action,
    // pressing system Back / Navigator.maybePop() dismisses the dialog first!
    if (dialogNode != null && dialogNode['open'] != false) {
      final dlgDismiss = dialogNode['onDismiss'] as String?;
      if (dlgDismiss != null && dlgDismiss.isNotEmpty) {
        final dlgPayload = _asStringMap(dialogNode['payload']);
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              onAction(dlgDismiss, dlgPayload);
            }
          },
          child: child,
        );
      }
    }

    final onBack =
        onBackRaw is String && onBackRaw.isNotEmpty ? onBackRaw : null;
    if (canPopRaw == null && onBack == null) {
      return child;
    }
    final canPop = canPopRaw is bool ? canPopRaw : (onBack == null);
    final payload = _asStringMap(payloadRaw);
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && onBack != null) {
          onAction(onBack, payload);
        }
      },
      child: child,
    );
  }

  Widget _buildPageInner(BuildContext context, Map<Object?, Object?> node) {
    final title = node['title'] as String?;
    final subtitle = node['subtitle'] as String?;
    final actions = _renderChildren(context, node['actions']);
    final rawBody = _renderChild(context, node['body']);
    final shouldScroll = node['scroll'] == true;
    final bodyContent = shouldScroll
        ? SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 36),
            child: rawBody,
          )
        : rawBody;

    final body = topOverlay == null
        ? bodyContent
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topOverlay!,
              Expanded(child: bodyContent),
            ],
          );

    final fabNode = node['fab'];
    Widget? fab;
    if (fabNode is Map<Object?, Object?>) {
      final label = fabNode['label'] as String?;
      final icon = _resolveIcon('${fabNode['icon'] ?? 'add'}');
      final action = fabNode['onTap'] as String?;
      final payload = _asStringMap(fabNode['payload']);
      fab = label != null
          ? FloatingActionButton.extended(
              onPressed:
                  action == null ? null : () => onAction(action, payload),
              icon: Icon(icon),
              label: Text(label),
            )
          : FloatingActionButton(
              onPressed:
                  action == null ? null : () => onAction(action, payload),
              child: Icon(icon),
            );
    }

    Widget scaffold = Scaffold(
      backgroundColor: _parseColor(node['bg']),
      appBar: title != null || actions.isNotEmpty
          ? AppBar(
              title: subtitle != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title ?? ''),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    )
                  : Text(title ?? ''),
              actions: actions,
            )
          : null,
      body: SafeArea(child: body),
      floatingActionButton: fab,
      bottomNavigationBar: node['bottomBar'] is Map<Object?, Object?>
          ? render(context, node['bottomBar'] as Map<Object?, Object?>)
          : null,
    );

    final dialogNode = node['dialog'];
    if (dialogNode is Map<Object?, Object?> && dialogNode['open'] != false) {
      scaffold = Stack(
        fit: StackFit.expand,
        children: [
          scaffold,
          _buildDialog(context, dialogNode),
        ],
      );
    }
    return scaffold;
  }

  Widget _buildTransition(BuildContext context, Map<Object?, Object?> node) {
    final routeKey = '${node['routeKey'] ?? 'default'}';
    final kind = '${node['transitionType'] ?? node['preset'] ?? 'fadeThrough'}'
        .toLowerCase();
    final durationMs = (_asInt(node['durationMs']) ?? 360).clamp(40, 2400);
    final curve = _resolveCurve('${node['curve'] ?? 'easeOutCubic'}');
    final child = KeyedSubtree(
      key: ValueKey<String>('quds_route_$routeKey'),
      child: _renderChild(context, node['child']),
    );
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final dirSign = isRtl ? -1.0 : 1.0;

    final customDx = _asDouble(node['beginOffsetX']);
    final customDy = _asDouble(node['beginOffsetY']);
    final customScale = _asDouble(node['beginScale']);
    final customOpacity = _asDouble(node['beginOpacity']);
    final customRot = _asDouble(node['beginRotation']);

    return AnimatedSwitcher(
      duration: Duration(milliseconds: durationMs),
      reverseDuration: Duration(milliseconds: (durationMs * 0.72).round()),
      switchInCurve: curve,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.passthrough,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (childWidget, anim) => _buildCinematicTransition(
        childWidget,
        anim,
        kind: kind,
        dirSign: dirSign,
        customDx: customDx,
        customDy: customDy,
        customScale: customScale,
        customOpacity: customOpacity,
        customRot: customRot,
      ),
      child: child,
    );
  }

  static Widget _buildCinematicTransition(
    Widget childWidget,
    Animation<double> anim, {
    required String kind,
    required double dirSign,
    double? customDx,
    double? customDy,
    double? customScale,
    double? customOpacity,
    double? customRot,
  }) {
    if (kind == 'custom' ||
        customDx != null ||
        customDy != null ||
        customScale != null ||
        customOpacity != null ||
        customRot != null) {
      Widget w = childWidget;
      if (customRot != null && customRot != 0) {
        w = RotationTransition(
          turns: Tween<double>(begin: customRot, end: 0.0).animate(anim),
          child: w,
        );
      }
      if (customScale != null && customScale != 1.0) {
        w = ScaleTransition(
          scale: Tween<double>(begin: customScale, end: 1.0).animate(anim),
          child: w,
        );
      }
      if ((customDx != null && customDx != 0) ||
          (customDy != null && customDy != 0)) {
        w = SlideTransition(
          position: Tween<Offset>(
            begin: Offset((customDx ?? 0.0) * dirSign, customDy ?? 0.0),
            end: Offset.zero,
          ).animate(anim),
          child: w,
        );
      }
      return FadeTransition(
        opacity:
            Tween<double>(begin: customOpacity ?? 0.0, end: 1.0).animate(anim),
        child: w,
      );
    }

    switch (kind) {
      case 'fade':
        return FadeTransition(opacity: anim, child: childWidget);
      case 'slideleft':
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0.22 * dirSign, 0.0),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'slideright':
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(-0.22 * dirSign, 0.0),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'slide':
      case 'slidehorizontal':
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0.16 * dirSign, 0.0),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'slideup':
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.0, 0.14),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'scale':
      case 'zoom':
        return ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'rotation':
        return RotationTransition(
          turns: Tween<double>(begin: -0.025, end: 0.0).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'curtain':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            if (anim.status == AnimationStatus.reverse) {
              return Opacity(opacity: (t * 0.85).clamp(0.0, 1.0), child: child);
            }
            return ClipPath(
              clipper: _CurtainRevealClipper(t),
              child: Transform.scale(
                scale: 0.95 + 0.05 * t,
                child: child,
              ),
            );
          },
        );
      case 'dissolve':
      case 'wallmelt':
      case 'melt':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            if (anim.status == AnimationStatus.reverse) {
              return Opacity(opacity: (t * 0.80).clamp(0.0, 1.0), child: child);
            }
            return ClipPath(
              clipper: _WallDissolveClipper(t),
              child: Opacity(
                opacity: (0.25 + 0.75 * t).clamp(0.0, 1.0),
                child: child,
              ),
            );
          },
        );
      case 'blinds':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            if (anim.status == AnimationStatus.reverse) {
              return Opacity(opacity: (t * 0.80).clamp(0.0, 1.0), child: child);
            }
            return ClipPath(
              clipper: _VenetianBlindsClipper(t, slats: 7),
              child: child,
            );
          },
        );
      case 'iris':
      case 'circle':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            if (anim.status == AnimationStatus.reverse) {
              return Opacity(opacity: (t * 0.80).clamp(0.0, 1.0), child: child);
            }
            return ClipPath(
              clipper: _CircularIrisClipper(t),
              child: child,
            );
          },
        );
      case 'flip3d':
      case 'flip':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            final angle = (1.0 - t) * (math.pi * 0.48) * dirSign;
            final mat = Matrix4.identity()
              ..setEntry(3, 2, 0.0014)
              ..rotateY(angle);
            return Opacity(
              opacity: (t * 1.15).clamp(0.0, 1.0),
              child: Transform(
                alignment: Alignment.center,
                transform: mat,
                child: child,
              ),
            );
          },
        );
      case 'wave':
      case 'ripple':
        return AnimatedBuilder(
          animation: anim,
          child: childWidget,
          builder: (ctx, child) {
            final t = anim.value.clamp(0.0, 1.0);
            if (anim.status == AnimationStatus.reverse) {
              return Opacity(opacity: (t * 0.80).clamp(0.0, 1.0), child: child);
            }
            return ClipPath(
              clipper: _WaveRevealClipper(t),
              child: child,
            );
          },
        );
      case 'sharedaxis':
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(0.08 * dirSign, 0.0),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
      case 'fadethrough':
      default:
        return ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
          child: FadeTransition(opacity: anim, child: childWidget),
        );
    }
  }

  static Curve _resolveCurve(String raw) => switch (raw.toLowerCase()) {
        'linear' => Curves.linear,
        'easein' => Curves.easeIn,
        'easeout' => Curves.easeOut,
        'easeinout' => Curves.easeInOut,
        'fastoutslowin' => Curves.fastOutSlowIn,
        'decelerate' => Curves.decelerate,
        'elasticout' => Curves.elasticOut,
        'bounceout' => Curves.bounceOut,
        'easeoutback' => Curves.easeOutBack,
        _ => Curves.easeOutCubic,
      };

  Widget _buildColumn(BuildContext context, Map<Object?, Object?> node) {
    final gap = _asDouble(node['gap']) ?? 0;
    final rawChildren = _renderChildren(context, node['children']);
    final spaced = _withGap(rawChildren, gap, vertical: true);
    Widget col = Column(
      mainAxisSize:
          node['mainSize'] == 'max' ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: _mainAxis(node['align']),
      crossAxisAlignment: _crossAxis(node['crossAlign']),
      children: spaced,
    );
    final pad = _asDouble(node['padding']);
    if (pad != null && pad > 0) {
      col = Padding(padding: EdgeInsets.all(pad), child: col);
    }
    if (node['scroll'] == true) {
      col = SingleChildScrollView(child: col);
    }
    return col;
  }

  Widget _buildRow(BuildContext context, Map<Object?, Object?> node) {
    final gap = _asDouble(node['gap']) ?? 0;
    final rawChildren = _renderChildren(context, node['children']);
    Widget out;
    if (node['wrap'] == true) {
      out = Wrap(
        spacing: gap,
        runSpacing: gap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: rawChildren.map((w) => w is Flexible ? w.child : w).toList(),
      );
    } else {
      final alignStr = '${node['align'] ?? ''}';
      final needsMax = node['mainSize'] == 'max' ||
          (node['mainSize'] != 'min' &&
              (alignStr == 'between' ||
                  alignStr == 'spaceBetween' ||
                  alignStr == 'around' ||
                  alignStr == 'spaceAround' ||
                  alignStr == 'evenly' ||
                  alignStr == 'spaceEvenly'));
      out = Row(
        mainAxisSize: needsMax ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: _mainAxis(node['align']),
        crossAxisAlignment: node['crossAlign'] == null
            ? CrossAxisAlignment.center
            : _crossAxis(node['crossAlign']),
        children: _withGap(rawChildren, gap, vertical: false),
      );
    }
    final pad = _asDouble(node['padding']);
    if (pad != null && pad > 0) {
      out = Padding(padding: EdgeInsets.all(pad), child: out);
    }
    return out;
  }

  Widget _buildStack(BuildContext context, Map<Object?, Object?> node) {
    final fit = switch ('${node['fit'] ?? 'loose'}') {
      'expand' => StackFit.expand,
      'passthrough' => StackFit.passthrough,
      _ => StackFit.loose,
    };
    return Stack(
      fit: fit,
      alignment: _alignment(node['align']) ?? AlignmentDirectional.topStart,
      children: _renderChildren(context, node['children']),
    );
  }

  Widget _buildScrollRow(BuildContext context, Map<Object?, Object?> node) {
    final gap = _asDouble(node['gap']) ?? 8;
    final items = _renderChildren(context, node['children']);
    final pad = _asDouble(node['padding']) ?? 0;
    Widget scroller = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: pad > 0 ? EdgeInsets.symmetric(horizontal: pad) : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _withGap(items, gap, vertical: false),
      ),
    );
    final h = _asDouble(node['height']);
    if (h != null) {
      scroller = SizedBox(height: h, child: scroller);
    }
    return scroller;
  }

  Widget _buildReorderableRow(
    BuildContext context,
    Map<Object?, Object?> node,
  ) {
    final keyStr = node['key'] as String?;
    final items = _renderChildren(context, node['children']);
    final gap = _asDouble(node['gap']) ?? 6.0;
    final itemWidth = (_asDouble(node['itemWidth']) ?? 56.0).clamp(28.0, 180.0);
    final height = (_asDouble(node['height']) ?? 96.0).clamp(44.0, 260.0);
    final fitWidth = node['fitWidth'] != false;
    final pad = _asDouble(node['padding']) ?? 4.0;
    final onReorder = node['onReorder'] as String?;
    final onFlickUp = node['onFlickUp'] as String?;
    final flickThreshold =
        (_asDouble(node['flickThreshold']) ?? 48.0).clamp(24.0, 140.0);
    final flickLabel = '${node['flickLabel'] ?? ''}';

    return _QudsReorderableRowWidget(
      key: keyStr != null && keyStr.isNotEmpty ? ValueKey(keyStr) : null,
      children: items,
      gap: gap,
      itemWidth: itemWidth,
      height: height,
      fitWidth: fitWidth,
      padding: pad,
      flickThreshold: flickThreshold,
      flickLabel: flickLabel,
      onReorder: onReorder != null && onReorder.isNotEmpty
          ? (oldIdx, newIdx) => onAction(
                onReorder,
                {'oldIndex': oldIdx, 'newIndex': newIdx},
              )
          : null,
      onFlickUp: onFlickUp != null && onFlickUp.isNotEmpty
          ? (idx) => onAction(onFlickUp, {'index': idx})
          : null,
    );
  }

  Widget _buildQrCode(BuildContext context, Map<Object?, Object?> node) {
    final data = '${node['data'] ?? ''}';
    final size = (_asDouble(node['size']) ?? 180.0).clamp(64.0, 360.0);
    final fg = _parseColor(node['fg']) ?? const Color(0xFF0F172A);
    final bg = _parseColor(node['bg']) ?? Colors.white;
    final pad = (_asDouble(node['padding']) ?? 12.0).clamp(4.0, 28.0);
    final radius = (_asDouble(node['radius']) ?? 14.0).clamp(0.0, 32.0);
    final eccStr = '${node['ecc'] ?? 'M'}'.toUpperCase();
    final ecc = switch (eccStr) {
      'L' => QrErrorCorrectLevel.L,
      'Q' => QrErrorCorrectLevel.Q,
      'H' => QrErrorCorrectLevel.H,
      _ => QrErrorCorrectLevel.M,
    };

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: CustomPaint(
        painter: _QudsQrPainter(
          data: data.isEmpty ? 'quds' : data,
          fg: fg,
          bg: bg,
          ecc: ecc,
        ),
      ),
    );
  }

  Widget _buildBox(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final w = _asDouble(node['width']);
    final h = _asDouble(node['height']);
    final pad = _asDouble(node['padding']);
    final px = _asDouble(node['px']);
    final py = _asDouble(node['py']);
    final insets = (px != null || py != null)
        ? EdgeInsets.symmetric(horizontal: px ?? 0, vertical: py ?? 0)
        : (pad != null ? EdgeInsets.all(pad) : null);
    final isCircle = node['circle'] == true;
    final radius = _asDouble(node['radius']) ?? 0;
    final bg = _parseColor(node['bg']);
    final borderCol = _parseColor(node['borderColor']);
    final borderW = _asDouble(node['borderWidth']) ?? 1.2;
    final hasShadowBool = node['shadow'] == true;
    final shadowCol = _parseColor(node['shadowColor']) ??
        (hasShadowBool ? Colors.black.withValues(alpha: 0.16) : null);
    final shadowBlur =
        _asDouble(node['shadowBlur']) ?? (hasShadowBool ? 18 : 16);
    final shadowOffset = hasShadowBool ? const Offset(0, 6) : Offset.zero;
    final isGlass = node['glass'] == true;
    final shouldClip = node['clip'] == true || isGlass;

    LinearGradient? gradient;
    final rawGrad = node['gradient'];
    if (rawGrad is List && rawGrad.length >= 2) {
      final cols = <Color>[];
      for (final c in rawGrad) {
        final parsed = _parseColor(c);
        if (parsed != null) cols.add(parsed);
      }
      if (cols.length >= 2) {
        final vertical = node['gradientDir'] == 'vertical';
        gradient = LinearGradient(
          begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
          end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
          colors: cols,
        );
      }
    }

    final decoration = BoxDecoration(
      color: gradient == null ? bg : null,
      gradient: gradient,
      shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius:
          !isCircle && radius > 0 ? BorderRadius.circular(radius) : null,
      border: borderCol != null
          ? Border.all(color: borderCol, width: borderW)
          : null,
      boxShadow: shadowCol != null
          ? [
              BoxShadow(
                color: shadowCol,
                blurRadius: shadowBlur,
                offset: shadowOffset,
              ),
            ]
          : null,
    );

    final durationMs = _asInt(node['durationMs']);
    final curve = _parseCurve(node['curve'] as String?);
    Widget innerChild = node['child'] != null
        ? _renderChild(context, node['child'])
        : const SizedBox.shrink();

    Widget out = (durationMs != null && durationMs > 0)
        ? AnimatedContainer(
            duration: Duration(milliseconds: durationMs.clamp(16, 5000)),
            curve: curve,
            width: w,
            height: h,
            padding: insets,
            alignment: _alignment(node['align']),
            decoration: decoration,
            child: node['child'] != null ? innerChild : null,
          )
        : Container(
            width: w,
            height: h,
            padding: insets,
            alignment: _alignment(node['align']),
            decoration: decoration,
            child: node['child'] != null ? innerChild : null,
          );

    if (isGlass) {
      final blurContent = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: out,
      );
      out = isCircle
          ? ClipOval(child: blurContent)
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: blurContent,
            );
    } else if (shouldClip) {
      out = isCircle
          ? ClipOval(child: out)
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: out,
            );
    }

    final tap = node['onTap'] as String?;
    final pressStart = node['onPressStart'] as String?;
    final pressEnd = node['onPressEnd'] as String?;
    final payload = _asStringMap(node['payload']);

    if (pressStart != null || pressEnd != null) {
      out = Listener(
        key: keyStr != null ? ValueKey(keyStr) : null,
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (pressStart != null) onAction(pressStart, payload);
        },
        onPointerUp: (_) {
          if (pressEnd != null) onAction(pressEnd, payload);
        },
        onPointerCancel: (_) {
          if (pressEnd != null) onAction(pressEnd, payload);
        },
        child: out,
      );
    } else if (tap != null) {
      out = _QudsBouncyTap(
        key: keyStr != null ? ValueKey(keyStr) : null,
        isCircle: isCircle,
        radius: radius,
        onTap: () => onAction(tap, payload),
        child: out,
      );
    } else if (keyStr != null) {
      out = KeyedSubtree(key: ValueKey(keyStr), child: out);
    }

    final opacity = _asDouble(node['opacity']);
    if (opacity != null &&
        (opacity < 1.0 || (durationMs != null && durationMs > 0))) {
      out = (durationMs != null && durationMs > 0)
          ? AnimatedOpacity(
              duration: Duration(milliseconds: durationMs.clamp(16, 5000)),
              curve: curve,
              opacity: opacity.clamp(0.0, 1.0),
              child: out,
            )
          : Opacity(opacity: opacity.clamp(0.0, 1.0), child: out);
    }

    final rotateDeg = _asDouble(node['rotateDeg']);
    if (rotateDeg != null) {
      final rotDur = _asInt(node['rotateDurationMs']) ?? durationMs ?? 0;
      out = _QudsSmoothRotation(
        key: keyStr != null ? ValueKey('rot_$keyStr') : null,
        angleDeg: rotateDeg,
        durationMs: rotDur,
        curve: curve,
        child: out,
      );
    }

    final animKind = '${node['animate'] ?? ''}'.trim();
    if (animKind.isNotEmpty) {
      final delayMs = (_asInt(node['delayMs']) ?? 0).clamp(0, 1200);
      final animMs = (_asInt(node['animateMs']) ?? 240).clamp(60, 1500);
      out = _QudsEntranceMotion(
        key: keyStr != null ? ValueKey('anim_$keyStr') : null,
        kind: animKind,
        delayMs: delayMs,
        durationMs: animMs,
        child: out,
      );
    }
    return out;
  }

  Widget _buildPadding(BuildContext context, Map<Object?, Object?> node) {
    final h = _asDouble(node['horizontal']);
    final v = _asDouble(node['vertical']);
    final all = _asDouble(node['padding']) ?? 12;
    final insets = (h != null || v != null)
        ? EdgeInsets.symmetric(horizontal: h ?? 0, vertical: v ?? 0)
        : EdgeInsets.all(all);
    return Padding(
      padding: insets,
      child: _renderChild(context, node['child']),
    );
  }

  Widget _buildList(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final gap = _asDouble(node['gap']) ?? 8;
    final pad = _asDouble(node['padding']) ?? 12;
    final items = _renderChildren(context, node['children']);
    final isHorizontal =
        '${node['scrollDirection'] ?? 'vertical'}' == 'horizontal';
    final shrinkWrap = node['shrinkWrap'] == true;
    final reverse = node['reverse'] == true;
    Widget lv = ListView.separated(
      key: keyStr != null ? ValueKey(keyStr) : null,
      scrollDirection: isHorizontal ? Axis.horizontal : Axis.vertical,
      shrinkWrap: shrinkWrap,
      reverse: reverse,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.all(pad),
      itemCount: items.length,
      separatorBuilder: (_, __) =>
          isHorizontal ? SizedBox(width: gap) : SizedBox(height: gap),
      itemBuilder: (_, idx) => items[idx],
    );
    final h = _asDouble(node['height']);
    if (h != null) {
      lv = SizedBox(height: h, child: lv);
    }
    return lv;
  }

  Widget _buildGrid(BuildContext context, Map<Object?, Object?> node) {
    final cols = (_asInt(node['columns']) ?? 2).clamp(1, 6);
    final gap = _asDouble(node['gap']) ?? 12;
    final pad = _asDouble(node['padding']) ?? 0;
    final ratio = _asDouble(node['aspectRatio']) ?? 1.38;
    final items = _renderChildren(context, node['children']);
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.all(pad),
      crossAxisCount: cols,
      mainAxisSpacing: gap,
      crossAxisSpacing: gap,
      childAspectRatio: ratio,
      children: items,
    );
  }

  Widget _buildText(BuildContext context, Map<Object?, Object?> node) {
    final theme = Theme.of(context);
    final toneColor = _toneColor(context, node['tone'] as String?);
    final shadowCol = _parseColor(node['shadowColor']);
    final weight = switch ('${node['weight'] ?? ''}') {
      'black' || '900' => FontWeight.w900,
      'extrabold' || '800' => FontWeight.w800,
      'bold' || '700' => FontWeight.w700,
      'semibold' || '600' => FontWeight.w600,
      _ => node['bold'] == true ? FontWeight.w700 : null,
    };
    return Text(
      '${node['text'] ?? ''}',
      textAlign: _textAlign(node['align'] as String?),
      maxLines: _asInt(node['maxLines']),
      overflow:
          node['maxLines'] != null ? TextOverflow.ellipsis : TextOverflow.clip,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: _asDouble(node['size']),
        fontWeight: weight,
        fontFamily: node['fontFamily'] is String &&
                (node['fontFamily'] as String).isNotEmpty
            ? node['fontFamily'] as String
            : null,
        height: _asDouble(node['height'] ?? node['lineHeight']),
        color: _parseColor(node['color']) ?? toneColor,
        fontFeatures: node['tabular'] == true
            ? const [FontFeature.tabularFigures()]
            : null,
        shadows: shadowCol != null
            ? [
                Shadow(
                  color: shadowCol,
                  blurRadius: _asDouble(node['shadowBlur']) ?? 16,
                ),
                const Shadow(color: Colors.black, blurRadius: 6),
              ]
            : null,
      ),
    );
  }

  Widget _buildHeading(BuildContext context, Map<Object?, Object?> node) {
    final level = (_asInt(node['level']) ?? 2).clamp(1, 3);
    final textTheme = Theme.of(context).textTheme;
    final style = switch (level) {
      1 => textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
      2 => textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      _ => textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    };
    return Text(
      '${node['text'] ?? ''}',
      textAlign: _textAlign(node['align'] as String?),
      style: style,
    );
  }

  Widget _buildCard(BuildContext context, Map<Object?, Object?> node) {
    final title = node['title'] as String?;
    final subtitle = node['subtitle'] as String?;
    final leading = node['leading'] is Map<Object?, Object?>
        ? render(context, node['leading'] as Map<Object?, Object?>)
        : null;
    final trailing = node['trailing'] is Map<Object?, Object?>
        ? render(context, node['trailing'] as Map<Object?, Object?>)
        : null;
    final body = node['body'] is Map<Object?, Object?>
        ? render(context, node['body'] as Map<Object?, Object?>)
        : null;
    final actions = _renderChildren(context, node['actions']);
    final pad = _asDouble(node['padding']) ?? 16;
    final onTap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);

    final content = Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null || subtitle != null || trailing != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (leading != null) ...[
                  leading,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Text(
                          title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  trailing,
                ],
              ],
            ),
          if (body != null) ...[
            if (title != null || subtitle != null) const SizedBox(height: 12),
            body,
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      color: _toneSurface(context, node['tone'] as String?),
      child: onTap != null
          ? InkWell(
              onTap: () => onAction(onTap, payload),
              child: content,
            )
          : content,
    );
  }

  Widget _buildBanner(BuildContext context, Map<Object?, Object?> node) {
    final tone = '${node['tone'] ?? 'info'}';
    final bg = _toneSurface(context, tone) ??
        Theme.of(context).colorScheme.secondaryContainer;
    final fg = _toneColor(context, tone) ??
        Theme.of(context).colorScheme.onSecondaryContainer;
    final actionLabel = node['actionLabel'] as String?;
    final tap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(
            _resolveIcon('${node['icon'] ?? _defaultToneIcon(tone)}'),
            color: fg,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${node['title'] ?? ''}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                ),
                if (node['subtitle'] != null)
                  Text(
                    '${node['subtitle']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (actionLabel != null && tap != null)
            TextButton(
              onPressed: () => onAction(tap, payload),
              child: Text(actionLabel),
            ),
        ],
      ),
    );
  }

  Widget _buildBadge(BuildContext context, Map<Object?, Object?> node) {
    final tone = '${node['tone'] ?? 'accent'}';
    final fg =
        _toneColor(context, tone) ?? Theme.of(context).colorScheme.primary;
    final bg = fg.withValues(alpha: 0.15);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        '${node['label'] ?? ''}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  Widget _buildChip(BuildContext context, Map<Object?, Object?> node) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final selected = node['selected'] == true;
    final labelText = '${node['label'] ?? ''}';
    final tap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);
    final avatar = node['icon'] != null
        ? Icon(
            _resolveIcon('${node['icon']}'),
            size: 16,
            color: selected ? cs.primary : null,
          )
        : null;
    final bg = selected
        ? cs.primary.withValues(alpha: isDark ? 0.24 : 0.14)
        : (isDark ? const Color(0xFF111827) : const Color(0xFFFFFFFF));
    final border = selected
        ? cs.primary
        : (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1));
    final labelWidget = Text(
      labelText,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected
            ? cs.primary
            : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: border, width: selected ? 1.4 : 1.0),
    );
    if (tap != null) {
      return ActionChip(
        avatar: avatar,
        label: labelWidget,
        backgroundColor: bg,
        shape: shape,
        onPressed: () => onAction(tap, payload),
      );
    }
    return Chip(
      avatar: avatar,
      label: labelWidget,
      backgroundColor: bg,
      shape: shape,
    );
  }

  Widget _buildMetric(BuildContext context, Map<Object?, Object?> node) {
    final delta = node['delta'] as String?;
    final toneColor = _toneColor(context, node['tone'] as String?);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${node['label'] ?? ''}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '${node['value'] ?? ''}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: toneColor,
                  ),
            ),
            if (delta != null) ...[
              const SizedBox(height: 4),
              Text(
                delta,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: toneColor),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildListTile(BuildContext context, Map<Object?, Object?> node) {
    final tap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);
    return ListTile(
      leading:
          node['icon'] != null ? Icon(_resolveIcon('${node['icon']}')) : null,
      title: Text('${node['title'] ?? ''}'),
      subtitle: node['subtitle'] != null ? Text('${node['subtitle']}') : null,
      trailing: node['trailing'] is Map<Object?, Object?>
          ? render(context, node['trailing'] as Map<Object?, Object?>)
          : (node['trailing'] != null ? Text('${node['trailing']}') : null),
      onTap: tap == null ? null : () => onAction(tap, payload),
    );
  }

  Widget _buildProgress(BuildContext context, Map<Object?, Object?> node) {
    final value = _asDouble(node['value']);
    final label = node['label'] as String?;
    final color = _parseColor(node['color']);
    final bg = _parseColor(node['bg']);
    final h = (_asDouble(node['height']) ?? 6.0).clamp(2.0, 24.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(h / 2),
          child: LinearProgressIndicator(
            value: value?.clamp(0.0, 1.0),
            minHeight: h,
            color: color,
            backgroundColor: bg,
          ),
        ),
      ],
    );
  }

  Widget _buildBar(BuildContext context, Map<Object?, Object?> node) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final value = (_asDouble(node['value']) ?? 0.0).clamp(0.0, 1.0);
    final label = node['label'] as String?;
    final color = _parseColor(node['color']) ?? const Color(0xFF10B981);
    final bg = _parseColor(node['bg']) ??
        (isDark
            ? Colors.white.withValues(alpha: 0.14)
            : const Color(0xFFE2E8F0));
    final h = _asDouble(node['height']) ?? 8.0;
    final labelCol = _parseColor(node['labelColor']) ??
        (isDark ? Colors.white : const Color(0xFF1E293B));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null && label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              color: labelCol,
              fontSize: 12.0,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(h),
          child: Stack(
            children: [
              Container(height: h, color: bg),
              FractionallySizedBox(
                widthFactor: value,
                child: Container(
                  height: h,
                  decoration: BoxDecoration(
                    color: color,
                    boxShadow: [
                      BoxShadow(
                          color: color.withValues(alpha: 0.8), blurRadius: 6),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCircleProgress(
      BuildContext context, Map<Object?, Object?> node) {
    final value = (_asDouble(node['value']) ?? 1.0).clamp(0.0, 1.0);
    final size = _asDouble(node['size']) ?? 64.0;
    final stroke = _asDouble(node['stroke']) ?? 3.5;
    final color = _parseColor(node['color']) ?? const Color(0xFFF59E0B);
    final bg = _parseColor(node['bg']) ?? Colors.white12;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: stroke,
              backgroundColor: bg,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          if (node['child'] != null) _renderChild(context, node['child']),
        ],
      ),
    );
  }

  Widget _buildImage(BuildContext context, Map<Object?, Object?> node) {
    final fileRel = node['file'] as String?;
    final asset = node['asset'] as String?;
    final url = '${node['url'] ?? ''}';
    final fit = switch ('${node['fit'] ?? 'cover'}') {
      'contain' => BoxFit.contain,
      'fill' => BoxFit.fill,
      _ => BoxFit.cover,
    };
    final width = _asDouble(node['width']);
    final height = _asDouble(node['height']);
    final aspectRatio = _asDouble(node['aspectRatio']);
    final opacity = _asDouble(node['opacity']);
    final invert = node['invert'] == true;
    final rawHighlights = node['highlights'];
    final tapAction = node['onTap'] as String?;
    final tapCoords = node['onTapCoords'] == true;
    final tapPayload = _asStringMap(node['payload']);

    Widget img;
    Uint8List? fileBytes;
    if (fileRel != null && fileRel.isNotEmpty) {
      fileBytes = fileBytesLoader?.call(fileRel);
    }
    if (fileBytes != null && fileBytes.isNotEmpty) {
      img = Image.memory(
        fileBytes,
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
      );
    } else if (asset != null && asset.isNotEmpty) {
      final loaded = assetLoader?.call(asset);
      if (loaded != null && loaded.isNotEmpty) {
        img = Image.memory(
          loaded,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
        );
      } else {
        img = Image.asset(
          asset,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
        );
      }
    } else if (url.startsWith('data:image/') && url.contains(';base64,')) {
      final commaIdx = url.indexOf(';base64,') + 8;
      try {
        final bytes = base64Decode(url.substring(commaIdx));
        img = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
        );
      } catch (_) {
        img = const Icon(Icons.broken_image_outlined);
      }
    } else if (url.isNotEmpty) {
      img = Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          );
        },
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
      );
    } else {
      img = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    }

    if (invert) {
      // Soft warm-ivory ink inversion preserving alpha transparency for night reading.
      img = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          -0.92,
          0,
          0,
          0,
          238,
          0,
          -0.92,
          0,
          0,
          232,
          0,
          0,
          -0.92,
          0,
          214,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: img,
      );
    }
    if (opacity != null && opacity < 0.999) {
      img = Opacity(opacity: opacity.clamp(0.0, 1.0), child: img);
    }

    final backHighlights = <_ImageHighlightRect>[];
    final frontHighlights = <_ImageHighlightRect>[];
    if (rawHighlights is List) {
      for (final item in rawHighlights) {
        if (item is Map) {
          final x0 = _asDouble(item['x0']);
          final y0 = _asDouble(item['y0']);
          final x1 = _asDouble(item['x1']);
          final y1 = _asDouble(item['y1']);
          final x = x0 ?? _asDouble(item['x']) ?? 0.0;
          final y = y0 ?? _asDouble(item['y']) ?? 0.0;
          final w = (x0 != null && x1 != null)
              ? (x1 - x0)
              : (_asDouble(item['w']) ?? 0.0);
          final h = (y0 != null && y1 != null)
              ? (y1 - y0)
              : (_asDouble(item['h']) ?? 0.0);
          if (w > 0 && h > 0) {
            final isFront = item['front'] == true || item['cover'] == true;
            final rectObj = _ImageHighlightRect(
              x: x,
              y: y,
              w: w,
              h: h,
              color: _parseColor(item['color']) ?? const Color(0x66F59E0B),
              borderColor: _parseColor(item['borderColor']),
              radius: _asDouble(item['radius']) ?? 6.0,
              front: isFront,
            );
            if (isFront) {
              frontHighlights.add(rectObj);
            } else {
              backHighlights.add(rectObj);
            }
          }
        }
      }
    }

    Widget composed = img;
    if (rawHighlights != null ||
        backHighlights.isNotEmpty ||
        frontHighlights.isNotEmpty) {
      final imgId = '${node['file'] ?? node['asset'] ?? node['url'] ?? ''}';
      composed = Stack(
        fit: StackFit.expand,
        children: [
          _AnimatedImageHighlightsOverlay(
            key: ValueKey<String>('img_hl_back_$imgId'),
            highlights: backHighlights,
            rtl: node['rtl'] != false,
            isCoverLayer: false,
          ),
          composed,
          _AnimatedImageHighlightsOverlay(
            key: ValueKey<String>('img_hl_front_$imgId'),
            highlights: frontHighlights,
            rtl: node['rtl'] != false,
            isCoverLayer: true,
          ),
        ],
      );
    }

    if (tapAction != null && tapAction.isNotEmpty) {
      final tapChild = composed;
      composed = LayoutBuilder(
        builder: (ctx, constraints) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final pay = Map<String, Object?>.from(tapPayload);
            if (tapCoords &&
                constraints.maxWidth > 0 &&
                constraints.maxHeight > 0) {
              pay['nx'] = (details.localPosition.dx / constraints.maxWidth)
                  .clamp(0.0, 1.0);
              pay['ny'] = (details.localPosition.dy / constraints.maxHeight)
                  .clamp(0.0, 1.0);
            }
            onAction(tapAction, pay);
          },
          child: tapChild,
        ),
      );
    }

    if (aspectRatio != null && aspectRatio > 0) {
      composed = AspectRatio(aspectRatio: aspectRatio, child: composed);
    }

    final radius = _asDouble(node['radius']);
    if (radius != null && radius > 0) {
      return ClipRRect(
          borderRadius: BorderRadius.circular(radius), child: composed);
    }
    return composed;
  }

  Widget _buildButton(BuildContext context, Map<Object?, Object?> node) {
    final label = '${node['label'] ?? 'Action'}';
    final tap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);
    final disabled = node['disabled'] == true || tap == null;
    final onPressed = disabled ? null : () => onAction(tap, payload);
    final icon =
        node['icon'] != null ? Icon(_resolveIcon('${node['icon']}')) : null;
    final primary = node['primary'] == true;
    final outlined = node['outlined'] == true;

    Widget btn;
    if (outlined) {
      btn = icon != null
          ? OutlinedButton.icon(
              onPressed: onPressed, icon: icon, label: Text(label))
          : OutlinedButton(onPressed: onPressed, child: Text(label));
    } else if (primary) {
      btn = icon != null
          ? FilledButton.icon(
              onPressed: onPressed, icon: icon, label: Text(label))
          : FilledButton(onPressed: onPressed, child: Text(label));
    } else {
      btn = icon != null
          ? FilledButton.tonalIcon(
              onPressed: onPressed, icon: icon, label: Text(label))
          : FilledButton.tonal(onPressed: onPressed, child: Text(label));
    }

    if (node['fullWidth'] == true) {
      return SizedBox(width: double.infinity, child: btn);
    }
    return btn;
  }

  Widget _buildIconButton(BuildContext context, Map<Object?, Object?> node) {
    final tap = node['onTap'] as String?;
    final payload = _asStringMap(node['payload']);
    return IconButton(
      tooltip: node['tooltip'] as String?,
      icon: Icon(_resolveIcon('${node['icon'] ?? 'star'}')),
      onPressed: tap == null ? null : () => onAction(tap, payload),
    );
  }

  Widget _buildTextField(BuildContext context, Map<Object?, Object?> node) {
    final onChanged = node['onChanged'] as String?;
    final onSubmit = node['onSubmit'] as String?;
    final fieldKey = node['key'] as String?;
    final obscure = node['obscure'] == true;
    final maxLines = obscure ? 1 : (_asInt(node['maxLines']) ?? 1);
    return TextFormField(
      key: fieldKey != null ? ValueKey('quds_tf_$fieldKey') : null,
      initialValue: node['value']?.toString(),
      obscureText: obscure,
      enabled: node['enabled'] != false,
      maxLines: maxLines,
      keyboardType: _parseKeyboardType(node['keyboard'] as String?),
      decoration: InputDecoration(
        labelText: node['label'] as String?,
        hintText: node['hint'] as String?,
        errorText: node['errorText'] as String?,
        helperText: node['helperText'] as String?,
        filled: node['filled'] == true,
        prefixIcon: node['prefixIcon'] != null
            ? Icon(_resolveIcon('${node['prefixIcon']}'))
            : null,
        suffixIcon: node['suffixIcon'] != null
            ? Icon(_resolveIcon('${node['suffixIcon']}'))
            : null,
        border: const OutlineInputBorder(),
      ),
      onChanged: onChanged == null
          ? null
          : (val) => onAction(
              onChanged, {'value': val, if (fieldKey != null) 'key': fieldKey}),
      onFieldSubmitted: onSubmit == null
          ? null
          : (val) => onAction(
              onSubmit, {'value': val, if (fieldKey != null) 'key': fieldKey}),
    );
  }

  Widget _buildToggle(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final onChanged = node['onChanged'] as String?;
    final payload = _asStringMap(node['payload']);
    return SwitchListTile(
      key: keyStr != null ? ValueKey(keyStr) : null,
      title: Text('${node['label'] ?? ''}'),
      subtitle: node['subtitle'] != null ? Text('${node['subtitle']}') : null,
      value: node['value'] == true,
      activeThumbColor: _parseColor(node['activeColor']),
      onChanged: onChanged == null
          ? null
          : (v) => onAction(onChanged, {...payload, 'value': v}),
    );
  }

  Widget _buildSwitch(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final onChanged = node['onChanged'] as String?;
    final payload = _asStringMap(node['payload']);
    return Switch(
      key: keyStr != null ? ValueKey(keyStr) : null,
      value: node['value'] == true,
      activeThumbColor: _parseColor(node['activeColor']),
      onChanged: onChanged == null
          ? null
          : (v) => onAction(onChanged, {...payload, 'value': v}),
    );
  }

  Widget _buildSlider(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final minVal = _asDouble(node['min']) ?? 0.0;
    final rawMax = _asDouble(node['max']) ?? 100.0;
    final maxVal = rawMax > minVal ? rawMax : minVal + 1.0;
    final val = (_asDouble(node['value']) ?? minVal).clamp(minVal, maxVal);
    final divisions = _asInt(node['divisions']);
    final label = node['label'] as String?;
    final onChanged = node['onChanged'] as String?;
    final onChangeEnd = node['onChangeEnd'] as String?;
    final payload = _asStringMap(node['payload']);

    final slider = Slider(
      key: keyStr != null ? ValueKey(keyStr) : null,
      value: val,
      min: minVal,
      max: maxVal,
      divisions: divisions != null && divisions > 0 ? divisions : null,
      label: label ?? val.toStringAsFixed(val == val.roundToDouble() ? 0 : 1),
      activeColor: _parseColor(node['activeColor']),
      onChanged: onChanged == null
          ? null
          : (v) => onAction(onChanged, {...payload, 'value': v}),
      onChangeEnd: onChangeEnd == null
          ? null
          : (v) => onAction(onChangeEnd, {...payload, 'value': v}),
    );
    if (label == null || label.isEmpty) return slider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              Text(
                val.toStringAsFixed(val == val.roundToDouble() ? 0 : 1),
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        slider,
      ],
    );
  }

  Widget _buildDropdown(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final title = (node['title'] ?? node['label'])?.toString().trim();
    final hint = node['hint']?.toString().trim();
    final rawOptions = node['options'] ?? node['items'];
    final onChanged = node['onChanged'] as String?;
    final payload = _asStringMap(node['payload']);
    final iconName = node['icon'] as String?;
    final isDense = node['dense'] == true;

    final theme = Theme.of(context);
    final bgColor = _parseColor(node['bg']) ??
        theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45);
    final menuColor = _parseColor(node['menuColor']) ??
        theme.colorScheme.surfaceContainerHigh;
    final borderColor =
        _parseColor(node['borderColor']) ?? theme.colorScheme.outlineVariant;
    final accentColor =
        _parseColor(node['accentColor']) ?? theme.colorScheme.primary;
    final textColor =
        _parseColor(node['textColor']) ?? theme.colorScheme.onSurface;
    final subColor =
        _parseColor(node['subColor']) ?? theme.colorScheme.onSurfaceVariant;
    final radius = _asDouble(node['radius']) ?? 14.0;

    final entries = <(String key, String display, Object? rawValue)>[];
    final seenKeys = <String>{};
    if (rawOptions is List) {
      for (final item in rawOptions) {
        Object? rawVal;
        String disp;
        if (item is Map<Object?, Object?>) {
          rawVal = item.containsKey('value') ? item['value'] : item['id'];
          disp =
              '${item['title'] ?? item['label'] ?? item['text'] ?? rawVal ?? ''}';
        } else {
          rawVal = item;
          disp = '$item';
        }
        final k = '$rawVal';
        if (seenKeys.add(k)) {
          entries.add((k, disp, rawVal));
        }
      }
    }

    final currentRaw = node['value'];
    final currentKey = currentRaw != null ? '$currentRaw' : null;
    final effectiveKey = (currentKey != null && seenKeys.contains(currentKey))
        ? currentKey
        : (entries.isNotEmpty ? entries.first.$1 : null);

    final rawMap = <String, Object?>{
      for (final e in entries) e.$1: e.$3,
    };

    final dropdownWidget = DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: keyStr != null ? ValueKey(keyStr) : null,
        value: effectiveKey,
        isExpanded: true,
        isDense: true,
        menuMaxHeight: 360,
        borderRadius: BorderRadius.circular(16),
        dropdownColor: menuColor,
        icon: Icon(
          Icons.keyboard_arrow_down_rounded,
          color: accentColor,
          size: 22,
        ),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: isDense ? 12.5 : 13.5,
        ),
        hint: hint != null && hint.isNotEmpty
            ? Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: subColor, fontSize: 13),
              )
            : null,
        selectedItemBuilder: (ctx) => [
          for (final e in entries)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                e.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                  fontSize: isDense ? 12.5 : 13.5,
                ),
              ),
            ),
        ],
        items: [
          for (final e in entries)
            DropdownMenuItem<String>(
              value: e.$1,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      e.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: e.$1 == effectiveKey ? accentColor : textColor,
                        fontWeight: e.$1 == effectiveKey
                            ? FontWeight.w800
                            : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (e.$1 == effectiveKey)
                    Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: accentColor,
                    ),
                ],
              ),
            ),
        ],
        onChanged: onChanged == null
            ? null
            : (selectedKey) {
                if (selectedKey == null) return;
                final typedVal = rawMap.containsKey(selectedKey)
                    ? rawMap[selectedKey]
                    : selectedKey;
                onAction(onChanged, {...payload, 'value': typedVal});
              },
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDense ? 10 : 12,
        vertical: isDense ? 7 : 9,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (iconName != null && iconName.isNotEmpty) ...[
            Icon(_resolveIcon(iconName), size: 18, color: accentColor),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null && title.isNotEmpty) ...[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                      color: subColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                dropdownWidget,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final rawTabs = node['tabs'];
    if (rawTabs is! List || rawTabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final tabHeaders = <Tab>[];
    final tabBodies = <Widget>[];
    for (final raw in rawTabs) {
      if (raw is Map<Object?, Object?>) {
        final label = '${raw['label'] ?? raw['title'] ?? ''}';
        final iconName = raw['icon'] as String?;
        tabHeaders.add(
          Tab(
            text: label.isNotEmpty ? label : null,
            icon: iconName != null ? Icon(_resolveIcon(iconName)) : null,
          ),
        );
        tabBodies.add(
          _renderChild(context, raw['content'] ?? raw['child'] ?? raw['body']),
        );
      } else {
        tabHeaders.add(Tab(text: '$raw'));
        tabBodies.add(const SizedBox.shrink());
      }
    }
    final initialIndex =
        (_asInt(node['initialIndex']) ?? 0).clamp(0, tabHeaders.length - 1);
    final onChanged = node['onChanged'] as String?;
    final payload = _asStringMap(node['payload']);
    final height = _asDouble(node['height']) ?? 280.0;

    return DefaultTabController(
      key: keyStr != null ? ValueKey(keyStr) : null,
      length: tabHeaders.length,
      initialIndex: initialIndex,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            tabs: tabHeaders,
            isScrollable: node['isScrollable'] == true,
            indicatorColor: _parseColor(node['indicatorColor']),
            labelColor: _parseColor(node['labelColor']),
            onTap: onChanged == null
                ? null
                : (idx) => onAction(onChanged, {...payload, 'index': idx}),
          ),
          SizedBox(
            height: height,
            child: TabBarView(children: tabBodies),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs(
    BuildContext context,
    Map<Object?, Object?> node,
  ) {
    final keyStr = node['key'] as String?;
    final rawTabs = node['tabs'];
    if (rawTabs is! List || rawTabs.isEmpty) {
      return const SizedBox.shrink();
    }
    final items = <_SegmentedTabItem>[];
    for (final raw in rawTabs) {
      if (raw is Map<Object?, Object?>) {
        final label = '${raw['title'] ?? raw['label'] ?? raw['text'] ?? ''}';
        final iconName = raw['icon'] as String?;
        items.add(
          _SegmentedTabItem(
            label: label,
            icon: iconName != null && iconName.isNotEmpty
                ? _resolveIcon(iconName)
                : null,
          ),
        );
      } else {
        items.add(_SegmentedTabItem(label: '$raw'));
      }
    }
    final activeIndex =
        (_asInt(node['activeIndex']) ?? 0).clamp(0, items.length - 1);
    final onChanged = node['onChanged'] as String?;
    final payload = _asStringMap(node['payload']);
    final accentColor = _parseColor(node['accentColor']) ??
        Theme.of(context).colorScheme.primary;
    final bgColor = _parseColor(node['bg']);
    final pillBgColor = _parseColor(node['pillBg']);
    final swipeable = node['swipeable'] != false;
    final draggable = node['draggable'] != false;
    final transitionType =
        '${node['transitionType'] ?? node['preset'] ?? 'slide'}';
    final curve = _resolveCurve('${node['curve'] ?? 'easeOutCubic'}');
    final durationMs = (_asInt(node['durationMs']) ?? 340).clamp(80, 2000);
    final gap = _asDouble(node['gap']) ?? 12.0;
    final bodyWidget =
        node['body'] != null ? _renderChild(context, node['body']) : null;

    return _QudsSwipeableSegmentedTabs(
      key: keyStr != null ? ValueKey('seg_tabs_$keyStr') : null,
      items: items,
      activeIndex: activeIndex,
      accentColor: accentColor,
      bgColor: bgColor,
      pillBgColor: pillBgColor,
      swipeable: swipeable,
      draggable: draggable,
      transitionType: transitionType,
      curve: curve,
      durationMs: durationMs,
      gap: gap,
      body: bodyWidget,
      onSelect: (idx) {
        if (onChanged != null && onChanged.isNotEmpty) {
          onAction(onChanged, {...payload, 'index': idx});
        }
      },
    );
  }

  Widget _buildFormula(BuildContext context, Map<Object?, Object?> node) {
    final expr = '${node['expr'] ?? ''}';
    final color =
        _parseColor(node['color']) ?? Theme.of(context).colorScheme.onSurface;
    final size = (_asDouble(node['size']) ?? 15.5).clamp(10.0, 42.0);
    final bold = node['bold'] == true;
    final alignStr = '${node['align'] ?? 'start'}'.toLowerCase();
    final wrapAlign = switch (alignStr) {
      'center' => WrapAlignment.center,
      'end' || 'right' => WrapAlignment.end,
      _ => WrapAlignment.start,
    };
    return Directionality(
      textDirection: TextDirection.ltr,
      child: _QudsFormulaView(
        key: node['key'] != null ? ValueKey('formula_${node['key']}') : null,
        expr: expr,
        color: color,
        fontSize: size,
        bold: bold,
        alignment: wrapAlign,
      ),
    );
  }

  Widget _buildTicker(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final intervalMs = (_asInt(node['intervalMs']) ?? 2500).clamp(16, 60000);
    final running = node['running'] != false;
    final onTick = node['onTick'] as String?;
    final payload = _asStringMap(node['payload']);
    final child = _renderChild(context, node['child']);
    return _QudsPeriodicTicker(
      key: keyStr != null ? ValueKey('ticker_$keyStr') : null,
      intervalMs: intervalMs,
      running: running,
      onTick: () {
        if (onTick != null && onTick.isNotEmpty) {
          onAction(onTick, payload);
        }
      },
      child: child,
    );
  }

  Widget _buildBookPager(BuildContext context, Map<Object?, Object?> node) {
    final keyStr = node['key'] as String?;
    final pageKey = '${node['pageKey'] ?? '1'}';
    final rtl = node['rtl'] != false;
    final canNext = node['canNext'] != false;
    final canPrev = node['canPrev'] != false;
    final onNext = node['onNext'] as String?;
    final onPrev = node['onPrev'] as String?;
    final bg = _parseColor(node['bg']);
    final spineColor = _parseColor(node['spineColor']);
    final child = _renderChild(context, node['child']);
    final nextChild = node['nextChild'] != null
        ? _renderChild(context, node['nextChild'])
        : null;
    final prevChild = node['prevChild'] != null
        ? _renderChild(context, node['prevChild'])
        : null;
    return _QudsBookPagerWidget(
      key: keyStr != null ? ValueKey('bookPager_$keyStr') : null,
      pageKey: pageKey,
      rtl: rtl,
      canNext: canNext,
      canPrev: canPrev,
      bg: bg,
      spineColor: spineColor,
      onNext: (onNext != null && onNext.isNotEmpty)
          ? () => onAction(onNext, const <String, Object?>{})
          : null,
      onPrev: (onPrev != null && onPrev.isNotEmpty)
          ? () => onAction(onPrev, const <String, Object?>{})
          : null,
      nextChild: nextChild,
      prevChild: prevChild,
      child: child,
    );
  }

  Widget _buildDialog(BuildContext context, Map<Object?, Object?> node) {
    if (node['open'] == false) return const SizedBox.shrink();
    final keyStr = node['key'] as String?;
    final title = node['title'] as String?;
    final subtitle = node['subtitle'] as String?;
    final content =
        node['content'] != null ? _renderChild(context, node['content']) : null;
    final actions = _renderChildren(context, node['actions']);
    final onDismiss = node['onDismiss'] as String?;
    final payload = _asStringMap(node['payload']);
    final barrier = _parseColor(node['barrierColor']) ??
        Colors.black.withValues(alpha: 0.56);
    final radius = _asDouble(node['radius']) ?? 24.0;

    final card = _QudsEntranceMotion(
      kind: 'pop',
      durationMs: 220,
      child: Material(
        key: keyStr != null ? ValueKey(keyStr) : null,
        elevation: 16,
        color: Theme.of(context).colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(
            color:
                Theme.of(context).colorScheme.outline.withValues(alpha: 0.16),
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.of(context).size.height * 0.84,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null && title.isNotEmpty)
                  Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
                if (content != null) ...[
                  const SizedBox(height: 14),
                  Flexible(
                    child: SingleChildScrollView(
                      child: content,
                    ),
                  ),
                ],
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss == null ? null : () => onAction(onDismiss, payload),
      child: Container(
        color: barrier,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: GestureDetector(
          onTap: () {}, // Absorb taps inside dialog surface
          child: card,
        ),
      ),
    );
  }

  static Curve _parseCurve(String? name) => switch (name) {
        'linear' => Curves.linear,
        'easeIn' => Curves.easeIn,
        'easeOut' => Curves.easeOut,
        'fastOutSlowIn' => Curves.fastOutSlowIn,
        'bounceOut' => Curves.bounceOut,
        'elasticOut' => Curves.elasticOut,
        _ => Curves.easeInOut,
      };

  static TextInputType? _parseKeyboardType(String? name) => switch (name) {
        'number' || 'numeric' => TextInputType.number,
        'email' => TextInputType.emailAddress,
        'phone' => TextInputType.phone,
        'multiline' => TextInputType.multiline,
        'url' => TextInputType.url,
        _ => null,
      };

  Widget _buildCustom(BuildContext context, Map<Object?, Object?> node) {
    final name = '${node['name'] ?? ''}';
    final props = _asStringMap(node['props']);
    final rawChildren = node['children'];
    final children = <Map<Object?, Object?>>[
      if (rawChildren is List)
        for (final item in rawChildren)
          if (item is Map) Map<Object?, Object?>.from(item),
    ];

    final registry = widgetRegistry;
    if (registry != null && registry.has(name)) {
      final widget = registry.build(
        QudsWidgetContext(
          context: context,
          name: name,
          props: props,
          children: children,
          dispatch: onAction,
          renderChild: (childNode) => render(context, childNode),
          kernel: kernel,
        ),
      );
      if (widget != null) return widget;
    }

    final legacyBuilder = customWidgets[name];
    if (legacyBuilder != null) {
      return legacyBuilder(context, props, onAction);
    }

    final fallback = node['fallback'];
    if (fallback is Map) {
      return render(context, Map<Object?, Object?>.from(fallback));
    }

    return const SizedBox.shrink();
  }

  static List<Widget> _withGap(
    List<Widget> children,
    double gap, {
    required bool vertical,
  }) {
    if (gap <= 0 || children.length <= 1) return children;
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        out.add(vertical ? SizedBox(height: gap) : SizedBox(width: gap));
      }
      out.add(children[i]);
    }
    return out;
  }

  static double? _asDouble(Object? v) => v is num ? v.toDouble() : null;
  static int? _asInt(Object? v) => v is num ? v.toInt() : null;

  static Map<String, Object?> _asStringMap(Object? raw) {
    if (raw is! Map) return const {};
    return {for (final e in raw.entries) '${e.key}': e.value};
  }

  static MainAxisAlignment _mainAxis(Object? v) => switch ('$v') {
        'center' => MainAxisAlignment.center,
        'end' => MainAxisAlignment.end,
        'between' || 'spaceBetween' => MainAxisAlignment.spaceBetween,
        'around' || 'spaceAround' => MainAxisAlignment.spaceAround,
        'evenly' || 'spaceEvenly' => MainAxisAlignment.spaceEvenly,
        _ => MainAxisAlignment.start,
      };

  static CrossAxisAlignment _crossAxis(Object? v) => switch ('$v') {
        'center' => CrossAxisAlignment.center,
        'end' => CrossAxisAlignment.end,
        'start' => CrossAxisAlignment.start,
        _ => CrossAxisAlignment.stretch,
      };

  static TextAlign? _textAlign(String? v) => switch (v) {
        'center' => TextAlign.center,
        'right' => TextAlign.right,
        'left' => TextAlign.left,
        'end' => TextAlign.end,
        'start' => TextAlign.start,
        'justify' => TextAlign.justify,
        _ => null,
      };

  static Color? _parseColor(Object? raw) {
    if (raw is int) return Color(raw);
    if (raw is String) {
      if (raw == 'transparent') return Colors.transparent;
      if (raw.startsWith('#')) {
        final hex = raw.substring(1);
        final parsed =
            int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
        if (parsed != null) return Color(parsed);
      }
    }
    return null;
  }

  static Color? _toneColor(BuildContext context, String? tone) {
    final cs = Theme.of(context).colorScheme;
    return switch (tone) {
      'accent' || 'primary' => cs.primary,
      'success' => Colors.green.shade700,
      'warning' => Colors.amber.shade800,
      'danger' || 'error' => cs.error,
      'info' => Colors.blue.shade700,
      _ => null,
    };
  }

  static Color? _toneSurface(BuildContext context, String? tone) {
    final cs = Theme.of(context).colorScheme;
    return switch (tone) {
      'accent' || 'primary' => cs.primary.withValues(alpha: 0.13),
      'success' => Colors.green.withValues(alpha: 0.14),
      'warning' => Colors.amber.withValues(alpha: 0.16),
      'danger' || 'error' => cs.error.withValues(alpha: 0.14),
      'info' => Colors.blue.withValues(alpha: 0.13),
      _ => null,
    };
  }

  static String _defaultToneIcon(String tone) => switch (tone) {
        'success' => 'check',
        'warning' => 'warning',
        'danger' || 'error' => 'error',
        'accent' => 'sparkle',
        _ => 'info',
      };

  static AlignmentGeometry? _alignment(Object? v) => switch ('$v') {
        'center' => Alignment.center,
        'topCenter' => Alignment.topCenter,
        'bottomCenter' => Alignment.bottomCenter,
        'centerStart' => AlignmentDirectional.centerStart,
        'centerEnd' => AlignmentDirectional.centerEnd,
        'topStart' => AlignmentDirectional.topStart,
        'topEnd' => AlignmentDirectional.topEnd,
        'bottomStart' => AlignmentDirectional.bottomStart,
        'bottomEnd' => AlignmentDirectional.bottomEnd,
        _ => null,
      };

  static IconData _resolveIcon(String name) => switch (name) {
        'add' || 'plus' => Icons.add,
        'remove' || 'minus' => Icons.remove,
        'check' => Icons.check_circle_outline,
        'warning' => Icons.warning_amber_rounded,
        'error' => Icons.error_outline,
        'info' => Icons.info_outline,
        'sparkle' || 'star' => Icons.auto_awesome,
        'refresh' || 'sync' || 'replay' => Icons.replay_rounded,
        'cart' || 'shop' => Icons.shopping_cart_outlined,
        'settings' => Icons.settings_outlined,
        'home' => Icons.home_rounded,
        'search' => Icons.search,
        'send' => Icons.send,
        'bolt' => Icons.bolt_rounded,
        'cloud' => Icons.cloud_download_outlined,
        'play' => Icons.play_arrow_rounded,
        'rocket' => Icons.rocket_launch_rounded,
        'code' => Icons.code_rounded,
        'translate' => Icons.translate_rounded,
        'left' => Icons.chevron_left_rounded,
        'right' => Icons.chevron_right_rounded,
        'fire' || 'laser' => Icons.local_fire_department_rounded,
        'shield' => Icons.shield_rounded,
        'lock' => Icons.lock_rounded,
        'volume_up' => Icons.volume_up_rounded,
        'volume_off' => Icons.volume_off_rounded,
        'pause' => Icons.pause_rounded,
        'menu' => Icons.menu_rounded,
        'gift' => Icons.card_giftcard_rounded,
        'trophy' => Icons.emoji_events_rounded,
        'coin' => Icons.monetization_on_rounded,
        'flight' || 'jet' => Icons.flight_rounded,
        'radar' => Icons.radar_rounded,
        'story' || 'book' => Icons.auto_stories_rounded,
        'target' || 'crosshair' => Icons.gps_fixed_rounded,
        'speed' || 'turbo' => Icons.speed_rounded,
        'camera' => Icons.videocam_rounded,
        'radio' || 'comms' => Icons.headset_mic_rounded,
        'next' || 'forward' => Icons.arrow_forward_rounded,
        'back' => Icons.arrow_back_rounded,
        'medal' => Icons.military_tech_rounded,
        'planet' => Icons.public_rounded,
        'diamond' => Icons.diamond_rounded,
        'heart' => Icons.favorite_rounded,
        'skip' => Icons.fast_forward_rounded,
        'bug_report' || 'bug' => Icons.bug_report_rounded,
        'auto_awesome' => Icons.auto_awesome_rounded,
        'table_chart' || 'table' => Icons.table_chart_rounded,
        'smart_toy' || 'ai' || 'robot' => Icons.smart_toy_rounded,
        'memory' || 'cpu' || 'hardware' || 'sensors' => Icons.memory_rounded,
        'save' => Icons.save_rounded,
        'restore' => Icons.restore_rounded,
        'tune' || 'sliders' => Icons.tune_rounded,
        'layers' => Icons.layers_rounded,
        'security' => Icons.security_rounded,
        'analytics' => Icons.analytics_rounded,
        'terminal' || 'console' => Icons.terminal_rounded,
        'verified' => Icons.verified_rounded,
        'science' || 'functions' => Icons.science_rounded,
        'timer' || 'clock' || 'alarm' => Icons.timer_rounded,
        'delete' || 'trash' => Icons.delete_outline_rounded,
        'edit' => Icons.edit_rounded,
        'folder' || 'volume' => Icons.folder_rounded,
        'key' || 'vpn_key' => Icons.vpn_key_rounded,
        'close' => Icons.close_rounded,
        'calculate' || 'calc' => Icons.calculate_rounded,
        'history' => Icons.history_rounded,
        'swap' || 'convert' => Icons.swap_horiz_rounded,
        'backspace' => Icons.backspace_outlined,
        'copy' => Icons.content_copy_rounded,
        'animation' || 'transition' => Icons.animation_rounded,
        'eye' || 'visible' => Icons.visibility_rounded,
        'eye_off' || 'hidden' => Icons.visibility_off_rounded,
        'chart' || 'graph' || 'timeline' => Icons.show_chart_rounded,
        'cube' || 'view_in_ar' || '3d' => Icons.view_in_ar_rounded,
        'grid' => Icons.grid_4x4_rounded,
        'globe' || 'web' || 'network' => Icons.public_rounded,
        'bell' || 'notifications' => Icons.notifications_active_rounded,
        'stop' => Icons.stop_circle_rounded,
        'paste' || 'clipboard' => Icons.content_paste_rounded,
        'upload' || 'import' => Icons.upload_file_rounded,
        'file' || 'document' => Icons.description_rounded,
        'link' || 'ipc' => Icons.hub_rounded,
        'fingerprint' || 'biometrics' => Icons.fingerprint_rounded,
        'power' || 'autostart' => Icons.power_settings_new_rounded,
        'mic' || 'microphone' => Icons.mic_rounded,
        'location' => Icons.location_on_rounded,
        'bluetooth' => Icons.bluetooth_rounded,
        'usb' => Icons.usb_rounded,
        'texture' || 'palette' => Icons.palette_rounded,
        'schedule' || 'access_time' => Icons.schedule_rounded,
        'explore' || 'compass' => Icons.explore_rounded,
        'navigation' => Icons.navigation_rounded,
        'wb_sunny' || 'sun' => Icons.wb_sunny_rounded,
        'wb_twilight' || 'twilight' => Icons.wb_twilight_rounded,
        'nights_stay' || 'moon' => Icons.nights_stay_rounded,
        'bedtime' => Icons.bedtime_rounded,
        'light_mode' => Icons.light_mode_rounded,
        'dark_mode' => Icons.dark_mode_rounded,
        'mosque' => Icons.mosque_rounded,
        'spa' => Icons.spa_rounded,
        'share' => Icons.share_rounded,
        'menu_book' => Icons.menu_book_rounded,
        'touch_app' => Icons.touch_app_rounded,
        'notifications_off' => Icons.notifications_off_rounded,
        'notifications_active' => Icons.notifications_active_rounded,
        'check_circle' || 'check_circle_outline' => Icons.check_circle_rounded,
        'warning_amber' => Icons.warning_amber_rounded,
        'chevron_left' => Icons.chevron_left_rounded,
        'chevron_right' => Icons.chevron_right_rounded,
        'my_location' || 'gps_fixed' => Icons.my_location_rounded,
        'location_on' => Icons.location_on_rounded,
        'music_note' => Icons.music_note_rounded,
        'stop_circle' => Icons.stop_circle_rounded,
        'power_settings_new' => Icons.power_settings_new_rounded,
        'event_available' => Icons.event_available_rounded,
        'backup' || 'cloud_upload' => Icons.backup_rounded,
        'download' => Icons.download_rounded,
        'bookmark' => Icons.bookmark_rounded,
        'bookmark_border' => Icons.bookmark_border_rounded,
        'list' || 'format_list_bulleted' => Icons.format_list_bulleted_rounded,
        'auto_stories' => Icons.auto_stories_rounded,
        'visibility' => Icons.visibility_rounded,
        'visibility_off' => Icons.visibility_off_rounded,
        'repeat' => Icons.repeat_rounded,
        'repeat_one' => Icons.repeat_one_rounded,
        'edit_note' => Icons.edit_note_rounded,
        'local_fire_department' => Icons.local_fire_department_rounded,
        'apps' => Icons.apps_rounded,
        'dashboard' => Icons.dashboard_rounded,
        'more_horiz' => Icons.more_horiz_rounded,
        'more_vert' => Icons.more_vert_rounded,
        'format_quote' => Icons.format_quote_rounded,
        'library_books' => Icons.library_books_rounded,
        'headphones' => Icons.headphones_rounded,
        'auto_fix_high' => Icons.auto_fix_high_rounded,
        'menu_open' => Icons.menu_open_rounded,
        'bookmark_added' => Icons.bookmark_added_rounded,
        'star_rounded' => Icons.star_rounded,
        'expand_more' => Icons.expand_more_rounded,
        'expand_less' => Icons.expand_less_rounded,
        'skip_previous' => Icons.skip_previous_rounded,
        'skip_next' => Icons.skip_next_rounded,
        'play_arrow' => Icons.play_arrow_rounded,
        'fast_rewind' => Icons.fast_rewind_rounded,
        'fast_forward' => Icons.fast_forward_rounded,
        'graphic_eq' => Icons.graphic_eq_rounded,
        'record_voice_over' => Icons.record_voice_over_rounded,
        'queue_music' => Icons.queue_music_rounded,
        'widgets' => Icons.widgets_rounded,
        'hourglass_top' => Icons.hourglass_top_rounded,
        'arrow_back' => Icons.arrow_back_rounded,
        'arrow_forward' => Icons.arrow_forward_rounded,
        'lightbulb' || 'hint' => Icons.lightbulb_rounded,
        'sort' => Icons.sort_rounded,
        'undo' => Icons.undo_rounded,
        'redo' => Icons.redo_rounded,
        'north' || 'arrow_upward' => Icons.north_rounded,
        'south' || 'arrow_downward' => Icons.south_rounded,
        'delete_outline' => Icons.delete_outline_rounded,
        'wifi' => Icons.wifi_rounded,
        'wifi_tethering' || 'hotspot' => Icons.wifi_tethering_rounded,
        'qr_code' => Icons.qr_code_rounded,
        'qr_code_scanner' => Icons.qr_code_scanner_rounded,
        'groups' => Icons.groups_rounded,
        'person' => Icons.person_rounded,
        'style' => Icons.style_rounded,
        'chat' || 'chat_bubble' => Icons.chat_bubble_outline_rounded,
        'bar_chart' || 'leaderboard' => Icons.leaderboard_rounded,
        'emoji_emotions' => Icons.emoji_emotions_outlined,
        'auto_awesome_mosaic' => Icons.auto_awesome_mosaic_rounded,
        _ => Icons.circle_outlined,
      };
}

class _SegmentedTabItem {
  const _SegmentedTabItem({required this.label, this.icon});
  final String label;
  final IconData? icon;
}

class _QudsSwipeableSegmentedTabs extends StatefulWidget {
  const _QudsSwipeableSegmentedTabs({
    super.key,
    required this.items,
    required this.activeIndex,
    required this.accentColor,
    this.bgColor,
    this.pillBgColor,
    required this.swipeable,
    required this.draggable,
    required this.transitionType,
    required this.curve,
    required this.durationMs,
    required this.gap,
    required this.body,
    required this.onSelect,
  });

  final List<_SegmentedTabItem> items;
  final int activeIndex;
  final Color accentColor;
  final Color? bgColor;
  final Color? pillBgColor;
  final bool swipeable;
  final bool draggable;
  final String transitionType;
  final Curve curve;
  final int durationMs;
  final double gap;
  final Widget? body;
  final ValueChanged<int> onSelect;

  @override
  State<_QudsSwipeableSegmentedTabs> createState() =>
      _QudsSwipeableSegmentedTabsState();
}

class _QudsSwipeableSegmentedTabsState
    extends State<_QudsSwipeableSegmentedTabs> {
  bool _isDraggingPill = false;
  double _dragSlot = 0.0;
  int _lastIndex = 0;
  int _moveDir = 1;
  double _bodySwipeAccum = 0.0;

  @override
  void initState() {
    super.initState();
    _lastIndex = widget.activeIndex;
  }

  @override
  void didUpdateWidget(covariant _QudsSwipeableSegmentedTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeIndex != oldWidget.activeIndex) {
      _moveDir = widget.activeIndex >= oldWidget.activeIndex ? 1 : -1;
      _lastIndex = widget.activeIndex;
    }
  }

  int _slotToIndex(int slot, int count, bool isRtl) =>
      (isRtl ? (count - 1 - slot) : slot).clamp(0, count - 1);

  int _indexToSlot(int idx, int count, bool isRtl) =>
      (isRtl ? (count - 1 - idx) : idx).clamp(0, count - 1);

  void _selectIndex(int nextIdx) {
    final clamped = nextIdx.clamp(0, widget.items.length - 1);
    if (clamped == widget.activeIndex) return;
    setState(() {
      _moveDir = clamped >= _lastIndex ? 1 : -1;
      _lastIndex = clamped;
    });
    widget.onSelect(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final count = widget.items.length;
    if (count == 0) return const SizedBox.shrink();

    final barBg = widget.bgColor ??
        (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0));
    final pillBg = widget.pillBgColor ??
        (isDark ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF));
    final activeSlot = _indexToSlot(widget.activeIndex, count, isRtl);
    final currentSlot = _isDraggingPill ? _dragSlot : activeSlot.toDouble();
    final highlightedIndex =
        _slotToIndex(currentSlot.round().clamp(0, count - 1), count, isRtl);

    final tabBar = LayoutBuilder(
      builder: (ctx, constraints) {
        final totalW =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;
        const pad = 4.0;
        final innerW = math.max(1.0, totalW - pad * 2);
        final tabW = innerW / count;
        final pillLeft = pad + currentSlot.clamp(0.0, count - 1.0) * tabW;

        Widget barContent = Container(
          height: 48,
          decoration: BoxDecoration(
            color: barBg,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: _isDraggingPill
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: pillLeft,
                top: pad,
                bottom: pad,
                width: tabW,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 140),
                  scale: _isDraggingPill ? 1.03 : 1.0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: widget.accentColor.withValues(
                          alpha: _isDraggingPill ? 0.55 : 0.22,
                        ),
                        width: _isDraggingPill ? 1.4 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: _isDraggingPill ? 0.16 : 0.08,
                          ),
                          blurRadius: _isDraggingPill ? 12 : 6,
                          offset: Offset(0, _isDraggingPill ? 3 : 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(pad),
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: () => _selectIndex(i),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (widget.items[i].icon != null) ...[
                                    Icon(
                                      widget.items[i].icon,
                                      size: 16,
                                      color: highlightedIndex == i
                                          ? widget.accentColor
                                          : (isDark
                                              ? const Color(0xFF94A3B8)
                                              : const Color(0xFF64748B)),
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Flexible(
                                    child: Text(
                                      widget.items[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: highlightedIndex == i
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: highlightedIndex == i
                                            ? widget.accentColor
                                            : (isDark
                                                ? const Color(0xFFCBD5E1)
                                                : const Color(0xFF475569)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

        if (widget.draggable) {
          barContent = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (details) {
              final localX =
                  (details.localPosition.dx - pad).clamp(0.0, innerW);
              final tappedSlot = (localX / tabW).floor().clamp(0, count - 1);
              setState(() {
                _isDraggingPill = true;
                _dragSlot = tappedSlot.toDouble();
              });
            },
            onHorizontalDragUpdate: (details) {
              if (!_isDraggingPill) return;
              setState(() {
                _dragSlot = (_dragSlot + details.delta.dx / tabW)
                    .clamp(0.0, count - 1.0);
              });
            },
            onHorizontalDragEnd: (details) {
              if (!_isDraggingPill) return;
              final vx = details.primaryVelocity ?? 0.0;
              var targetSlot = _dragSlot.round();
              if (vx.abs() > 260) {
                targetSlot = (vx > 0 ? _dragSlot.ceil() : _dragSlot.floor());
              }
              targetSlot = targetSlot.clamp(0, count - 1);
              final targetIndex = _slotToIndex(targetSlot, count, isRtl);
              setState(() => _isDraggingPill = false);
              _selectIndex(targetIndex);
            },
            onHorizontalDragCancel: () {
              if (_isDraggingPill) {
                setState(() => _isDraggingPill = false);
              }
            },
            child: barContent,
          );
        }

        return barContent;
      },
    );

    if (widget.body == null) return tabBar;

    final dirSign = isRtl ? -1.0 : 1.0;
    final rawKind = widget.transitionType.toLowerCase();
    final effectiveKind = (rawKind == 'slide' || rawKind == 'slidehorizontal')
        ? (_moveDir >= 0 ? 'slideleft' : 'slideright')
        : rawKind;

    Widget bodySection = AnimatedSwitcher(
      duration: Duration(milliseconds: widget.durationMs),
      reverseDuration:
          Duration(milliseconds: (widget.durationMs * 0.72).round()),
      switchInCurve: widget.curve,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.passthrough,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (childWidget, anim) =>
          QudsSduiRenderer._buildCinematicTransition(
        childWidget,
        anim,
        kind: effectiveKind,
        dirSign: dirSign,
      ),
      child: KeyedSubtree(
        key: ValueKey<String>(
          'quds_seg_body_${widget.activeIndex}_$effectiveKind',
        ),
        child: widget.body!,
      ),
    );

    if (widget.swipeable) {
      bodySection = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _bodySwipeAccum = 0.0,
        onHorizontalDragUpdate: (details) {
          _bodySwipeAccum += details.delta.dx;
        },
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0.0;
          final dx = _bodySwipeAccum;
          _bodySwipeAccum = 0.0;
          if (vx.abs() < 180 && dx.abs() < 48) return;
          final swipeRight = vx.abs() >= 180 ? vx > 0 : dx > 0;
          // In RTL, swiping right goes to next tab (+1); in LTR, swiping left goes to next tab (+1).
          final delta = isRtl ? (swipeRight ? 1 : -1) : (swipeRight ? -1 : 1);
          final nextIdx = (widget.activeIndex + delta).clamp(0, count - 1);
          _selectIndex(nextIdx);
        },
        child: bodySection,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tabBar,
        SizedBox(height: widget.gap),
        bodySection,
      ],
    );
  }
}

/// Symmetrical center-outward opening theatrical curtain reveal.
class _CurtainRevealClipper extends CustomClipper<Path> {
  const _CurtainRevealClipper(this.progress);
  final double progress;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final halfW = (size.width * 0.5) * p;
    final cx = size.width * 0.5;
    final path = Path()
      ..addRect(Rect.fromLTRB(cx - halfW, 0, cx + halfW, size.height));
    return path;
  }

  @override
  bool shouldReclip(covariant _CurtainRevealClipper oldClipper) =>
      (oldClipper.progress - progress).abs() > 1e-4;
}

/// 8x8 dissolving wall / melting tiles reveal clipper.
class _WallDissolveClipper extends CustomClipper<Path> {
  const _WallDissolveClipper(this.progress);
  final double progress;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final path = Path();
    if (p >= 0.995) {
      path.addRect(Offset.zero & size);
      return path;
    }
    const cols = 8;
    const rows = 8;
    final cw = size.width / cols;
    final ch = size.height / rows;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        // Organic diagonal + pseudo-random jitter delay so wall melts smoothly
        final diag = (r / (rows - 1) + c / (cols - 1)) * 0.5;
        final hash = (((r * 37 + c * 17) % 11) / 11.0) * 0.28;
        final start = (diag * 0.45 + hash).clamp(0.0, 0.72);
        final local = ((p - start) / (1.0 - start)).clamp(0.0, 1.0);
        if (local <= 0.01) continue;
        final scale = local;
        final w = (cw + 0.8) * scale;
        final h = (ch + 0.8) * scale;
        final cx = (c + 0.5) * cw;
        final cy = (r + 0.5) * ch;
        final radius = (1.0 - scale) * math.min(cw, ch) * 0.35;
        final rect =
            Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
        if (radius > 0.5) {
          path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
        } else {
          path.addRect(rect);
        }
      }
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _WallDissolveClipper oldClipper) =>
      (oldClipper.progress - progress).abs() > 1e-4;
}

/// Horizontal Venetian blinds reveal clipper.
class _VenetianBlindsClipper extends CustomClipper<Path> {
  const _VenetianBlindsClipper(this.progress, {this.slats = 7});
  final double progress;
  final int slats;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final path = Path();
    if (p >= 0.995) {
      path.addRect(Offset.zero & size);
      return path;
    }
    final slatH = size.height / slats;
    for (var i = 0; i < slats; i++) {
      final delay = (i / slats) * 0.22;
      final local = ((p - delay) / (1.0 - delay)).clamp(0.0, 1.0);
      if (local <= 0.005) continue;
      final h = (slatH + 0.8) * local;
      final top = i * slatH + (slatH - h) * 0.5;
      path.addRect(Rect.fromLTWH(0, top, size.width, h));
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _VenetianBlindsClipper oldClipper) =>
      (oldClipper.progress - progress).abs() > 1e-4;
}

/// Circular expanding iris wipe from center.
class _CircularIrisClipper extends CustomClipper<Path> {
  const _CircularIrisClipper(this.progress);
  final double progress;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR =
        math.sqrt(size.width * size.width + size.height * size.height) * 0.55;
    return Path()..addOval(Rect.fromCircle(center: center, radius: maxR * p));
  }

  @override
  bool shouldReclip(covariant _CircularIrisClipper oldClipper) =>
      (oldClipper.progress - progress).abs() > 1e-4;
}

/// Liquid sine-wave curtain sweeping smoothly from top to bottom.
class _WaveRevealClipper extends CustomClipper<Path> {
  const _WaveRevealClipper(this.progress);
  final double progress;

  @override
  Path getClip(Size size) {
    final p = progress.clamp(0.0, 1.0);
    final path = Path();
    if (p >= 0.995) {
      path.addRect(Offset.zero & size);
      return path;
    }
    final amp = math.sin(p * math.pi) * 26.0;
    final baseY = (size.height + amp * 2) * p - amp;
    path.moveTo(0, 0);
    path.lineTo(size.width, 0);
    const steps = 24;
    for (var i = steps; i >= 0; i--) {
      final frac = i / steps;
      final x = size.width * frac;
      final wave = math.sin(frac * math.pi * 2.5 + p * math.pi * 2.0) * amp;
      path.lineTo(x, (baseY + wave).clamp(0.0, size.height));
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _WaveRevealClipper oldClipper) =>
      (oldClipper.progress - progress).abs() > 1e-4;
}

/// General-purpose lightweight math formula renderer supporting stacked
/// `\frac{num}{den}`, subscripts `x_{i}` / `x_i`, superscripts `x^{n}` / `x^2`,
/// `\sqrt{x}`, and common Greek/math symbols with zero external dependencies.
class _QudsFormulaView extends StatelessWidget {
  const _QudsFormulaView({
    super.key,
    required this.expr,
    required this.color,
    required this.fontSize,
    required this.bold,
    required this.alignment,
  });

  final String expr;
  final Color color;
  final double fontSize;
  final bool bold;
  final WrapAlignment alignment;

  static const Map<String, String> _symbols = {
    'Omega': 'Ω',
    'omega': 'ω',
    'alpha': 'α',
    'beta': 'β',
    'gamma': 'γ',
    'delta': 'δ',
    'Delta': 'Δ',
    'theta': 'θ',
    'lambda': 'λ',
    'mu': 'μ',
    'pi': 'π',
    'sigma': 'σ',
    'Sigma': 'Σ',
    'phi': 'φ',
    'Phi': 'Φ',
    'times': '×',
    'cdot': '·',
    'div': '÷',
    'pm': '±',
    'approx': '≈',
    'neq': '≠',
    'leq': '≤',
    'geq': '≥',
    'to': '→',
    'rightarrow': '→',
    'Rightarrow': '⇒',
    'leftarrow': '←',
    'infty': '∞',
    'sum': '∑',
    'int': '∫',
    'degree': '°',
    'quad': '   ',
    'checkmark': '✓',
  };

  @override
  Widget build(BuildContext context) {
    final parts = _parseSequence(expr, fontSize);
    return Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 6,
      children: parts,
    );
  }

  TextStyle _style(double sz, {bool italic = false}) => TextStyle(
        color: color,
        fontSize: sz,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        height: 1.18,
      );

  (String, int) _readBracedOrAtom(String s, int i) {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
    if (i >= s.length) return ('', i);
    if (s[i] == '{' || s[i] == '[') {
      final openCh = s[i];
      final closeCh = openCh == '{' ? '}' : ']';
      var depth = 0;
      final start = i + 1;
      for (var k = i; k < s.length; k++) {
        if (s[k] == openCh) {
          depth++;
        } else if (s[k] == closeCh) {
          depth--;
          if (depth == 0) {
            return (s.substring(start, k), k + 1);
          }
        }
      }
      return (s.substring(start), s.length);
    }
    if (s[i] == '\\') {
      var k = i + 1;
      while (k < s.length && RegExp(r'[A-Za-z]').hasMatch(s[k])) {
        k++;
      }
      return (s.substring(i, k), k);
    }
    return (s[i], i + 1);
  }

  List<Widget> _parseSequence(String src, double sz) {
    final out = <Widget>[];
    final buf = StringBuffer();

    void flushBuf() {
      if (buf.isEmpty) return;
      final txt = buf.toString();
      buf.clear();
      out.add(Text(txt, style: _style(sz)));
    }

    var i = 0;
    while (i < src.length) {
      final ch = src[i];
      if (ch == '\\') {
        var k = i + 1;
        while (k < src.length && RegExp(r'[A-Za-z]').hasMatch(src[k])) {
          k++;
        }
        final cmd = src.substring(i + 1, k);
        if (cmd == 'frac') {
          flushBuf();
          final (numStr, next1) = _readBracedOrAtom(src, k);
          final (denStr, next2) = _readBracedOrAtom(src, next1);
          final subSz = math.max(9.5, sz * 0.80);
          out.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: _parseSequence(numStr, subSz),
                      ),
                    ),
                    Container(
                      height: 1.3,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: color.withValues(alpha: 0.88),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: _parseSequence(denStr, subSz),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          i = next2;
          continue;
        }
        if (cmd == 'sqrt') {
          flushBuf();
          final (inner, next1) = _readBracedOrAtom(src, k);
          out.add(
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text('√', style: _style(sz * 1.08)),
                Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: color.withValues(alpha: 0.88),
                        width: 1.2,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 2, right: 2, top: 1),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _parseSequence(inner, sz * 0.94),
                  ),
                ),
              ],
            ),
          );
          i = next1;
          continue;
        }
        if (cmd == 'text' || cmd == 'mathrm') {
          flushBuf();
          final (inner, next1) = _readBracedOrAtom(src, k);
          out.add(Text(inner, style: _style(sz)));
          i = next1;
          continue;
        }
        final sym = _symbols[cmd];
        if (sym != null) {
          buf.write(sym);
          i = k;
          continue;
        }
        if (cmd.isEmpty && k < src.length) {
          final nextCh = src[k];
          if (nextCh == ';' || nextCh == ',' || nextCh == ':') {
            buf.write(' ');
          } else {
            buf.write(nextCh);
          }
          i = k + 1;
          continue;
        }
        buf.write(cmd);
        i = k;
        continue;
      }

      if (ch == '_' || ch == '^') {
        flushBuf();
        final isSub = ch == '_';
        final (scriptStr, next1) = _readBracedOrAtom(src, i + 1);
        final subSz = math.max(8.5, sz * 0.70);
        out.add(
          Transform.translate(
            offset: Offset(0, isSub ? sz * 0.24 : -sz * 0.24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: _parseSequence(scriptStr, subSz),
            ),
          ),
        );
        i = next1;
        continue;
      }

      if (ch == '{' || ch == '}') {
        i++;
        continue;
      }

      buf.write(ch);
      i++;
    }

    flushBuf();
    return out;
  }
}

/// Safe general-purpose periodic step timer wrapper that dispatches `onTick`
/// at `intervalMs` while `running` is true.
class _QudsPeriodicTicker extends StatefulWidget {
  const _QudsPeriodicTicker({
    super.key,
    required this.intervalMs,
    required this.running,
    required this.onTick,
    required this.child,
  });

  final int intervalMs;
  final bool running;
  final VoidCallback onTick;
  final Widget child;

  @override
  State<_QudsPeriodicTicker> createState() => _QudsPeriodicTickerState();
}

class _QudsPeriodicTickerState extends State<_QudsPeriodicTicker> {
  Timer? _timer;

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (widget.running) {
      _timer = Timer.periodic(
        Duration(milliseconds: widget.intervalMs),
        (_) {
          if (mounted && widget.running) {
            widget.onTick();
          }
        },
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _QudsPeriodicTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running != widget.running ||
        oldWidget.intervalMs != widget.intervalMs) {
      _syncTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// General-purpose 60 FPS GPU rotation wrapper with shortest-path circular
/// angle unwrapping (e.g. 358° -> 2° rotates +4° instead of -356°).
class _QudsSmoothRotation extends StatefulWidget {
  const _QudsSmoothRotation({
    super.key,
    required this.angleDeg,
    required this.durationMs,
    required this.curve,
    required this.child,
  });

  final double angleDeg;
  final int durationMs;
  final Curve curve;
  final Widget child;

  @override
  State<_QudsSmoothRotation> createState() => _QudsSmoothRotationState();
}

class _QudsSmoothRotationState extends State<_QudsSmoothRotation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _currentDeg;
  late double _beginDeg;
  late double _targetDeg;

  @override
  void initState() {
    super.initState();
    _currentDeg = widget.angleDeg;
    _beginDeg = widget.angleDeg;
    _targetDeg = widget.angleDeg;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.durationMs.clamp(16, 2000)),
    )..addListener(() {
        final t = widget.curve.transform(_controller.value);
        _currentDeg = _beginDeg + (_targetDeg - _beginDeg) * t;
      });
  }

  @override
  void didUpdateWidget(covariant _QudsSmoothRotation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.durationMs <= 0) {
      _controller.stop();
      _currentDeg = widget.angleDeg;
      _beginDeg = widget.angleDeg;
      _targetDeg = widget.angleDeg;
      return;
    }
    if ((widget.angleDeg - oldWidget.angleDeg).abs() > 0.05) {
      // Shortest circular angular delta in [-180, 180)
      var diff =
          ((widget.angleDeg - _currentDeg) % 360.0 + 540.0) % 360.0 - 180.0;
      if (diff.abs() < 0.05) return;
      _beginDeg = _currentDeg;
      _targetDeg = _currentDeg + diff;
      _controller.duration =
          Duration(milliseconds: widget.durationMs.clamp(16, 2000));
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.durationMs <= 0) {
      return Transform.rotate(
        angle: widget.angleDeg * math.pi / 180.0,
        child: widget.child,
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = widget.curve.transform(_controller.value);
        final deg = _beginDeg + (_targetDeg - _beginDeg) * t;
        return Transform.rotate(
          angle: deg * math.pi / 180.0,
          child: child,
        );
      },
    );
  }
}

class _ImageHighlightRect {
  const _ImageHighlightRect({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.color,
    this.borderColor,
    required this.radius,
    this.front = false,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final Color color;
  final Color? borderColor;
  final double radius;
  final bool front;
}

bool _imageHighlightRectEquals(
  _ImageHighlightRect x,
  _ImageHighlightRect y,
) {
  return (x.x - y.x).abs() <= 1e-4 &&
      (x.y - y.y).abs() <= 1e-4 &&
      (x.w - y.w).abs() <= 1e-4 &&
      (x.h - y.h).abs() <= 1e-4 &&
      x.color == y.color &&
      x.borderColor == y.borderColor &&
      x.front == y.front &&
      (x.radius - y.radius).abs() <= 1e-3;
}

bool _imageHighlightListsEqual(
  List<_ImageHighlightRect> a,
  List<_ImageHighlightRect> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!_imageHighlightRectEquals(a[i], b[i])) return false;
  }
  return true;
}

class _AnimatedImageHighlightsOverlay extends StatefulWidget {
  const _AnimatedImageHighlightsOverlay({
    super.key,
    required this.highlights,
    required this.rtl,
    this.isCoverLayer = false,
  });

  final List<_ImageHighlightRect> highlights;
  final bool rtl;
  final bool isCoverLayer;

  @override
  State<_AnimatedImageHighlightsOverlay> createState() =>
      _AnimatedImageHighlightsOverlayState();
}

class _AnimatedImageHighlightsOverlayState
    extends State<_AnimatedImageHighlightsOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  List<_ImageHighlightRect> _currentRects = const [];
  List<_ImageHighlightRect> _steadyRects = const [];
  List<_ImageHighlightRect> _leavingRects = const [];
  List<_ImageHighlightRect> _enteringRects = const [];

  @override
  void initState() {
    super.initState();
    // Start settled on mount/remount (e.g. during page-turn curl or rebuild) so
    // existing highlights NEVER replay their entrance animation unexpectedly!
    _currentRects = List<_ImageHighlightRect>.of(widget.highlights);
    _steadyRects = _currentRects;
    _leavingRects = const [];
    _enteringRects = const [];
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: 1.0,
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant _AnimatedImageHighlightsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_imageHighlightListsEqual(_currentRects, widget.highlights)) {
      return;
    }
    final prev = _currentRects;
    final next = List<_ImageHighlightRect>.of(widget.highlights);
    final steady = <_ImageHighlightRect>[];
    final leaving = <_ImageHighlightRect>[];
    final entering = <_ImageHighlightRect>[];

    final matchedNext = List<bool>.filled(next.length, false);
    for (final p in prev) {
      var foundIdx = -1;
      for (var j = 0; j < next.length; j++) {
        if (!matchedNext[j] && _imageHighlightRectEquals(p, next[j])) {
          foundIdx = j;
          break;
        }
      }
      if (foundIdx >= 0) {
        matchedNext[foundIdx] = true;
        steady.add(next[foundIdx]);
      } else {
        leaving.add(p);
      }
    }
    for (var j = 0; j < next.length; j++) {
      if (!matchedNext[j]) {
        entering.add(next[j]);
      }
    }

    _currentRects = next;
    _steadyRects = steady;
    _leavingRects = leaving;
    _enteringRects = entering;

    if (leaving.isEmpty && entering.isEmpty) {
      _ctrl.value = 1.0;
      return;
    }
    _ctrl.duration = Duration(
      milliseconds: entering.isEmpty ? 260 : 380,
    );
    _ctrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_steadyRects.isEmpty &&
        _leavingRects.isEmpty &&
        _enteringRects.isEmpty) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: CustomPaint(
        painter: _AnimatedImageHighlightsPainter(
          steadyRects: _steadyRects,
          leavingRects: _leavingRects,
          enteringRects: _enteringRects,
          progress:
              Curves.easeInOutCubic.transform(_ctrl.value.clamp(0.0, 1.0)),
          rtl: widget.rtl,
          isCoverLayer: widget.isCoverLayer,
        ),
      ),
    );
  }
}

class _AnimatedImageHighlightsPainter extends CustomPainter {
  const _AnimatedImageHighlightsPainter({
    required this.steadyRects,
    required this.leavingRects,
    required this.enteringRects,
    required this.progress,
    required this.rtl,
    required this.isCoverLayer,
  });

  final List<_ImageHighlightRect> steadyRects;
  final List<_ImageHighlightRect> leavingRects;
  final List<_ImageHighlightRect> enteringRects;
  final double progress;
  final bool rtl;
  final bool isCoverLayer;

  static double _avgY(List<_ImageHighlightRect> list) {
    if (list.isEmpty) return 0.5;
    var sum = 0.0;
    for (final r in list) {
      sum += r.y + r.h * 0.5;
    }
    return sum / list.length;
  }

  void _drawCoverPill(
    Canvas canvas,
    Rect rect,
    _ImageHighlightRect r,
    double alphaScale,
  ) {
    final inflateRect = rect.inflate(1.2);
    final rrect =
        RRect.fromRectAndRadius(inflateRect, Radius.circular(r.radius));
    final fillAlpha = (r.color.a * alphaScale).clamp(0.0, 1.0);
    if (fillAlpha <= 0.005) return;
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = r.color.withValues(alpha: fillAlpha);
    canvas.drawRRect(rrect, fillPaint);

    // Soft dashed/hairline ornamental border on cover cards
    final borderBase = r.borderColor ??
        (r.color.computeLuminance() > 0.5
            ? const Color(0xFFB89A67)
            : const Color(0xFF334E7B));
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color =
          borderBase.withValues(alpha: (0.45 * alphaScale).clamp(0.0, 1.0));
    canvas.drawRRect(rrect, borderPaint);

    // Subtle horizontal center guideline so covered lines look like clean flashcards
    final lineY = inflateRect.center.dy;
    final inset = (inflateRect.width * 0.14).clamp(6.0, 28.0);
    if (inflateRect.width > inset * 2 + 12) {
      final linePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round
        ..color =
            borderBase.withValues(alpha: (0.28 * alphaScale).clamp(0.0, 1.0));
      canvas.drawLine(
        Offset(inflateRect.left + inset, lineY),
        Offset(inflateRect.right - inset, lineY),
        linePaint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final t = progress.clamp(0.0, 1.0);

    // 1. Steady highlights (unchanged across updates): rock-solid, zero re-animation!
    if (steadyRects.isNotEmpty) {
      final steadyPaint = Paint()..style = PaintingStyle.fill;
      for (final r in steadyRects) {
        final rect = Rect.fromLTWH(
          r.x * size.width,
          r.y * size.height,
          r.w * size.width,
          r.h * size.height,
        );
        if (isCoverLayer) {
          _drawCoverPill(canvas, rect, r, 1.0);
        } else {
          steadyPaint.color = r.color;
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(r.radius)),
            steadyPaint,
          );
        }
      }
    }

    // 2. Leaving highlights: gentle dissolve (revealing covered verse cleanly when isCoverLayer!)
    if (leavingRects.isNotEmpty && t < 0.999) {
      final fadeOut = math.pow(1.0 - t, 1.4).toDouble();
      final dyFlow = (!isCoverLayer && enteringRects.isNotEmpty)
          ? ((_avgY(enteringRects) - _avgY(leavingRects)).clamp(-0.18, 0.18)) *
              size.height *
              0.16 *
              t
          : 0.0;
      final paint = Paint()..style = PaintingStyle.fill;
      for (final r in leavingRects) {
        final rect = Rect.fromLTWH(
          r.x * size.width,
          r.y * size.height + dyFlow,
          r.w * size.width,
          r.h * size.height,
        );
        if (isCoverLayer) {
          _drawCoverPill(canvas, rect, r, fadeOut);
        } else {
          final alpha = (r.color.a * fadeOut).clamp(0.0, 1.0);
          if (alpha <= 0.005) continue;
          paint.color = r.color.withValues(alpha: alpha);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(r.radius)),
            paint,
          );
        }
      }
    }

    // 3. Entering highlights: smooth line-by-line RTL/LTR calligraphic sweep + soft glow
    if (enteringRects.isNotEmpty && t > 0.001) {
      final count = enteringRects.length;
      final paint = Paint()..style = PaintingStyle.fill;
      final glowPaint = Paint()
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);

      for (var i = 0; i < count; i++) {
        final r = enteringRects[i];
        final startAt = count <= 1 ? 0.0 : (i / (count - 1)) * 0.28;
        final localT = ((t - startAt) / (1.0 - startAt)).clamp(0.0, 1.0);
        final eased = Curves.easeOutCubic.transform(localT);
        if (eased <= 0.005) continue;

        final fullX = r.x * size.width;
        final fullY = r.y * size.height;
        final fullW = r.w * size.width;
        final fullH = r.h * size.height;

        if (isCoverLayer) {
          final rect = Rect.fromLTWH(fullX, fullY, fullW, fullH);
          _drawCoverPill(canvas, rect, r, eased);
          continue;
        }

        final sweepFrac = 0.24 + 0.76 * eased;
        final curW = fullW * sweepFrac;
        final curX = rtl ? (fullX + fullW - curW) : fullX;
        final rect = Rect.fromLTWH(curX, fullY, curW, fullH);
        final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r.radius));

        final bloomAlpha =
            (r.color.a * 0.42 * math.sin(eased * math.pi)).clamp(0.0, 0.35);
        if (bloomAlpha > 0.01) {
          glowPaint.color = r.color.withValues(alpha: bloomAlpha);
          canvas.drawRRect(rrect.inflate(2.5), glowPaint);
        }

        paint.color =
            r.color.withValues(alpha: (r.color.a * eased).clamp(0.0, 1.0));
        canvas.drawRRect(rrect, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedImageHighlightsPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.rtl != rtl ||
        oldDelegate.isCoverLayer != isCoverLayer ||
        !_imageHighlightListsEqual(oldDelegate.steadyRects, steadyRects) ||
        !_imageHighlightListsEqual(oldDelegate.leavingRects, leavingRects) ||
        !_imageHighlightListsEqual(oldDelegate.enteringRects, enteringRects);
  }
}

/// Smooth spring/cubic entrance motion for floating popups, bars, dialogs & cascaded chips.
class _QudsEntranceMotion extends StatefulWidget {
  const _QudsEntranceMotion({
    super.key,
    required this.kind,
    required this.child,
    this.delayMs = 0,
    this.durationMs = 240,
  });

  final String kind;
  final Widget child;
  final int delayMs;
  final int durationMs;

  @override
  State<_QudsEntranceMotion> createState() => _QudsEntranceMotionState();
}

class _QudsEntranceMotionState extends State<_QudsEntranceMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.durationMs),
    );
    if (widget.delayMs > 0) {
      _delayTimer = Timer(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _ctrl.forward();
      });
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (ctx, child) {
        final raw = _ctrl.value.clamp(0.0, 1.0);
        final fade = Curves.easeOut.transform((raw * 1.35).clamp(0.0, 1.0));
        switch (widget.kind) {
          case 'pop':
            final scale = 0.86 + 0.14 * Curves.easeOutBack.transform(raw);
            final dy = (1.0 - Curves.easeOutCubic.transform(raw)) * 12.0;
            return Opacity(
              opacity: fade,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(scale: scale, child: child),
              ),
            );
          case 'slideUp':
            final dy = (1.0 - Curves.easeOutCubic.transform(raw)) * 26.0;
            return Opacity(
              opacity: fade,
              child: Transform.translate(offset: Offset(0, dy), child: child),
            );
          case 'slideDown':
            final dy = -(1.0 - Curves.easeOutCubic.transform(raw)) * 22.0;
            return Opacity(
              opacity: fade,
              child: Transform.translate(offset: Offset(0, dy), child: child),
            );
          default:
            return Opacity(opacity: fade, child: child);
        }
      },
    );
  }
}

/// Delicate tactile spring-scale tap feedback for interactive `ui.box` buttons.
class _QudsBouncyTap extends StatefulWidget {
  const _QudsBouncyTap({
    super.key,
    required this.child,
    required this.onTap,
    this.isCircle = false,
    this.radius = 0,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool isCircle;
  final double radius;

  @override
  State<_QudsBouncyTap> createState() => _QudsBouncyTapState();
}

class _QudsBouncyTapState extends State<_QudsBouncyTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: widget.isCircle ? const CircleBorder() : null,
          borderRadius: !widget.isCircle && widget.radius > 0
              ? BorderRadius.circular(widget.radius)
              : null,
          onHighlightChanged: (v) {
            if (_pressed != v && mounted) {
              setState(() => _pressed = v);
            }
          },
          onTap: widget.onTap,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Real-paper geometric fold calculation (Apple Books / Play Books style):
/// Given page bounds `(W, H)`, edge anchor `A`, and pulled finger point `P`,
/// computes the perpendicular-bisector fold crease line `(M, N)`, clips the
/// page rectangle into `frontPoly` and `underPoly`, reflects `underPoly` across
/// the fold line to form `curledBackPoly`, and builds the exact `Matrix4`
/// reflection for realistic reverse-side calligraphy bleed-through.
class _PaperCurlGeometry {
  _PaperCurlGeometry._({
    required this.mid,
    required this.normal,
    required this.foldA,
    required this.foldB,
    required this.frontPoly,
    required this.underPoly,
    required this.backPoly,
    required this.reflectMatrix,
    required this.turnFraction,
  });

  final Offset mid;
  final Offset
      normal; // unit vector pointing from under-side (anchor) toward front-side (spine)
  final Offset foldA;
  final Offset foldB;
  final List<Offset> frontPoly;
  final List<Offset> underPoly;
  final List<Offset> backPoly;
  final Matrix4 reflectMatrix;
  final double turnFraction;

  static _PaperCurlGeometry? compute({
    required double w,
    required double h,
    required bool rtl,
    required double progress, // 0.0 (flat) -> 1.0 (completely turned)
    required double anchorFracY, // 0.0..1.0 where user grabbed vertically
    required double
        dragOffsetY, // vertical finger offset in px relative to grab
  }) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0.002 || w <= 1 || h <= 1) return null;

    // Anchor lies on the peeling edge (left edge x=0 for RTL, right edge x=w for LTR)
    final edgeX = rtl ? 0.0 : w;
    final ay = (anchorFracY.clamp(0.08, 0.92)) * h;
    final anchor = Offset(edgeX, ay);

    // Sweeping pull point P across 0..2*w moves the perpendicular-bisector fold
    // smoothly across the entire page width from 0 to w!
    final sweep = t * (w * 2.06);
    final px = rtl ? sweep : (w - sweep);

    // Subtle natural diagonal curl tilt when grabbing upper/lower area or dragging vertically,
    // gracefully straightening out as the page finishes turning across the spine (1 - t).
    final edgeBias = (0.5 - anchorFracY) * h * 0.28;
    final rawTilt = (dragOffsetY * 0.65 + edgeBias) * math.sin(t * math.pi);
    final clampedTilt = rawTilt.clamp(-h * 0.34, h * 0.34);
    final py = (ay + clampedTilt).clamp(h * 0.04, h * 0.96);
    final pull = Offset(px, py);

    final diff = pull - anchor;
    final dist = diff.distance;
    if (dist < 1.0) return null;

    final mid =
        Offset((anchor.dx + pull.dx) * 0.5, (anchor.dy + pull.dy) * 0.5);
    final nx = diff.dx / dist;
    final ny = diff.dy / dist;
    final normal = Offset(nx, ny);

    final rect = <Offset>[
      Offset.zero,
      Offset(w, 0),
      Offset(w, h),
      Offset(0, h),
    ];

    final frontPoly = _clipHalfPlane(rect, mid, normal, keepPositive: true);
    final underPoly = _clipHalfPlane(rect, mid, normal, keepPositive: false);

    // Exact 2D reflection matrix across fold line (Q - mid) · normal = 0
    final d = mid.dx * nx + mid.dy * ny;
    final reflectMatrix = Matrix4(
      1.0 - 2.0 * nx * nx,
      -2.0 * nx * ny,
      0.0,
      0.0,
      -2.0 * nx * ny,
      1.0 - 2.0 * ny * ny,
      0.0,
      0.0,
      0.0,
      0.0,
      1.0,
      0.0,
      2.0 * d * nx,
      2.0 * d * ny,
      0.0,
      1.0,
    );

    Offset reflectPt(Offset q) {
      final dot = (q.dx - mid.dx) * nx + (q.dy - mid.dy) * ny;
      return Offset(q.dx - 2.0 * dot * nx, q.dy - 2.0 * dot * ny);
    }

    final backPoly = <Offset>[for (final q in underPoly) reflectPt(q)];

    // Find the two intersection endpoints of the fold line with the page rectangle
    final tangent = Offset(-ny, nx);
    final foldA = mid - tangent * (w + h);
    final foldB = mid + tangent * (w + h);

    return _PaperCurlGeometry._(
      mid: mid,
      normal: normal,
      foldA: foldA,
      foldB: foldB,
      frontPoly: frontPoly,
      underPoly: underPoly,
      backPoly: backPoly,
      reflectMatrix: reflectMatrix,
      turnFraction: t,
    );
  }

  static List<Offset> _clipHalfPlane(
    List<Offset> poly,
    Offset mid,
    Offset normal, {
    required bool keepPositive,
  }) {
    if (poly.isEmpty) return const [];
    final out = <Offset>[];
    double signedDist(Offset p) =>
        (p.dx - mid.dx) * normal.dx + (p.dy - mid.dy) * normal.dy;

    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      final da = signedDist(a);
      final db = signedDist(b);
      final inA = keepPositive ? (da >= -1e-4) : (da <= 1e-4);
      final inB = keepPositive ? (db >= -1e-4) : (db <= 1e-4);

      if (inA && inB) {
        out.add(b);
      } else if (inA && !inB) {
        final denom = da - db;
        if (denom.abs() > 1e-6) {
          final frac = (da / denom).clamp(0.0, 1.0);
          out.add(
              Offset(a.dx + (b.dx - a.dx) * frac, a.dy + (b.dy - a.dy) * frac));
        }
      } else if (!inA && inB) {
        final denom = da - db;
        if (denom.abs() > 1e-6) {
          final frac = (da / denom).clamp(0.0, 1.0);
          out.add(
              Offset(a.dx + (b.dx - a.dx) * frac, a.dy + (b.dy - a.dy) * frac));
        }
        out.add(b);
      }
    }
    return out;
  }
}

class _PolygonClipper extends CustomClipper<Path> {
  const _PolygonClipper(this.points);

  final List<Offset> points;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (points.length < 3) return path;
    path.moveTo(points[0].dx, points[0].dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _PolygonClipper oldClipper) => true;
}

/// Paints soft ambient shadow cast by the curling paper leaf onto the page underneath.
class _UnderPageCurlShadowPainter extends CustomPainter {
  const _UnderPageCurlShadowPainter(this.geom);

  final _PaperCurlGeometry geom;

  @override
  void paint(Canvas canvas, Size size) {
    if (geom.underPoly.length < 3) return;
    final clipPath = Path()..moveTo(geom.underPoly[0].dx, geom.underPoly[0].dy);
    for (var i = 1; i < geom.underPoly.length; i++) {
      clipPath.lineTo(geom.underPoly[i].dx, geom.underPoly[i].dy);
    }
    clipPath.close();

    canvas.save();
    canvas.clipPath(clipPath);

    final shadowWidth =
        (54.0 * math.sin(geom.turnFraction * math.pi).clamp(0.25, 1.0));
    final alphaScale = (1.0 - geom.turnFraction * 0.65).clamp(0.15, 1.0);
    final p0 = geom.mid;
    final p1 = geom.mid - geom.normal * shadowWidth;

    // Align shader directly along the perpendicular to the fold line
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        p0,
        p1,
        [
          Colors.black.withValues(alpha: 0.34 * alphaScale),
          Colors.black.withValues(alpha: 0.14 * alphaScale),
          Colors.black.withValues(alpha: 0.03 * alphaScale),
          Colors.transparent,
        ],
        const [0.0, 0.32, 0.68, 1.0],
      );
    canvas.drawPath(clipPath, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _UnderPageCurlShadowPainter oldDelegate) => true;
}

/// Paints the soft drop shadow cast by the lifted curled-back paper leaf onto
/// the flat portion of the current page beneath it.
class _CurledLeafDropShadowPainter extends CustomPainter {
  const _CurledLeafDropShadowPainter(this.geom);

  final _PaperCurlGeometry geom;

  @override
  void paint(Canvas canvas, Size size) {
    if (geom.backPoly.length < 3 || geom.frontPoly.length < 3) return;
    final backPath = Path()..moveTo(geom.backPoly[0].dx, geom.backPoly[0].dy);
    for (var i = 1; i < geom.backPoly.length; i++) {
      backPath.lineTo(geom.backPoly[i].dx, geom.backPoly[i].dy);
    }
    backPath.close();

    final intensity = math.sin(geom.turnFraction * math.pi).clamp(0.18, 1.0);
    canvas.save();
    canvas.drawShadow(
      backPath,
      Colors.black.withValues(alpha: 0.42 * intensity),
      18.0 * intensity,
      false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CurledLeafDropShadowPainter oldDelegate) =>
      true;
}

/// Paints realistic cylindrical curved-paper specular sheen & fold crease
/// lighting across the curled-over back face of the paper.
class _CurledBackLightingPainter extends CustomPainter {
  const _CurledBackLightingPainter(this.geom, this.isDark);

  final _PaperCurlGeometry geom;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (geom.backPoly.length < 3) return;
    // Measure max extent of backPoly perpendicular to the fold line
    var maxExtent = 12.0;
    for (final p in geom.backPoly) {
      final d = (p.dx - geom.mid.dx) * geom.normal.dx +
          (p.dy - geom.mid.dy) * geom.normal.dy;
      if (d > maxExtent) maxExtent = d;
    }

    final p0 = geom.mid;
    final p1 = geom.mid + geom.normal * maxExtent;
    final crestHighlight = isDark ? 0.18 : 0.56;
    final creaseDark = isDark ? 0.34 : 0.17;

    final paint = Paint()
      ..shader = ui.Gradient.linear(
        p0,
        p1,
        [
          Colors.black.withValues(alpha: creaseDark),
          Colors.white.withValues(alpha: crestHighlight),
          Colors.white.withValues(alpha: crestHighlight * 0.38),
          Colors.transparent,
          Colors.black.withValues(alpha: isDark ? 0.20 : 0.10),
        ],
        const [0.0, 0.13, 0.30, 0.68, 1.0],
      );

    final path = Path()..moveTo(geom.backPoly[0].dx, geom.backPoly[0].dy);
    for (var i = 1; i < geom.backPoly.length; i++) {
      path.lineTo(geom.backPoly[i].dx, geom.backPoly[i].dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CurledBackLightingPainter oldDelegate) => true;
}

/// Interactive Real-Paper Book Page-Curl Widget supporting RTL & LTR reading,
/// 2D corner/edge finger peeling, reflected translucent paper back with faint
/// calligraphy bleed-through, cylindrical specular paper shading, dynamic cast
/// shadows, and silky programmatic page curls.
class _QudsBookPagerWidget extends StatefulWidget {
  const _QudsBookPagerWidget({
    super.key,
    required this.pageKey,
    required this.rtl,
    required this.canNext,
    required this.canPrev,
    required this.child,
    this.nextChild,
    this.prevChild,
    this.bg,
    this.spineColor,
    this.onNext,
    this.onPrev,
  });

  final String pageKey;
  final bool rtl;
  final bool canNext;
  final bool canPrev;
  final Widget child;
  final Widget? nextChild;
  final Widget? prevChild;
  final Color? bg;
  final Color? spineColor;
  final VoidCallback? onNext;
  final VoidCallback? onPrev;

  @override
  State<_QudsBookPagerWidget> createState() => _QudsBookPagerState();
}

class _QudsBookPagerState extends State<_QudsBookPagerWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _dir = 0; // +1 = turning to next page, -1 = turning to prev page
  bool _isDragging = false;
  bool _isProgrammatic = false;
  bool _committingTurn = false;
  double _anchorFracY = 0.72;
  double _dragStartY = 0.0;
  double _dragOffsetY = 0.0;
  String? _awaitingFromKey;
  Widget? _outgoingChild;
  Timer? _handoffResetTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant _QudsBookPagerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pageKey != oldWidget.pageKey) {
      _handoffResetTimer?.cancel();
      if (_awaitingFromKey == oldWidget.pageKey) {
        _awaitingFromKey = null;
        _committingTurn = false;
        _isProgrammatic = false;
        _outgoingChild = null;
        _dir = 0;
        _dragOffsetY = 0.0;
        _ctrl.value = 0.0;
        return;
      }
      // Programmatic page turn (Index / Search / Auto-Flip): real lower-corner paper curl!
      final oldNum = int.tryParse(oldWidget.pageKey);
      final newNum = int.tryParse(widget.pageKey);
      final turnDir =
          (oldNum != null && newNum != null) ? (newNum >= oldNum ? 1 : -1) : 1;
      _outgoingChild = oldWidget.child;
      _dir = turnDir;
      _anchorFracY = 0.76;
      _dragOffsetY = -28.0;
      _isDragging = false;
      _committingTurn = false;
      _isProgrammatic = true;
      _ctrl.value = 0.0;
      _ctrl
          .animateTo(
        1.0,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      )
          .whenComplete(() {
        if (!mounted) return;
        setState(() {
          _isProgrammatic = false;
          _outgoingChild = null;
          _dir = 0;
          _dragOffsetY = 0.0;
          _ctrl.value = 0.0;
        });
      });
    }
  }

  @override
  void dispose() {
    _handoffResetTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails details, double height) {
    if (_committingTurn) return;
    _handoffResetTimer?.cancel();
    _ctrl.stop();
    _isProgrammatic = false;
    _outgoingChild = null;
    _isDragging = true;
    _dragStartY = details.localPosition.dy;
    _dragOffsetY = 0.0;
    final fracY = height > 0 ? (details.localPosition.dy / height) : 0.7;
    if (fracY < 0.28) {
      _anchorFracY = 0.14; // Top corner peel
    } else if (fracY > 0.72) {
      _anchorFracY = 0.86; // Bottom corner peel
    } else {
      _anchorFracY = fracY.clamp(0.25, 0.75); // Natural mid-edge peel
    }
  }

  void _onDragUpdate(DragUpdateDetails details, double width) {
    if (!_isDragging || _committingTurn || width <= 0) return;
    final dx = details.delta.dx;
    if (dx == 0 && details.delta.dy == 0) return;

    final signedDelta = widget.rtl ? dx : -dx;
    if (_dir == 0) {
      if (signedDelta > 0 && widget.canNext) {
        _dir = 1;
      } else if (signedDelta < 0 && widget.canPrev) {
        _dir = -1;
      } else {
        return;
      }
    }

    _dragOffsetY = details.localPosition.dy - _dragStartY;
    final step = (_dir == 1 ? signedDelta : -signedDelta) / (width * 0.88);
    final nextVal = (_ctrl.value + step).clamp(0.0, 1.0);
    setState(() {
      _ctrl.value = nextVal;
      if (nextVal <= 0.001) {
        _dir = 0;
      }
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging || _committingTurn) return;
    _isDragging = false;
    if (_dir == 0) return;

    final vx = details.velocity.pixelsPerSecond.dx;
    final signedV = widget.rtl ? vx : -vx;
    final velocityCommit =
        (_dir == 1 && signedV > 240) || (_dir == -1 && signedV < -240);
    final distanceCommit = _ctrl.value > 0.18;

    if (distanceCommit || velocityCommit) {
      final chosenDir = _dir;
      final fromKey = widget.pageKey;
      _committingTurn = true;
      _ctrl
          .animateTo(
        1.0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      )
          .whenComplete(() {
        if (!mounted) return;
        _awaitingFromKey = fromKey;
        if (chosenDir == 1) {
          widget.onNext?.call();
        } else {
          widget.onPrev?.call();
        }
        _handoffResetTimer?.cancel();
        _handoffResetTimer = Timer(const Duration(milliseconds: 650), () {
          if (!mounted) return;
          if (_awaitingFromKey == fromKey) {
            setState(() {
              _awaitingFromKey = null;
              _committingTurn = false;
              _dir = 0;
              _dragOffsetY = 0.0;
              _ctrl.value = 0.0;
            });
          }
        });
      });
    } else {
      _ctrl
          .animateTo(
        0.0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      )
          .whenComplete(() {
        if (!mounted) return;
        setState(() {
          _dir = 0;
          _dragOffsetY = 0.0;
        });
      });
    }
  }

  void _onDragCancel() {
    if (!_isDragging || _committingTurn) return;
    _isDragging = false;
    _ctrl
        .animateTo(
      0.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    )
        .whenComplete(() {
      if (!mounted) return;
      setState(() {
        _dir = 0;
        _dragOffsetY = 0.0;
      });
    });
  }

  Widget _buildPaperCurlScene({
    required double w,
    required double h,
    required Widget frontPage,
    required Widget underPage,
    required double curlProgress,
  }) {
    final geom = _PaperCurlGeometry.compute(
      w: w,
      h: h,
      rtl: widget.rtl,
      progress: curlProgress,
      anchorFracY: _anchorFracY,
      dragOffsetY: _dragOffsetY,
    );
    if (geom == null) return frontPage;

    final paperBg = widget.bg ?? const Color(0xFFFBF6E8);
    final isDark = paperBg.computeLuminance() < 0.35;
    final backPaperTint = isDark
        ? Color.lerp(paperBg, const Color(0xFF1F2E4D), 0.35)!
        : Color.lerp(paperBg, const Color(0xFFFFFDF7), 0.38)!;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Underneath page revealed cleanly behind the fold line
        underPage,

        // 2. Soft curved shadow cast onto the revealed underneath page
        IgnorePointer(
          child: CustomPaint(painter: _UnderPageCurlShadowPainter(geom)),
        ),

        // 3. Remaining flat portion of the current page on the spine side
        if (geom.frontPoly.length >= 3)
          ClipPath(
            clipper: _PolygonClipper(geom.frontPoly),
            child: frontPage,
          ),

        // 4. Drop shadow cast by the lifted curled paper leaf onto the flat front page
        IgnorePointer(
          child: CustomPaint(painter: _CurledLeafDropShadowPainter(geom)),
        ),

        // 5. Curled-over back face of the real paper sheet with faint mirrored bleed-through & cylindrical lighting!
        if (geom.backPoly.length >= 3)
          ClipPath(
            clipper: _PolygonClipper(geom.backPoly),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: backPaperTint),
                IgnorePointer(
                  child: Opacity(
                    opacity: isDark ? 0.11 : 0.13,
                    child: Transform(
                      transform: geom.reflectMatrix,
                      child: frontPage,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: _CurledBackLightingPainter(geom, isDark),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSpineCrease(bool rtl) {
    final spineCol = widget.spineColor ?? Colors.black;
    return Positioned(
      top: 0,
      bottom: 0,
      right: rtl ? 0 : null,
      left: rtl ? null : 0,
      width: 14,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
              end: rtl ? Alignment.centerLeft : Alignment.centerRight,
              colors: [
                spineCol.withValues(alpha: 0.16),
                spineCol.withValues(alpha: 0.05),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _ctrl.value;
    final activeTurn = _dir != 0 && (t > 0.002 || _committingTurn);
    final paperFallback =
        ColoredBox(color: widget.bg ?? const Color(0xFFFBF6E8));

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth > 0 ? constraints.maxWidth : 360.0;
        final h = constraints.maxHeight > 0 ? constraints.maxHeight : 720.0;

        Widget content;
        if (!activeTurn) {
          content = Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              _buildSpineCrease(widget.rtl),
            ],
          );
        } else if (_isProgrammatic && _outgoingChild != null) {
          if (_dir == 1) {
            content = Stack(
              fit: StackFit.expand,
              children: [
                _buildPaperCurlScene(
                  w: w,
                  h: h,
                  frontPage: _outgoingChild!,
                  underPage: widget.child,
                  curlProgress: t,
                ),
                _buildSpineCrease(widget.rtl),
              ],
            );
          } else {
            content = Stack(
              fit: StackFit.expand,
              children: [
                _buildPaperCurlScene(
                  w: w,
                  h: h,
                  frontPage: widget.child,
                  underPage: _outgoingChild!,
                  curlProgress: 1.0 - t,
                ),
                _buildSpineCrease(widget.rtl),
              ],
            );
          }
        } else if (_dir == 1) {
          // Forward swipe: current page peels up to reveal nextChild underneath!
          content = Stack(
            fit: StackFit.expand,
            children: [
              _buildPaperCurlScene(
                w: w,
                h: h,
                frontPage: widget.child,
                underPage: widget.nextChild ?? paperFallback,
                curlProgress: t,
              ),
              _buildSpineCrease(widget.rtl),
            ],
          );
        } else {
          // Backward swipe: prevChild uncurls back over current page!
          content = Stack(
            fit: StackFit.expand,
            children: [
              _buildPaperCurlScene(
                w: w,
                h: h,
                frontPage: widget.prevChild ?? paperFallback,
                underPage: widget.child,
                curlProgress: 1.0 - t,
              ),
              _buildSpineCrease(widget.rtl),
            ],
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (d) => _onDragStart(d, h),
          onHorizontalDragUpdate: (d) => _onDragUpdate(d, w),
          onHorizontalDragEnd: _onDragEnd,
          onHorizontalDragCancel: _onDragCancel,
          child: ClipRect(child: content),
        );
      },
    );
  }
}

/// General-purpose ISO/IEC 18004 QR code painter for `ui.qrCode(...)`.
class _QudsQrPainter extends CustomPainter {
  _QudsQrPainter({
    required this.data,
    required this.fg,
    required this.bg,
    required this.ecc,
  });

  final String data;
  final Color fg;
  final Color bg;
  final int ecc;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = bg;
    canvas.drawRect(Offset.zero & size, bgPaint);

    late final QrImage img;
    try {
      final code = QrCode.fromData(data: data, errorCorrectLevel: ecc);
      img = QrImage(code);
    } catch (_) {
      return;
    }

    final count = img.moduleCount;
    if (count <= 0) return;
    final cell = math.min(size.width, size.height) / count;
    final offX = (size.width - cell * count) / 2.0;
    final offY = (size.height - cell * count) / 2.0;
    final fgPaint = Paint()
      ..color = fg
      ..isAntiAlias = false;

    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (img.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(
              offX + c * cell,
              offY + r * cell,
              cell + 0.35,
              cell + 0.35,
            ),
            fgPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QudsQrPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.fg != fg ||
      oldDelegate.bg != bg ||
      oldDelegate.ecc != ecc;
}

/// General-purpose interactive horizontal strip supporting smooth drag-to-reorder
/// (`onReorder(oldIndex, newIndex)`) and optional drag-up/flick-up (`onFlickUp(index)`).
class _QudsReorderableRowWidget extends StatefulWidget {
  const _QudsReorderableRowWidget({
    super.key,
    required this.children,
    required this.gap,
    required this.itemWidth,
    required this.height,
    required this.fitWidth,
    required this.padding,
    required this.flickThreshold,
    required this.flickLabel,
    this.onReorder,
    this.onFlickUp,
  });

  final List<Widget> children;
  final double gap;
  final double itemWidth;
  final double height;
  final bool fitWidth;
  final double padding;
  final double flickThreshold;
  final String flickLabel;
  final void Function(int oldIndex, int newIndex)? onReorder;
  final void Function(int index)? onFlickUp;

  @override
  State<_QudsReorderableRowWidget> createState() =>
      _QudsReorderableRowWidgetState();
}

class _QudsReorderableRowWidgetState extends State<_QudsReorderableRowWidget> {
  int? _dragIdx;
  int? _hoverIdx;
  String _dragMode = 'none'; // none | reorder | flick
  double _dragDx = 0.0;
  double _dragDy = 0.0;
  double _lastStep = 28.0;
  double _lastStartX = 4.0;

  @override
  void didUpdateWidget(covariant _QudsReorderableRowWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragIdx != null && _dragIdx! >= widget.children.length) {
      _resetDrag();
    }
  }

  void _resetDrag() {
    _dragIdx = null;
    _hoverIdx = null;
    _dragMode = 'none';
    _dragDx = 0.0;
    _dragDy = 0.0;
  }

  int _hitIndex(double localX, int n) {
    if (n <= 1) return 0;
    // Later indices overlap earlier indices from left to right, so check top-most (n-1 down to 0)
    for (var i = n - 1; i >= 0; i--) {
      final left = _lastStartX + i * _lastStep;
      if (localX >= left && localX <= left + widget.itemWidth) {
        return i;
      }
    }
    if (localX < _lastStartX) return 0;
    return n - 1;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.children.length;
    if (n == 0) {
      return SizedBox(height: widget.height);
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : (n * (widget.itemWidth + widget.gap) + widget.padding * 2);
            final innerW = math.max(widget.itemWidth, maxW - widget.padding * 2);
            final natStep = (widget.itemWidth + widget.gap).clamp(14.0, 200.0);
            var step = natStep;
            var needsScroll = false;

            if (widget.fitWidth && n > 1) {
              final fitStep = (innerW - widget.itemWidth) / (n - 1);
              if (fitStep >= 14.0) {
                step = math.min(natStep, fitStep);
              } else {
                step = 14.0;
                needsScroll = true;
              }
            } else if (n > 1) {
              final totalNat = widget.itemWidth + (n - 1) * natStep;
              needsScroll = totalNat > innerW;
            }

            final contentW =
                n == 1 ? widget.itemWidth : (widget.itemWidth + (n - 1) * step);
            final startX = needsScroll
                ? widget.padding
                : math.max(widget.padding, (maxW - contentW) / 2.0);
            final canvasW =
                needsScroll ? (contentW + widget.padding * 2) : maxW;

            _lastStep = step;
            _lastStartX = startX;

            Widget buildItemTile(int i, bool isDragged) {
              var visualSlot = i;
              if (_dragIdx != null &&
                  _hoverIdx != null &&
                  _dragMode == 'reorder' &&
                  !isDragged) {
                final from = _dragIdx!;
                final to = _hoverIdx!;
                if (from < to && i > from && i <= to) {
                  visualSlot = i - 1;
                } else if (from > to && i >= to && i < from) {
                  visualSlot = i + 1;
                }
              }

              final baseLeft = startX + visualSlot * step;
              final left = isDragged && _dragMode == 'reorder'
                  ? (baseLeft + _dragDx)
                      .clamp(0.0, math.max(0.0, canvasW - widget.itemWidth))
                      .toDouble()
                  : baseLeft;
              final top = isDragged
                  ? (_dragMode == 'flick'
                      ? _dragDy.clamp(-120.0, 10.0).toDouble()
                      : -12.0)
                  : 8.0;

              final flickReady = isDragged &&
                  _dragMode == 'flick' &&
                  (-_dragDy) >= widget.flickThreshold;

              final childBody = SizedBox(
                width: widget.itemWidth,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    Transform.scale(
                      scale: isDragged ? 1.09 : 1.0,
                      child: widget.children[i],
                    ),
                    if (flickReady && widget.flickLabel.isNotEmpty)
                      Positioned(
                        top: -28,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAB308),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x88000000),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Text(
                            widget.flickLabel,
                            style: const TextStyle(
                              fontSize: 9.8,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1C1303),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );

              return AnimatedPositioned(
                key: ValueKey('rr_item_$i'),
                duration: isDragged
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                left: left,
                top: top,
                child: childBody,
              );
            }

            final stackChildren = <Widget>[];
            for (var i = 0; i < n; i++) {
              if (_dragIdx != i) {
                stackChildren.add(buildItemTile(i, false));
              }
            }
            if (_dragIdx != null && _dragIdx! >= 0 && _dragIdx! < n) {
              stackChildren.add(buildItemTile(_dragIdx!, true));
            }

            final strip = GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (details) {
                if (widget.onReorder == null && widget.onFlickUp == null) {
                  return;
                }
                final hit = _hitIndex(details.localPosition.dx, n);
                setState(() {
                  _dragIdx = hit;
                  _hoverIdx = hit;
                  _dragMode = 'none';
                  _dragDx = 0.0;
                  _dragDy = 0.0;
                });
              },
              onPanUpdate: (details) {
                final cur = _dragIdx;
                if (cur == null) return;
                final nextDx = _dragDx + details.delta.dx;
                final nextDy = _dragDy + details.delta.dy;
                var mode = _dragMode;
                if (mode == 'none') {
                  if (widget.onFlickUp != null &&
                      nextDy < -12.0 &&
                      nextDy.abs() > nextDx.abs() * 1.15) {
                    mode = 'flick';
                  } else if (widget.onReorder != null && nextDx.abs() > 6.0) {
                    mode = 'reorder';
                  }
                }
                var hover = _hoverIdx ?? cur;
                if (mode == 'reorder' && n > 1) {
                  final movedSlots = (nextDx / _lastStep).round();
                  hover = (cur + movedSlots).clamp(0, n - 1);
                }
                setState(() {
                  _dragDx = nextDx;
                  _dragDy = nextDy;
                  _dragMode = mode;
                  _hoverIdx = hover;
                });
              },
              onPanEnd: (_) {
                final cur = _dragIdx;
                if (cur == null) return;
                final mode = _dragMode;
                final dy = _dragDy;
                final to = _hoverIdx ?? cur;
                setState(_resetDrag);
                if (mode == 'flick' &&
                    (-dy) >= widget.flickThreshold &&
                    widget.onFlickUp != null) {
                  widget.onFlickUp!(cur);
                } else if (mode == 'reorder' &&
                    to != cur &&
                    widget.onReorder != null) {
                  widget.onReorder!(cur, to);
                }
              },
              onPanCancel: () {
                if (_dragIdx != null) setState(_resetDrag);
              },
              child: SizedBox(
                width: canvasW,
                height: widget.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: stackChildren,
                ),
              ),
            );

            if (needsScroll) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: strip,
              );
            }
            return strip;
          },
        ),
      ),
    );
  }
}

