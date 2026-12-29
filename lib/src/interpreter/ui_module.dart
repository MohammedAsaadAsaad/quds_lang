/// **Quds Declarative UI Module (`quds:ui`)** — 100% Pure Dart.
///
/// Lets `.quds` CodePush / OTA screens and dynamic plugins build native
/// Flutter (or web) UI trees using clean, concise Quds syntax with zero JSON
/// boilerplate:
///
/// ```quds
/// use quds:ui as ui
///
/// render(state: Map) -> Map:
///   count = state["count"] ?? 0
///   return ui.page(
///     title: "My Shop",
///     body: ui.column(
///       padding: 16,
///       gap: 12,
///       children: [
///         ui.banner(title: "Flash Sale — 20% OFF", tone: "accent"),
///         ui.card(
///           title: "Annual Plan",
///           subtitle: "Qty: {count}",
///           trailing: ui.button(label: "+1", primary: true, onTap: "inc"),
///         ),
///       ],
///     ),
///   )
/// ```
library;

import 'dart:convert';

import '../ast.dart';
import 'host_bridge.dart';
import 'model3d_loader.dart';
import 'shader_module.dart';
import 'values.dart';
import 'workspace.dart';

class _QudsUiComponentDef {
  const _QudsUiComponentDef({
    required this.name,
    required this.renderer,
    this.defaults = const {},
    this.description = '',
    this.fallback,
  });

  final String name;
  final Object renderer;
  final Map<String, Object?> defaults;
  final String description;
  final Object? fallback;
}

/// Builds the built-in `quds:ui` host module returning structured,
/// JSON-serializable UI node maps consumed by `quds_codepush_flutter`
/// (`QudsSduiRenderer`) or any custom UI host renderer.
QudsHostModule buildQudsUiModule({
  QudsWorkspace? Function()? getWorkspace,
}) {
  final b = QudsHostModuleBuilder('quds:ui');
  final customRegistry = <String, _QudsUiComponentDef>{};
  var widgetRenderDepth = 0;
  const maxWidgetRenderDepth = 32;

  String? readWorkspaceText(String rawPath) {
    final ws = getWorkspace?.call();
    if (ws == null) return null;
    final clean = rawPath.trim().replaceFirst(RegExp(r'^\./'), '');
    final text = ws.readFile(clean);
    if (text != null) return text;
    final bytes = ws.readAssetBytes(clean);
    if (bytes != null && bytes.isNotEmpty) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    return null;
  }

  (String?, String?) resolveObjAndMtl(
    Object? rawPath,
    Object? rawObj,
    Object? rawMtl,
  ) {
    var objSrc = rawObj is String && rawObj.trim().isNotEmpty ? rawObj : null;
    var mtlSrc = rawMtl is String && rawMtl.trim().isNotEmpty ? rawMtl : null;
    final pathStr = rawPath is String ? rawPath.trim() : '';
    if (objSrc == null && pathStr.isNotEmpty) {
      objSrc = readWorkspaceText(pathStr);
    }
    if (objSrc != null && mtlSrc == null) {
      final mtlFiles = extractObjMtlFiles(objSrc);
      if (mtlFiles.isNotEmpty) {
        final slash = pathStr.lastIndexOf('/');
        final dirPrefix = slash >= 0 ? pathStr.substring(0, slash + 1) : '';
        final buf = StringBuffer();
        for (final mf in mtlFiles) {
          final loaded =
              readWorkspaceText('$dirPrefix$mf') ?? readWorkspaceText(mf);
          if (loaded != null && loaded.isNotEmpty) {
            buf.writeln(loaded);
          }
        }
        if (buf.isNotEmpty) mtlSrc = buf.toString();
      }
    }
    return (objSrc, mtlSrc);
  }

  Map<Object?, Object?> node(
    String type,
    Map<String, Object?> props,
  ) {
    final out = <Object?, Object?>{'type': type};
    props.forEach((k, v) {
      if (v != null) out[k] = v;
    });
    return out;
  }

  Object? firstPos(List<Object?> pos) => pos.isNotEmpty ? pos[0] : null;

  // --- Pages & Scaffolds ---
  Map<Object?, Object?> buildPage(
    List<Object?> pos,
    Map<String, Object?> named,
  ) =>
      node('page', {
        'title': named['title'] ?? firstPos(pos),
        'subtitle': named['subtitle'],
        'body': named['body'] ?? (pos.length > 1 ? pos[1] : null),
        'fab': named['fab'],
        'actions': named['actions'],
        'bottomBar': named['bottomBar'],
        'dialog': named['dialog'],
        'bg': named['bg'],
        'theme': named['theme'],
        'accentColor': named['accentColor'],
        'rtl': named['rtl'],
        'scroll': named['scroll'],
        'canPop': named['canPop'],
        'onBack': named['onBack'] ?? named['onPop'] ?? named['onPopInvoked'],
        'backPayload': named['backPayload'],
      });

  b.function(
    'page',
    (pos, named, _) => buildPage(pos, named),
    documentation:
        'Creates a top-level screen scaffold with optional title, body, actions, FAB, bottomBar, modal dialog, and PopScope back navigation (canPop, onBack).',
  );
  b.function(
    'scaffold',
    (pos, named, _) => buildPage(pos, named),
    documentation: 'Alias for ui.page(...).',
  );
  b.function(
    'popScope',
    (pos, named, _) => node('popScope', {
      'child': named['child'] ?? firstPos(pos),
      'canPop': named['canPop'],
      'onBack': named['onBack'] ?? named['onPop'] ?? named['onPopInvoked'],
      'payload': named['payload'] ?? named['backPayload'],
    }),
    documentation:
        'Intercepts system back gestures / Navigator.maybePop() so a Quds package can handle internal back navigation before exiting.',
  );

  // --- Layout Containers ---
  b.function(
    'column',
    (pos, named, _) => node('column', {
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
      'gap': named['gap'] ?? 0,
      'padding': named['padding'],
      'align': named['align'],
      'crossAlign': named['crossAlign'],
      'mainSize': named['mainSize'],
      'scroll': named['scroll'],
    }),
    documentation:
        'Vertical layout container with optional gap, padding, and alignment.',
  );

  b.function(
    'row',
    (pos, named, _) => node('row', {
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
      'gap': named['gap'] ?? 0,
      'padding': named['padding'],
      'align': named['align'] ?? named['mainAlign'],
      'crossAlign': named['crossAlign'],
      'mainSize': named['mainSize'],
      'wrap': named['wrap'],
    }),
    documentation:
        'Horizontal layout container with optional gap, wrap, and alignment.',
  );

  b.function(
    'stack',
    (pos, named, _) => node('stack', {
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
      'fit': named['fit'],
      'align': named['align'],
    }),
    documentation: 'Overlays multiple widgets on top of each other.',
  );

  b.function(
    'positioned',
    (pos, named, _) => node('positioned', {
      'top': named['top'],
      'bottom': named['bottom'],
      'left': named['left'],
      'right': named['right'],
      'alignX': named['alignX'],
      'alignY': named['alignY'],
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation:
        'Positions a child inside a ui.stack (absolute offsets or fractional alignX/alignY in -1..1).',
  );

  b.function(
    'safeArea',
    (pos, named, _) => node('safeArea', {
      'top': named['top'] ?? true,
      'bottom': named['bottom'] ?? true,
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Insets a child to avoid OS status bars and notches.',
  );

  b.function(
    'expanded',
    (pos, named, _) => node('expanded', {
      'flex': named['flex'] ?? 1,
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Expands a child inside a row or column.',
  );

  b.function(
    'flexible',
    (pos, named, _) => node('flexible', {
      'flex': named['flex'] ?? 1,
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation:
        'Allows a child to shrink gracefully inside a row or column.',
  );

  b.function(
    'ltr',
    (pos, named, _) => node('ltr', {
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation:
        'Forces Left-to-Right layout direction (e.g. directional game pads).',
  );

  Map<Object?, Object?> buildBox(
    List<Object?> pos,
    Map<String, Object?> named, {
    int? defaultDurationMs,
  }) =>
      node('box', {
        'key': named['key'],
        'child': named['child'] ?? firstPos(pos),
        'width': named['width'],
        'height': named['height'],
        'padding': named['padding'],
        'px': named['px'] ?? named['paddingX'],
        'py': named['py'] ?? named['paddingY'],
        'radius': named['radius'],
        'circle': named['circle'],
        'bg': named['bg'],
        'gradient': named['gradient'],
        'gradientDir': named['gradientDir'],
        'borderColor': named['borderColor'],
        'borderWidth': named['borderWidth'],
        'shadow': named['shadow'],
        'shadowColor': named['shadowColor'],
        'shadowBlur': named['shadowBlur'],
        'glass': named['glass'],
        'clip': named['clip'],
        'animate': named['animate'],
        'delayMs': named['delayMs'],
        'animateMs': named['animateMs'],
        'opacity': named['opacity'],
        'align': named['align'],
        'durationMs': named['durationMs'] ?? defaultDurationMs,
        'curve': named['curve'],
        'rotateDeg': named['rotateDeg'],
        'rotateDurationMs': named['rotateDurationMs'],
        'onTap': named['onTap'],
        'onPressStart': named['onPressStart'],
        'onPressEnd': named['onPressEnd'],
        'payload': named['payload'],
      });

  b.function(
    'box',
    (pos, named, _) => buildBox(pos, named),
    documentation:
        'Styled container with solid/gradient background, border, glow shadow, radius/circle, optional AnimatedContainer durationMs/curve, tap & hold-press actions.',
  );

  b.function(
    'animatedBox',
    (pos, named, _) => buildBox(pos, named, defaultDurationMs: 260),
    documentation:
        'Smoothly animated container (`AnimatedContainer` + `AnimatedOpacity`) transitioning size, color, border, radius, and opacity.',
  );

  b.function(
    'scrollRow',
    (pos, named, _) => node('scrollRow', {
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
      'gap': named['gap'] ?? 8,
      'height': named['height'],
      'padding': named['padding'],
    }),
    documentation: 'Horizontally scrollable row of items.',
  );

  b.function(
    'center',
    (pos, named, _) => node('center', {
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Centers a single child widget.',
  );

  b.function(
    'pad',
    (pos, named, _) => node('padding', {
      'padding': named['all'] ?? named['padding'] ?? 12,
      'horizontal': named['horizontal'],
      'vertical': named['vertical'],
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Adds padding around a child widget.',
  );

  b.function(
    'sizedBox',
    (pos, named, _) => node('sizedBox', {
      'width': named['width'] ?? (pos.isNotEmpty ? pos[0] : null),
      'height': named['height'] ?? (pos.length > 1 ? pos[1] : null),
      'child': named['child'],
    }),
    documentation: 'Fixed-size box or spacing gap.',
  );

  b.function(
    'spacer',
    (pos, named, _) => node('spacer', {
      'flex': named['flex'] ?? firstPos(pos) ?? 1,
    }),
    documentation: 'Flexible empty space inside a row or column.',
  );

  b.function(
    'divider',
    (pos, named, _) => node('divider', {
      'height': named['height'],
      'thickness': named['thickness'],
    }),
    documentation: 'Horizontal divider line.',
  );

  Map<Object?, Object?> buildListView(
    List<Object?> pos,
    Map<String, Object?> named,
  ) =>
      node('listView', {
        'key': named['key'],
        'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
        'gap': named['gap'] ?? 8,
        'padding': named['padding'],
        'scrollDirection': named['scrollDirection'] ?? named['direction'],
        'shrinkWrap': named['shrinkWrap'] ?? false,
        'reverse': named['reverse'] ?? false,
        'height': named['height'],
      });

  b.function(
    'list',
    (pos, named, _) => buildListView(pos, named),
    documentation: 'Scrollable vertical or horizontal ListView of children.',
  );

  b.function(
    'listView',
    (pos, named, _) => buildListView(pos, named),
    documentation:
        'Full scrollable ListView supporting gap, padding, scrollDirection (vertical|horizontal), shrinkWrap, and reverse.',
  );

  b.function(
    'grid',
    (pos, named, _) => node('grid', {
      'columns': named['columns'] ?? 2,
      'gap': named['gap'] ?? 12,
      'padding': named['padding'],
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
    }),
    documentation: 'Responsive multi-column grid layout.',
  );

  // --- Display Components ---
  b.function(
    'text',
    (pos, named, _) => node('text', {
      'text': '${named['text'] ?? firstPos(pos) ?? ''}',
      'size': named['size'],
      'bold': named['bold'],
      'weight': named['weight'],
      'color': named['color'],
      'tone': named['tone'],
      'align': named['align'],
      'maxLines': named['maxLines'],
      'shadowColor': named['shadowColor'],
      'shadowBlur': named['shadowBlur'],
      'tabular': named['tabular'],
      'fontFamily': named['fontFamily'],
      'height': named['height'] ?? named['lineHeight'],
    }),
    documentation:
        'Styled text element with optional fontFamily, line height, glow shadow & tabular digits.',
  );

  b.function(
    'icon',
    (pos, named, _) => node('icon', {
      'name': '${named['name'] ?? firstPos(pos) ?? 'star'}',
      'size': named['size'] ?? 20,
      'color': named['color'],
    }),
    documentation: 'Crisp vector icon.',
  );

  b.function(
    'bar',
    (pos, named, _) => node('bar', {
      'value': named['value'] ?? firstPos(pos) ?? 0.0,
      'label': named['label'],
      'color': named['color'],
      'bg': named['bg'],
      'height': named['height'] ?? 7,
      'labelColor': named['labelColor'],
    }),
    documentation: 'High-contrast glowing horizontal gauge bar.',
  );

  b.function(
    'circleProgress',
    (pos, named, _) => node('circleProgress', {
      'value': named['value'] ?? firstPos(pos) ?? 1.0,
      'size': named['size'] ?? 64,
      'stroke': named['stroke'] ?? 3.5,
      'color': named['color'],
      'bg': named['bg'],
      'child': named['child'],
    }),
    documentation: 'Circular progress ring wrapping an optional child.',
  );

  b.function(
    'heading',
    (pos, named, _) => node('heading', {
      'text': '${named['text'] ?? firstPos(pos) ?? ''}',
      'level': named['level'] ?? (pos.length > 1 ? pos[1] : 2),
      'align': named['align'],
    }),
    documentation: 'Section heading (level 1..3).',
  );

  b.function(
    'card',
    (pos, named, _) => node('card', {
      'title': named['title'] ?? firstPos(pos),
      'subtitle': named['subtitle'],
      'leading': named['leading'],
      'trailing': named['trailing'],
      'body': named['body'] ?? named['child'],
      'actions': named['actions'],
      'onTap': named['onTap'],
      'payload': named['payload'],
      'tone': named['tone'],
      'padding': named['padding'],
    }),
    documentation:
        'Elevated Material 3 card with optional title, subtitle, body, and actions.',
  );

  b.function(
    'banner',
    (pos, named, _) => node('banner', {
      'title': '${named['title'] ?? firstPos(pos) ?? ''}',
      'subtitle': named['subtitle'] ?? named['message'],
      'tone': named['tone'] ?? 'info',
      'icon': named['icon'],
      'actionLabel': named['actionLabel'],
      'onTap': named['onTap'],
      'payload': named['payload'],
    }),
    documentation:
        'Prominent status or promo banner (`info|success|warning|danger|accent`).',
  );

  b.function(
    'badge',
    (pos, named, _) => node('badge', {
      'label': '${named['label'] ?? firstPos(pos) ?? ''}',
      'tone': named['tone'] ?? 'accent',
    }),
    documentation: 'Compact colored pill badge.',
  );

  b.function(
    'chip',
    (pos, named, _) => node('chip', {
      'label': '${named['label'] ?? firstPos(pos) ?? ''}',
      'tone': named['tone'],
      'icon': named['icon'],
      'selected': named['selected'],
      'onTap': named['onTap'],
      'payload': named['payload'],
    }),
    documentation: 'Interactive Material 3 chip.',
  );

  b.function(
    'metric',
    (pos, named, _) => node('metric', {
      'label': '${named['label'] ?? firstPos(pos) ?? ''}',
      'value': '${named['value'] ?? (pos.length > 1 ? pos[1] : '')}',
      'delta': named['delta'],
      'tone': named['tone'],
    }),
    documentation:
        'Compact KPI metric card with label, value, and optional delta.',
  );

  b.function(
    'listTile',
    (pos, named, _) => node('listTile', {
      'title': '${named['title'] ?? firstPos(pos) ?? ''}',
      'subtitle': named['subtitle'],
      'icon': named['icon'],
      'trailing': named['trailing'],
      'onTap': named['onTap'],
      'payload': named['payload'],
    }),
    documentation: 'Standard clickable list row.',
  );

  b.function(
    'progress',
    (pos, named, _) => node('progress', {
      'value': named['value'] ?? firstPos(pos),
      'label': named['label'],
      'tone': named['tone'],
      'color': named['color'],
      'bg': named['bg'],
      'height': named['height'],
    }),
    documentation:
        'Linear progress indicator (0.0..1.0 or indeterminate when null).',
  );

  b.function(
    'image',
    (pos, named, _) => node('image', {
      'url': named['url'] ??
          (named['asset'] == null && named['file'] == null
              ? firstPos(pos)
              : null),
      'asset': named['asset'],
      'file': named['file'],
      'width': named['width'],
      'height': named['height'],
      'aspectRatio': named['aspectRatio'],
      'radius': named['radius'],
      'fit': named['fit'],
      'opacity': named['opacity'],
      'invert': named['invert'],
      'highlights': named['highlights'],
      'onTap': named['onTap'],
      'onTapCoords': named['onTapCoords'],
      'payload': named['payload'],
    }),
    documentation:
        'Asset, workDir file, or network image with optional rounded corners, ink inversion, normalized highlight boxes, and coordinate-aware tap handling.',
  );

  // --- Interactive Inputs & Actions ---
  b.function(
    'button',
    (pos, named, _) => node('button', {
      'key': named['key'],
      'label': '${named['label'] ?? firstPos(pos) ?? 'Action'}',
      'onTap': named['onTap'] ?? (pos.length > 1 ? pos[1] : null),
      'payload': named['payload'],
      'primary': named['primary'] ?? false,
      'outlined': named['outlined'] ?? false,
      'icon': named['icon'],
      'tone': named['tone'],
      'disabled': named['disabled'] ?? false,
      'fullWidth': named['fullWidth'] ?? false,
    }),
    documentation:
        'Material 3 filled, tonal, or outlined button dispatching an action.',
  );

  b.function(
    'iconButton',
    (pos, named, _) => node('iconButton', {
      'icon': '${named['icon'] ?? firstPos(pos) ?? 'star'}',
      'onTap': named['onTap'] ?? (pos.length > 1 ? pos[1] : null),
      'payload': named['payload'],
      'tooltip': named['tooltip'],
    }),
    documentation: 'Compact icon button.',
  );

  b.function(
    'textField',
    (pos, named, _) => node('textField', {
      'label': named['label'] ?? firstPos(pos),
      'hint': named['hint'],
      'value': named['value'],
      'key': named['key'] ?? named['name'],
      'onChanged': named['onChanged'],
      'onSubmit': named['onSubmit'] ?? named['onSubmitted'],
      'obscure': named['obscure'] ?? false,
      'keyboard': named['keyboard'] ?? named['keyboardType'],
      'maxLines': named['maxLines'],
      'prefixIcon': named['prefixIcon'],
      'suffixIcon': named['suffixIcon'],
      'errorText': named['errorText'],
      'helperText': named['helperText'],
      'enabled': named['enabled'],
      'filled': named['filled'],
    }),
    documentation:
        'Material 3 text input field supporting validation errorText, icons, keyboard types, multiline, and onChanged/onSubmit actions.',
  );

  Map<Object?, Object?> buildToggle(
    List<Object?> pos,
    Map<String, Object?> named,
  ) =>
      node('toggle', {
        'key': named['key'],
        'label': '${named['label'] ?? (pos.isNotEmpty ? pos[0] : '')}',
        'subtitle': named['subtitle'],
        'value': named['value'] ?? false,
        'activeColor': named['activeColor'],
        'onChanged': named['onChanged'] ?? named['onTap'],
        'payload': named['payload'],
      });

  b.function(
    'toggle',
    (pos, named, _) => buildToggle(pos, named),
    documentation:
        'Material 3 SwitchListTile firing onChanged with `{"value": bool}`.',
  );
  b.function(
    'switchTile',
    (pos, named, _) => buildToggle(pos, named),
    documentation: 'Alias for ui.toggle(...).',
  );

  b.function(
    'switchInput',
    (pos, named, _) => node('switchInput', {
      'key': named['key'],
      'value': named['value'] ?? firstPos(pos) ?? false,
      'activeColor': named['activeColor'],
      'onChanged': named['onChanged'] ?? named['onTap'],
      'payload': named['payload'],
    }),
    documentation:
        'Standalone Material 3 Switch firing onChanged with `{"value": bool}`.',
  );

  b.function(
    'slider',
    (pos, named, _) => node('slider', {
      'key': named['key'],
      'value': named['value'] ?? firstPos(pos) ?? 0.0,
      'min': named['min'] ?? 0.0,
      'max': named['max'] ?? 100.0,
      'divisions': named['divisions'],
      'label': named['label'],
      'activeColor': named['activeColor'],
      'onChanged': named['onChanged'],
      'onChangeEnd': named['onChangeEnd'],
      'payload': named['payload'],
    }),
    documentation:
        'Material 3 Slider firing onChanged / onChangeEnd with `{"value": double}`.',
  );

  b.function(
    'dropdown',
    (pos, named, _) => node('dropdown', {
      'key': named['key'],
      'title': named['title'] ?? named['label'] ?? firstPos(pos),
      'hint': named['hint'],
      'value': named['value'],
      'options': named['options'] ?? named['items'] ?? const <Object?>[],
      'icon': named['icon'],
      'bg': named['bg'],
      'menuColor': named['menuColor'],
      'borderColor': named['borderColor'],
      'accentColor': named['accentColor'],
      'textColor': named['textColor'],
      'subColor': named['subColor'],
      'radius': named['radius'] ?? 14.0,
      'dense': named['dense'] ?? false,
      'onChanged': named['onChanged'] ?? named['onTap'],
      'payload': named['payload'],
    }),
    documentation:
        'Native Material 3 popup Dropdown / ComboBox firing onChanged with `{"value": selectedValue}`.',
  );

  b.function(
    'tabs',
    (pos, named, _) => node('tabs', {
      'key': named['key'],
      'tabs': named['tabs'] ?? firstPos(pos) ?? const <Object?>[],
      'initialIndex': named['initialIndex'] ?? 0,
      'indicatorColor': named['indicatorColor'],
      'labelColor': named['labelColor'],
      'isScrollable': named['isScrollable'] ?? false,
      'height': named['height'],
      'onChanged': named['onChanged'],
      'payload': named['payload'],
    }),
    documentation:
        'Material 3 TabBar + TabBarView. Each entry in `tabs` is `{label, icon?, content}`.',
  );

  b.function(
    'dialog',
    (pos, named, _) => node('dialog', {
      'key': named['key'],
      'title': named['title'] ?? firstPos(pos),
      'subtitle': named['subtitle'],
      'content': named['content'] ?? named['child'] ?? named['body'],
      'actions': named['actions'],
      'open': named['open'] ?? true,
      'onDismiss': named['onDismiss'],
      'barrierColor': named['barrierColor'],
      'radius': named['radius'],
      'payload': named['payload'],
    }),
    documentation:
        'Declarative Material 3 modal dialog overlay (usable directly or via `ui.page(..., dialog: ui.dialog(...))`).',
  );

  b.function(
    'transition',
    (pos, named, _) => node('transition', {
      'routeKey': '${named['routeKey'] ?? named['key'] ?? 'default'}',
      'transitionType': '${named['type'] ?? named['preset'] ?? 'fadeThrough'}',
      'durationMs': named['durationMs'] ?? 260,
      'curve': '${named['curve'] ?? 'easeOutCubic'}',
      'beginOffsetX': named['beginOffsetX'],
      'beginOffsetY': named['beginOffsetY'],
      'beginScale': named['beginScale'],
      'beginOpacity': named['beginOpacity'],
      'beginRotation': named['beginRotation'],
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation:
        'Animated screen/content transition (`fade`, `slide`, `slideUp`, `scale`, `fadeThrough`, `sharedAxis`, `rotation`, or `custom` with developer-defined offsets/scale/opacity/rotation/curve/durationMs).',
  );

  b.function(
    'segmentedTabs',
    (pos, named, _) => node('segmentedTabs', {
      'key': named['key'],
      'tabs': named['tabs'] ?? firstPos(pos) ?? const <Object?>[],
      'activeIndex': named['activeIndex'] ?? named['index'] ?? 0,
      'onChanged': named['onChanged'] ?? named['onTap'],
      'payload': named['payload'],
      'accentColor': named['accentColor'] ?? named['accent'],
      'bg': named['bg'],
      'pillBg': named['pillBg'],
      'swipeable': named['swipeable'] ?? true,
      'draggable': named['draggable'] ?? true,
      'transitionType':
          '${named['transitionType'] ?? named['preset'] ?? 'slide'}',
      'curve': '${named['curve'] ?? 'easeOutCubic'}',
      'durationMs': named['durationMs'] ?? 320,
      'body': named['body'] ?? named['child'],
      'gap': named['gap'] ?? 12,
    }),
    documentation:
        'Interactive swipeable & draggable segmented pill tabs with sliding indicator and custom content transition (`slide`, `curtain`, `dissolve`, `blinds`, `iris`, `flip3d`, `wave`, etc.).',
  );

  // --- General-Purpose Interactive 2D Vector Canvas & 3D Mesh Viewport ---
  b.function(
    'canvas',
    (pos, named, _) => node('canvas', {
      'key': named['key'],
      'height': named['height'] ?? 340,
      'bg': named['bg'],
      'gridColor': named['gridColor'],
      'xMin': named['xMin'] ?? -10.0,
      'xMax': named['xMax'] ?? 10.0,
      'yMin': named['yMin'] ?? -6.0,
      'yMax': named['yMax'] ?? 6.0,
      'showGrid': named['showGrid'] ?? true,
      'showAxes': named['showAxes'] ?? true,
      'interactive': named['interactive'] ?? true,
      'showControls': named['showControls'] ?? true,
      'showBounds': named['showBounds'],
      'lockAspect': named['lockAspect'] ?? named['square'] ?? false,
      'allowTrace': named['allowTrace'] ?? true,
      'animate': named['animate'] ?? false,
      'playing': named['playing'] ?? true,
      'timeScale': named['timeScale'] ?? 1.0,
      'shapes': named['shapes'] ?? firstPos(pos) ?? const <Object?>[],
      'legend': named['legend'],
      'onViewportChange': named['onViewportChange'],
      'onTap': named['onTap'],
      'payload': named['payload'],
    }),
    documentation:
        'General-purpose interactive 2D world-coordinate vector canvas with pan, pinch/wheel zoom, optional grid/axes, uniform aspect lock, native 60 FPS animation loop, trace cursor, and generic geometric/flow primitives.',
  );

  b.function(
    'graphBoard',
    (pos, named, _) => node('graphBoard', {
      'key': named['key'],
      'height': named['height'],
      'bg': named['bg'],
      'dotColor': named['dotColor'],
      'borderColor': named['borderColor'],
      'radius': named['radius'] ?? 0,
      'rtl': named['rtl'] ?? false,
      'direction': named['direction'] ?? 'vertical',
      'nodeWidth': named['nodeWidth'] ?? 172,
      'nodeHeight': named['nodeHeight'] ?? 86,
      'levelGap': named['levelGap'] ?? 66,
      'siblingGap': named['siblingGap'] ?? 18,
      'selectedId': named['selectedId'],
      'focusNonce': named['focusNonce'] ?? 0,
      'nodes': named['nodes'] ?? firstPos(pos) ?? const <Object?>[],
      'onNodeTap': named['onNodeTap'] ?? named['onTap'],
      'onExpandTap': named['onExpandTap'],
      'showControls': named['showControls'] ?? true,
      'emptyText': named['emptyText'],
    }),
    documentation:
        'General-purpose interactive pan-and-zoom hierarchical node-graph / tree board with collision-free layout, smooth cubic Bezier connectors, animated camera framing, and tappable Flutter node cards.',
  );

  b.function(
    'inkPad',
    (pos, named, _) => node('inkPad', {
      'key': named['key'],
      'docId': named['docId'] ?? named['key'],
      'height': named['height'] ?? 440,
      'radius': named['radius'] ?? 16,
      'bg': named['bg'],
      'borderColor': named['borderColor'],
      'paper': named['paper'] ?? 'lined',
      'rtl': named['rtl'] ?? true,
      'tool': named['tool'] ?? 'fountain',
      'color': named['color'] ?? '#111827',
      'strokeWidth': named['strokeWidth'] ?? 3.2,
      'stylusOnly': named['stylusOnly'] ?? false,
      'palmRejection': named['palmRejection'] ?? true,
      'pressureSensitive': named['pressureSensitive'] ?? true,
      'readOnly': named['readOnly'] ?? false,
      'showControls': named['showControls'] ?? true,
      'canvasWidth': named['canvasWidth'] ?? 1000,
      'canvasHeight': named['canvasHeight'] ?? 1400,
      'strokes': named['strokes'] ?? firstPos(pos) ?? const <Object?>[],
      'syncNonce': named['syncNonce'] ?? 0,
      'undoNonce': named['undoNonce'] ?? 0,
      'redoNonce': named['redoNonce'] ?? 0,
      'clearNonce': named['clearNonce'] ?? 0,
      'exportNonce': named['exportNonce'] ?? 0,
      'onChange': named['onChange'],
      'onExport': named['onExport'],
      'payload': named['payload'],
    }),
    documentation:
        'General-purpose native 120 FPS Stylus/S-Pen and Touch Ink Drawing Canvas with hardware pressure, tilt, air hover preview, S-Pen side-button instant eraser, palm rejection, 2-finger pan/zoom, calligraphy/fountain/pencil/highlighter/smart-shape brushes, paper templates, undo/redo, and 2x PNG export.',
  );

  b.function(
    'gridArcade',
    (pos, named, _) => node('gridArcade', {
      'key': named['key'],
      'mode': named['mode'] ?? 'campaign',
      'levelId': named['levelId'] ?? 1,
      'seed': named['seed'] ?? 20261229,
      'customLevelJson': named['customLevelJson'] ?? '',
      'sessionNonce': named['sessionNonce'] ?? 0,
      'paused': named['paused'] ?? false,
      'theme': named['theme'] ?? 'dark',
      'paddleSkin': named['paddleSkin'] ?? 'neon',
      'ballSkin': named['ballSkin'] ?? 'plasma',
      'autoPaddle': named['autoPaddle'] ?? false,
      'ballToBall': named['ballToBall'] ?? false,
      'screenShake': named['screenShake'] ?? true,
      'speedScale': named['speedScale'] ?? 1.0,
      'showPerfOverlay': named['showPerfOverlay'] ?? false,
      'mouseFollow': named['mouseFollow'] ?? true,
      'sfx': named['sfx'] ?? true,
      'music': named['music'] ?? false,
      'haptics': named['haptics'] ?? true,
      'paddleSpeedLvl': named['paddleSpeedLvl'] ?? 0,
      'paddleWidthLvl': named['paddleWidthLvl'] ?? 0,
      'startBallsLvl': named['startBallsLvl'] ?? 0,
      'scoreMultLvl': named['scoreMultLvl'] ?? 0,
      'powerUpCmd': named['powerUpCmd'] ?? '',
      'powerUpNonce': named['powerUpNonce'] ?? 0,
      'restartNonce': named['restartNonce'] ?? 0,
      'stressSpawnNonce': named['stressSpawnNonce'] ?? 0,
      'stressBallTarget': named['stressBallTarget'] ?? 500,
      'benchmarkNonce': named['benchmarkNonce'] ?? 0,
      'radius': named['radius'] ?? 14,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'High-performance 60/120 FPS 2D Tile-Grid & Multi-Body Arcade Engine supporting 10,000+ bricks, 500+ simultaneous balls, swept CCD physics, 10 brick types, 13 power-ups, 5 themes, touch/mouse/keyboard input, and live performance telemetry.',
  );

  b.function(
    'spaceCombat',
    (pos, named, _) => node('spaceCombat', {
      'key': named['key'],
      'mode': named['mode'] ?? 'campaign',
      'missionId': named['missionId'] ?? 1,
      'seed': named['seed'] ?? 20261229,
      'sessionNonce': named['sessionNonce'] ?? 1,
      'paused': named['paused'] ?? false,
      'shipId': named['shipId'] ?? 'vanguard_mk1',
      'primaryWeaponId': named['primaryWeaponId'] ?? 'plasma_twin',
      'secondaryWeaponId': named['secondaryWeaponId'] ?? 'seeker_micro',
      'freeMovement': named['freeMovement'] ?? true,
      'autoFire': named['autoFire'] ?? true,
      'shipUpgradeLvl': named['shipUpgradeLvl'] ?? 0,
      'weaponUpgradeLvl': named['weaponUpgradeLvl'] ?? 0,
      'shieldUpgradeLvl': named['shieldUpgradeLvl'] ?? 0,
      'armorUpgradeLvl': named['armorUpgradeLvl'] ?? 0,
      'engineUpgradeLvl': named['engineUpgradeLvl'] ?? 0,
      'energyUpgradeLvl': named['energyUpgradeLvl'] ?? 0,
      'droneUpgradeLvl': named['droneUpgradeLvl'] ?? 0,
      'specialUpgradeLvl': named['specialUpgradeLvl'] ?? 0,
      'techOffense': named['techOffense'] ?? 0,
      'techDefense': named['techDefense'] ?? 0,
      'techMobility': named['techMobility'] ?? 0,
      'techTactical': named['techTactical'] ?? 0,
      'graphicsQuality': named['graphicsQuality'] ?? 'high',
      'showPerfOverlay': named['showPerfOverlay'] ?? false,
      'sfx': named['sfx'] ?? true,
      'music': named['music'] ?? false,
      'haptics': named['haptics'] ?? true,
      'masterVolume': named['masterVolume'] ?? 1.0,
      'sfxVolume': named['sfxVolume'] ?? 0.85,
      'musicVolume': named['musicVolume'] ?? 0.65,
      'specialNonce': named['specialNonce'] ?? 0,
      'restartNonce': named['restartNonce'] ?? 0,
      'benchmarkNonce': named['benchmarkNonce'] ?? 0,
      'radius': named['radius'] ?? 12,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'High-performance 60/120 FPS 2.5D Space Combat Engine with 20 playable spacecraft, 25 weapons, 24 enemy archetypes, 20 multi-phase destructible bosses, 12 parallax cosmic regions, 150 campaign missions, 13 power-ups, spatial partitioning, and live telemetry.',
  );

  b.function(
    'serpentWorld',
    (pos, named, _) => node('serpentWorld', {
      'key': named['key'],
      'mode': named['mode'] ?? 'campaign',
      'missionId': named['missionId'] ?? 1,
      'envId': named['envId'] ?? '',
      'seed': named['seed'] ?? 20261229,
      'sessionNonce': named['sessionNonce'] ?? 1,
      'paused': named['paused'] ?? false,
      'speciesId': named['speciesId'] ?? 'emerald_viper',
      'relaxedMode': named['relaxedMode'] ?? false,
      'customSkinPrimary': named['customSkinPrimary'],
      'customSkinSecondary': named['customSkinSecondary'],
      'customPattern': named['customPattern'] ?? '',
      'customEyeColor': named['customEyeColor'],
      'customAbility': named['customAbility'] ?? '',
      'customTrail': named['customTrail'] ?? 'none',
      'customWorldJson': named['customWorldJson'] ?? '',
      'evoSpeed': named['evoSpeed'] ?? 0,
      'evoHealth': named['evoHealth'] ?? 0,
      'evoLength': named['evoLength'] ?? 0,
      'evoThickness': named['evoThickness'] ?? 0,
      'evoVenom': named['evoVenom'] ?? 0,
      'evoBite': named['evoBite'] ?? 0,
      'evoConstrict': named['evoConstrict'] ?? 0,
      'evoCamo': named['evoCamo'] ?? 0,
      'evoRegen': named['evoRegen'] ?? 0,
      'evoSwim': named['evoSwim'] ?? 0,
      'evoResist': named['evoResist'] ?? 0,
      'evoSense': named['evoSense'] ?? 0,
      'graphicsQuality': named['graphicsQuality'] ?? 'high',
      'showPerfOverlay': named['showPerfOverlay'] ?? false,
      'showTouchControls': named['showTouchControls'] ?? true,
      'mouseSteer': named['mouseSteer'] ?? false,
      'sfx': named['sfx'] ?? true,
      'music': named['music'] ?? false,
      'haptics': named['haptics'] ?? true,
      'masterVolume': named['masterVolume'] ?? 1.0,
      'sfxVolume': named['sfxVolume'] ?? 0.85,
      'musicVolume': named['musicVolume'] ?? 0.55,
      'abilityNonce': named['abilityNonce'] ?? 0,
      'restartNonce': named['restartNonce'] ?? 0,
      'benchmarkNonce': named['benchmarkNonce'] ?? 0,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'High-performance 60/120 FPS 2.5D Organic Serpent Survival & Evolution Engine with 26 playable snake species, continuous spline body simulation up to 1,200 nodes, 15 ecosystems, day-night cycle, weather, wildlife AI, 10 special abilities, 11 game modes, and 200 missions.',
  );

  b.function(
    'serpentEditor',
    (pos, named, _) => node('serpentEditor', {
      'key': named['key'],
      'biomeId': named['biomeId'] ?? 'jungle',
      'tool': named['tool'] ?? 'water',
      'brushRadius': named['brushRadius'] ?? 48.0,
      'initialJson': named['initialJson'] ?? '',
      'importJson': named['importJson'] ?? '',
      'undoNonce': named['undoNonce'] ?? 0,
      'redoNonce': named['redoNonce'] ?? 0,
      'clearNonce': named['clearNonce'] ?? 0,
      'randomNonce': named['randomNonce'] ?? 0,
      'exportNonce': named['exportNonce'] ?? 0,
      'testNonce': named['testNonce'] ?? 0,
      'importNonce': named['importNonce'] ?? 0,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'Interactive 2D World & Level Editor for Serpent Evolution supporting terrain, vegetation, water, obstacles, hazards, shrines, prey spawns, predator zones, undo/redo, JSON export/import, validation, and instant playtest.',
  );

  b.function(
    'handTable',
    (pos, named, _) => node('handTable', {
      'key': named['key'],
      'mode': named['mode'] ?? 'solo',
      'playerName': named['playerName'] ?? '',
      'roomName': named['roomName'] ?? '',
      'playerCount': named['playerCount'] ?? 4,
      'partnership': named['partnership'] ?? false,
      'openThreshold': named['openThreshold'] ?? 51,
      'totalRounds': named['totalRounds'] ?? 5,
      'theme': named['theme'] ?? 'emerald',
      'lang': named['lang'] ?? 'ar',
      'sfx': named['sfx'] ?? true,
      'haptics': named['haptics'] ?? true,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'Offline Wi-Fi LAN & Mobile Hotspot multiplayer + Solo AI Arab/Levantine Hand (هاند) 108-card Rummy table with Host/Join lobbies, auto-discovery, Hotspot gateway quick-connect, anti-cheat private hands, multi-meld staging, Joker swap, smart hints, and live emotes.',
  );

  b.function(
    'gridEditor',
    (pos, named, _) => node('gridEditor', {
      'key': named['key'],
      'cols': named['cols'] ?? 24,
      'rows': named['rows'] ?? 24,
      'theme': named['theme'] ?? 'dark',
      'brickType': named['brickType'] ?? 1,
      'colorIdx': named['colorIdx'] ?? 4,
      'tool': named['tool'] ?? 'brush',
      'symmetry': named['symmetry'] ?? 'none',
      'levelName': named['levelName'] ?? 'Custom Level',
      'startingBalls': named['startingBalls'] ?? 2,
      'paddleWidthRatio': named['paddleWidthRatio'] ?? 0.22,
      'initialJson': named['initialJson'] ?? '',
      'importJson': named['importJson'] ?? '',
      'undoNonce': named['undoNonce'] ?? 0,
      'redoNonce': named['redoNonce'] ?? 0,
      'clearNonce': named['clearNonce'] ?? 0,
      'randomNonce': named['randomNonce'] ?? 0,
      'importNonce': named['importNonce'] ?? 0,
      'exportNonce': named['exportNonce'] ?? 0,
      'testNonce': named['testNonce'] ?? 0,
      'onEvent': named['onEvent'],
    }),
    documentation:
        'Interactive 60 FPS Touch & Mouse Grid Level Editor with 10 brick types, 7 drawing tools (brush, line, rect, circle, polygon, fill, entrance), symmetry mirror, 50-step undo/redo, live BFS reachability validator, JSON export/import, and instant playtest.',
  );

  b.function(
    'drawPolyline',
    (pos, named, _) => node('polyline', {
      'kind': 'polyline',
      'points': named['points'] ?? firstPos(pos) ?? const <Object?>[],
      'color': named['color'] ?? '#2563EB',
      'strokeWidth': named['strokeWidth'] ?? 2.4,
      'dashed': named['dashed'] ?? false,
      'smooth': named['smooth'] ?? true,
      'glow': named['glow'] ?? false,
      'label': named['label'],
      'fill': named['fill'],
    }),
    documentation: 'Generic 2D smooth spline/polyline primitive for ui.canvas.',
  );

  b.function(
    'drawLine',
    (pos, named, _) => node('line', {
      'kind': 'line',
      'x1': named['x1'] ?? 0.0,
      'y1': named['y1'] ?? 0.0,
      'x2': named['x2'] ?? 1.0,
      'y2': named['y2'] ?? 1.0,
      'color': named['color'] ?? '#64748B',
      'strokeWidth': named['strokeWidth'] ?? 1.6,
      'dashed': named['dashed'] ?? false,
      'glow': named['glow'] ?? false,
    }),
    documentation: 'Generic 2D line segment primitive for ui.canvas.',
  );

  b.function(
    'drawArrow',
    (pos, named, _) => node('arrow', {
      'kind': 'arrow',
      'x1': named['x1'] ?? 0.0,
      'y1': named['y1'] ?? 0.0,
      'x2': named['x2'] ?? 1.0,
      'y2': named['y2'] ?? 1.0,
      'color': named['color'] ?? '#38BDF8',
      'strokeWidth': named['strokeWidth'] ?? 2.0,
      'headSize': named['headSize'] ?? 8.0,
      'glow': named['glow'] ?? false,
    }),
    documentation:
        'Generic 2D directional vector arrow primitive for ui.canvas.',
  );

  b.function(
    'drawFlow',
    (pos, named, _) => node('flow', {
      'kind': 'flow',
      'points': named['points'] ?? firstPos(pos) ?? const <Object?>[],
      'color': named['color'] ?? '#22D3EE',
      'coreColor': named['coreColor'] ?? '#FFFFFF',
      'speed': named['speed'] ?? 1.2,
      'count': named['count'] ?? 2,
      'radius': named['radius'] ?? 5.0,
      'glow': named['glow'] ?? true,
      'glowRadius': named['glowRadius'],
      'trail': named['trail'] ?? true,
      'trailLength': named['trailLength'] ?? 0.16,
      'phase': named['phase'] ?? 0.0,
      'active': named['active'] ?? true,
      'badge': named['badge'],
      'badgeBg': named['badgeBg'] ?? '#0F172A',
      'badgeBorder': named['badgeBorder'],
      'badgeOffsetX': named['badgeOffsetX'] ?? 0.0,
      'badgeOffsetY': named['badgeOffsetY'] ?? -22.0,
    }),
    documentation:
        'Generic 60 FPS animated particles/pulses traveling along any 2D polyline path with optional glow halo, fading trail, and tracking badge.',
  );

  b.function(
    'drawBadge',
    (pos, named, _) => node('badge', {
      'kind': 'badge',
      'x': named['x'] ?? 0.0,
      'y': named['y'] ?? 0.0,
      'text': '${named['text'] ?? firstPos(pos) ?? ''}',
      'color': named['color'] ?? '#F8FAFC',
      'bg': named['bg'] ?? '#0F172A',
      'borderColor': named['borderColor'],
      'size': named['size'] ?? 11.0,
      'radius': named['radius'] ?? 6.0,
      'px': named['px'] ?? 7.0,
      'py': named['py'] ?? 3.0,
      'bold': named['bold'] ?? true,
      'align': '${named['align'] ?? 'center'}',
    }),
    documentation:
        'Generic 2D world-space framed pill/badge label primitive for ui.canvas.',
  );

  b.function(
    'drawPolygon',
    (pos, named, _) => node('polygon', {
      'kind': 'polygon',
      'points': named['points'] ?? firstPos(pos) ?? const <Object?>[],
      'color': named['color'] ?? '#2563EB',
      'fill': named['fill'],
      'strokeWidth': named['strokeWidth'] ?? 1.8,
    }),
    documentation: 'Generic 2D closed polygon primitive for ui.canvas.',
  );

  b.function(
    'drawRect',
    (pos, named, _) => node('rect', {
      'kind': 'rect',
      'x': named['x'] ?? 0.0,
      'y': named['y'] ?? 0.0,
      'width': named['width'] ?? 1.0,
      'height': named['height'] ?? 1.0,
      'radius': named['radius'] ?? 0.0,
      'color': named['color'] ?? '#2563EB',
      'fill': named['fill'],
      'strokeWidth': named['strokeWidth'] ?? 1.5,
    }),
    documentation: 'Generic 2D world-space rectangle primitive for ui.canvas.',
  );

  b.function(
    'drawCircle',
    (pos, named, _) => node('circle', {
      'kind': 'circle',
      'cx': named['cx'] ?? named['x'] ?? 0.0,
      'cy': named['cy'] ?? named['y'] ?? 0.0,
      'radius': named['radius'] ?? named['r'] ?? 0.2,
      'pixelRadius': named['pixelRadius'],
      'color': named['color'] ?? '#2563EB',
      'fill': named['fill'],
      'strokeWidth': named['strokeWidth'] ?? 1.6,
      'glow': named['glow'] ?? false,
      'glowRadius': named['glowRadius'],
    }),
    documentation: 'Generic 2D circle / point marker primitive for ui.canvas.',
  );

  b.function(
    'drawText',
    (pos, named, _) => node('label', {
      'kind': 'text',
      'x': named['x'] ?? 0.0,
      'y': named['y'] ?? 0.0,
      'text': '${named['text'] ?? firstPos(pos) ?? ''}',
      'color': named['color'] ?? '#0F172A',
      'size': named['size'] ?? 11.5,
      'align': '${named['align'] ?? 'left'}',
      'bold': named['bold'] ?? true,
    }),
    documentation: 'Generic 2D world-space text label primitive for ui.canvas.',
  );

  b.function(
    'formula',
    (pos, named, _) => node('formula', {
      'key': named['key'],
      'expr': '${named['expr'] ?? firstPos(pos) ?? ''}',
      'color': named['color'],
      'size': named['size'] ?? 15.5,
      'bold': named['bold'] ?? false,
      'align': '${named['align'] ?? 'start'}',
    }),
    documentation:
        'General-purpose structured math formula renderer supporting stacked \\frac{a}{b}, subscripts x_{i}, superscripts x^{n}, \\sqrt{x}, and Greek/math symbols in clean LTR layout.',
  );

  b.function(
    'ticker',
    (pos, named, _) => node('ticker', {
      'key': named['key'],
      'intervalMs': named['intervalMs'] ?? 2500,
      'running': named['running'] ?? true,
      'onTick': named['onTick'] ?? named['onAction'] ?? named['action'],
      'payload': named['payload'],
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation:
        'General-purpose periodic step timer widget firing `onTick` every `intervalMs` while `running` is true.',
  );

  b.function(
    'bookPager',
    (pos, named, _) => node('bookPager', {
      'key': named['key'],
      'pageKey': named['pageKey'] ?? named['page'] ?? 1,
      'rtl': named['rtl'] ?? true,
      'canNext': named['canNext'] ?? true,
      'canPrev': named['canPrev'] ?? true,
      'onNext': named['onNext'],
      'onPrev': named['onPrev'],
      'bg': named['bg'],
      'spineColor': named['spineColor'],
      'child': named['child'] ?? firstPos(pos),
      'nextChild': named['nextChild'],
      'prevChild': named['prevChild'],
    }),
    documentation:
        'Interactive 3D book page-turn container supporting horizontal finger-drag page curling, dynamic spine shadow/lighting, and smooth programmatic page turns.',
  );

  b.function(
    'viewport3d',
    (pos, named, _) => node('viewport3d', {
      'key': named['key'],
      'height': named['height'] ?? 360,
      'bg': named['bg'],
      'yaw': named['yaw'] ?? 0.68,
      'pitch': named['pitch'] ?? 0.50,
      'zoom': named['zoom'] ?? 1.0,
      'wireframe': named['wireframe'] ?? false,
      'showAxes': named['showAxes'] ?? true,
      'showBox': named['showBox'] ?? true,
      'autoSpin': named['autoSpin'] ?? false,
      'interactive': named['interactive'] ?? true,
      'showControls': named['showControls'] ?? true,
      'smooth': named['smooth'] ?? true,
      'meshes': named['meshes'] ?? firstPos(pos) ?? const <Object?>[],
      'models': named['models'] ?? const <Object?>[],
      'obj': resolveObjAndMtl(
        named['path'] ?? named['objPath'],
        named['obj'],
        named['mtl'],
      ).$1,
      'mtl': resolveObjAndMtl(
        named['path'] ?? named['objPath'],
        named['obj'],
        named['mtl'],
      ).$2,
      'color': named['color'],
      'texture': _resolveTextureUri(named['texture'] ?? named['textureUri']),
      'lines': named['lines'] ?? const <Object?>[],
      'labels': named['labels'] ?? const <Object?>[],
      'bounds': named['bounds'],
      'legend': named['legend'],
      'onCameraChange': named['onCameraChange'],
      'payload': named['payload'],
    }),
    documentation:
        'General-purpose interactive 3D mesh, Wavefront .obj / .glb model & surface viewport with 360-degree drag orbit, pinch/wheel zoom, smooth Gouraud/specular shading, UV procedural texture mapping, wireframe toggle, and axes.',
  );

  b.function(
    'model3d',
    (pos, named, _) {
      final (resolvedObj, resolvedMtl) = resolveObjAndMtl(
        named['path'],
        named['obj'] ?? firstPos(pos),
        named['mtl'],
      );
      return node('model3d', {
        'kind': 'model3d',
        'obj': resolvedObj,
        'mtl': resolvedMtl,
        'glb': named['glb'],
        'vertices': named['vertices'],
        'indices': named['indices'],
        'normals': named['normals'],
        'uvs': named['uvs'],
        'texture': _resolveTextureUri(named['texture'] ?? named['textureUri']),
        'pos': named['pos'] ?? const [0.0, 0.0, 0.0],
        'rot': named['rot'] ?? const [0.0, 0.0, 0.0],
        'scale': named['scale'] ?? 1.0,
        'color': named['color'] ?? '#38BDF8',
        'opacity': named['opacity'] ?? 1.0,
        'wireColor': named['wireColor'],
        'smooth': named['smooth'] ?? true,
        'normalize': named['normalize'] ?? true,
        'label': named['label'],
      });
    },
    documentation:
        '3D Wavefront .obj (inline or workspace path: with auto .mtl & UV texture mapping), .glb, or custom triangle mesh model node for ui.viewport3d.',
  );

  b.function(
    'meshGrid',
    (pos, named, _) => node('meshGrid', {
      'kind': 'grid',
      'rows': named['rows'] ?? firstPos(pos) ?? const <Object?>[],
      'color': named['color'] ?? '#2563EB',
      'palette': named['palette'],
      'texture': _resolveTextureUri(named['texture'] ?? named['textureUri']),
      'opacity': named['opacity'] ?? 0.92,
      'wireColor': named['wireColor'],
      'smooth': named['smooth'] ?? true,
      'label': named['label'],
    }),
    documentation:
        'Generic 3D quad-grid surface mesh defined by a 2D array of [x, y, z] vertices with optional GPU UV texture mapping for ui.viewport3d.',
  );

  b.function(
    'meshLine',
    (pos, named, _) => node('meshLine', {
      'from': named['from'] ?? const [0.0, 0.0, 0.0],
      'to': named['to'] ?? const [1.0, 0.0, 0.0],
      'color': named['color'] ?? '#64748B',
      'strokeWidth': named['strokeWidth'] ?? 1.5,
    }),
    documentation: 'Generic 3D line segment for ui.viewport3d.',
  );

  b.function(
    'meshLabel',
    (pos, named, _) => node('meshLabel', {
      'pos': named['pos'] ?? const [0.0, 0.0, 0.0],
      'text': '${named['text'] ?? firstPos(pos) ?? ''}',
      'color': named['color'] ?? '#334155',
    }),
    documentation: 'Generic 3D text label for ui.viewport3d.',
  );

  Map<String, Object?> mergeWidgetProps(
    Map<String, Object?> defaults,
    Object? explicitProps,
    Map<String, Object?> named,
    Set<String> reservedKeys,
  ) {
    final out = <String, Object?>{...defaults};
    if (explicitProps is Map) {
      for (final entry in explicitProps.entries) {
        out['${entry.key}'] = entry.value;
      }
    }
    for (final entry in named.entries) {
      if (!reservedKeys.contains(entry.key)) {
        out[entry.key] = entry.value;
      }
    }
    return out;
  }

  Map<Object?, Object?> buildCustomNode(
    String name,
    List<Object?> pos,
    Map<String, Object?> named,
  ) {
    const reserved = {'name', 'props', 'children', 'fallback', 'key'};
    final explicitProps =
        named['props'] ?? (pos.length > 1 && pos[1] is Map ? pos[1] : null);
    final mergedProps =
        mergeWidgetProps(const {}, explicitProps, named, reserved);
    return node('custom', {
      'name': name,
      'props': mergedProps,
      'children': named['children'],
      'fallback': named['fallback'],
      'key': named['key'],
    });
  }

  Future<Object?> invokeWidgetDef(
    _QudsUiComponentDef def,
    List<Object?> pos,
    Map<String, Object?> named,
    QudsCallContext ctx,
  ) async {
    if (widgetRenderDepth >= maxWidgetRenderDepth) {
      throw StateError(
        'Custom widget "${def.name}" exceeded maximum nesting depth '
        '($maxWidgetRenderDepth). Check for infinite widget recursion.',
      );
    }
    const reserved = {'name', 'props', 'children', 'fallback', 'key'};
    final explicitProps =
        named['props'] ?? (pos.length > 1 && pos[1] is Map ? pos[1] : null);
    final mergedProps =
        mergeWidgetProps(def.defaults, explicitProps, named, reserved);
    final rawChildren = named['children'];
    final childrenList = rawChildren is List
        ? List<Object?>.from(rawChildren)
        : const <Object?>[];

    QudsUserFunction? userFn;
    if (def.renderer is QudsUserFunction) {
      userFn = def.renderer as QudsUserFunction;
    } else if (def.renderer is QudsNativeFunction &&
        (def.renderer as QudsNativeFunction).promotedFrom != null) {
      userFn = (def.renderer as QudsNativeFunction).promotedFrom;
    }

    var callPos = <Object?>[mergedProps, childrenList];
    var callNamed = const <String, Object?>{};
    if (userFn != null) {
      final params = userFn.parameters;
      final positionalCount = params
          .where((p) =>
              p.kind == ParameterKind.optionalPositional ||
              p.kind == ParameterKind.dual)
          .length;
      if (params.isEmpty) {
        callPos = const [];
      } else if (positionalCount == 0) {
        callPos = const [];
        final pool = <String, Object?>{
          ...mergedProps,
          'props': mergedProps,
          'children': childrenList,
        };
        callNamed = {
          for (final p in params)
            if (pool.containsKey(p.name)) p.name: pool[p.name],
        };
      } else if (positionalCount == 1) {
        callPos = [mergedProps];
      } else {
        callPos = [mergedProps, childrenList];
      }
    }

    widgetRenderDepth++;
    Object? rendered;
    try {
      rendered = await ctx.invokeCallable(
        def.renderer,
        callPos,
        callNamed,
        ctx.span,
      );
    } finally {
      widgetRenderDepth--;
    }

    if (rendered == null) {
      return named['fallback'] ?? def.fallback;
    }
    final key = named['key'];
    if (key != null && rendered is Map) {
      final out = Map<Object?, Object?>.from(rendered);
      out.putIfAbsent('key', () => key);
      return out;
    }
    return rendered;
  }

  Future<Object?> renderUnifiedWidget(
    List<Object?> pos,
    Map<String, Object?> named,
    QudsCallContext ctx,
  ) async {
    final name = '${named['name'] ?? firstPos(pos) ?? ''}'.trim();
    if (name.isEmpty) {
      throw ArgumentError('ui.widget() requires a non-empty widget name.');
    }
    final def = customRegistry[name];
    if (def != null) {
      return invokeWidgetDef(def, pos, named, ctx);
    }
    return buildCustomNode(name, pos, named);
  }

  b.function(
    'custom',
    (pos, named, _) {
      final name = '${named['name'] ?? firstPos(pos) ?? ''}'.trim();
      return buildCustomNode(name, pos, named);
    },
    signature:
        'custom(name: String, {props?: Map, children?: List, fallback?: Map, key?: String}) -> Map',
    documentation:
        'Renders a host-registered native Flutter widget by name, with optional children and declarative fallback.',
  );

  b.function(
    'defineWidget',
    (pos, named, _) {
      final name = '${named['name'] ?? firstPos(pos) ?? ''}'.trim();
      if (name.isEmpty) {
        throw ArgumentError(
          'ui.defineWidget() requires a non-empty widget name.',
        );
      }
      final renderer = named['renderer'] ??
          named['builder'] ??
          (pos.length > 1 ? pos[1] : null);
      if (renderer is! QudsCallable) {
        throw ArgumentError(
          'ui.defineWidget("$name", ...) requires a callable renderer function.',
        );
      }
      final rawDefaults = named['defaults'];
      final defaults = <String, Object?>{
        if (rawDefaults is Map)
          for (final e in rawDefaults.entries) '${e.key}': e.value,
      };
      customRegistry[name] = _QudsUiComponentDef(
        name: name,
        renderer: renderer,
        defaults: defaults,
        description: '${named['description'] ?? ''}',
        fallback: named['fallback'],
      );
      return true;
    },
    signature:
        'defineWidget(name: String, renderer: Function, {defaults?: Map, description?: String, fallback?: Map}) -> bool',
    documentation:
        'Registers a reusable pure-Quds custom display widget in the current session so packages can build and share custom UI components without modifying the host player.',
  );

  b.function(
    'widget',
    renderUnifiedWidget,
    signature:
        'widget(name: String, {props?: Map, children?: List, fallback?: Map, key?: String}) -> Map',
    documentation:
        'Renders a custom display widget: expands a pure-Quds widget registered via ui.defineWidget() if present, or dispatches to a native host kernel widget with optional fallback.',
  );

  b.function(
    'component',
    renderUnifiedWidget,
    signature:
        'component(name: String, {props?: Map, children?: List, fallback?: Map, key?: String}) -> Map',
    documentation: 'Alias for ui.widget(...).',
  );

  b.function(
    'undefineWidget',
    (pos, named, _) {
      final name = '${named['name'] ?? firstPos(pos) ?? ''}'.trim();
      return customRegistry.remove(name) != null;
    },
    signature: 'undefineWidget(name: String) -> bool',
    documentation:
        'Removes a pure-Quds custom widget previously registered with ui.defineWidget().',
  );

  b.function(
    'hasWidget',
    (pos, named, _) {
      final name = '${named['name'] ?? firstPos(pos) ?? ''}'.trim();
      return customRegistry.containsKey(name);
    },
    signature: 'hasWidget(name: String) -> bool',
    documentation:
        'Returns true if a pure-Quds custom widget with the given name is registered in this session.',
  );

  b.function(
    'listWidgets',
    (_, __, ___) {
      final names = customRegistry.keys.toList()..sort();
      return names;
    },
    signature: 'listWidgets() -> List<String>',
    documentation:
        'Lists the names of all pure-Quds custom widgets registered in this session.',
  );

  return b.build();
}

String? _resolveTextureUri(Object? raw) {
  if (raw == null) return null;
  if (raw is QudsProceduralTexture) return raw.toDataUri();
  final s = '$raw'.trim();
  return s.isEmpty ? null : s;
}
