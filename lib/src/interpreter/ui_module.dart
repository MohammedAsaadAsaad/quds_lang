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
        'bg': named['bg'],
        'rtl': named['rtl'],
        'scroll': named['scroll'],
      });

  b.function(
    'page',
    (pos, named, _) => buildPage(pos, named),
    documentation:
        'Creates a top-level screen scaffold with optional title, body, actions, and FAB.',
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
    documentation: 'Allows a child to shrink gracefully inside a row or column.',
  );

  b.function(
    'ltr',
    (pos, named, _) => node('ltr', {
      'child': named['child'] ?? firstPos(pos),
    }),
    documentation: 'Forces Left-to-Right layout direction (e.g. directional game pads).',
  );

  b.function(
    'box',
    (pos, named, _) => node('box', {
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
      'onTap': named['onTap'],
      'onPressStart': named['onPressStart'],
      'onPressEnd': named['onPressEnd'],
      'payload': named['payload'],
    }),
    documentation:
        'Styled container with solid/gradient background, border, glow shadow, radius/circle, tap & hold-press actions.',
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

  b.function(
    'list',
    (pos, named, _) => node('list', {
      'children': named['children'] ?? firstPos(pos) ?? const <Object?>[],
      'gap': named['gap'] ?? 8,
      'padding': named['padding'],
    }),
    documentation: 'Scrollable vertical list of children.',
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
    documentation: 'Styled text element with optional glow shadow & tabular digits.',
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
    documentation: 'Asset or network image with optional rounded corners and box fit.',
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
      'onSubmit': named['onSubmit'],
      'obscure': named['obscure'] ?? false,
      'keyboard': named['keyboard'],
    }),
    documentation:
        'Text input field firing onChanged / onSubmit with `{"value": text}`.',
  );

  Map<Object?, Object?> buildToggle(
    List<Object?> pos,
    Map<String, Object?> named,
  ) =>
      node('toggle', {
        'label': '${named['label'] ?? (pos.isNotEmpty ? pos[0] : '')}',
        'subtitle': named['subtitle'],
        'value': named['value'] ?? false,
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
