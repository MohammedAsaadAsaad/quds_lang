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

import 'host_bridge.dart';

/// Builds the built-in `quds:ui` host module returning structured,
/// JSON-serializable UI node maps consumed by `quds_codepush_flutter`
/// (`QudsSduiRenderer`) or any custom UI host renderer.
QudsHostModule buildQudsUiModule() {
  final b = QudsHostModuleBuilder('quds:ui');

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
        'rtl': named['rtl'],
        'scroll': named['scroll'],
      });

  b.function(
    'page',
    (pos, named, _) => buildPage(pos, named),
    documentation:
        'Creates a top-level screen scaffold with optional title, body, actions, FAB, bottomBar, and modal dialog.',
  );
  b.function(
    'scaffold',
    (pos, named, _) => buildPage(pos, named),
    documentation: 'Alias for ui.page(...).',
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
      'align': named['align'],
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
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Positions a child inside a ui.stack.',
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
        'px': named['px'],
        'py': named['py'],
        'radius': named['radius'],
        'circle': named['circle'],
        'bg': named['bg'],
        'gradient': named['gradient'],
        'gradientDir': named['gradientDir'],
        'borderColor': named['borderColor'],
        'borderWidth': named['borderWidth'],
        'shadowColor': named['shadowColor'],
        'shadowBlur': named['shadowBlur'],
        'opacity': named['opacity'],
        'align': named['align'],
        'durationMs': named['durationMs'] ?? defaultDurationMs,
        'curve': named['curve'],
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
    }),
    documentation:
        'Styled text element with optional glow shadow & tabular digits.',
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
      'subtitle': named['subtitle'],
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
    }),
    documentation:
        'Linear progress indicator (0.0..1.0 or indeterminate when null).',
  );

  b.function(
    'image',
    (pos, named, _) => node('image', {
      'url': named['url'] ?? (named['asset'] == null ? firstPos(pos) : null),
      'asset': named['asset'],
      'width': named['width'],
      'height': named['height'],
      'radius': named['radius'],
      'fit': named['fit'],
    }),
    documentation:
        'Asset or network image with optional rounded corners and box fit.',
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
    'custom',
    (pos, named, _) => node('custom', {
      'name': '${named['name'] ?? firstPos(pos) ?? ''}',
      'props': named['props'] ?? const <Object?, Object?>{},
      'children': named['children'],
    }),
    documentation: 'Renders a host-registered Flutter widget by name.',
  );

  return b.build();
}
