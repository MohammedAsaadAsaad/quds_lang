/// Real Handheld / Console-Grade Gamepad Controller Widget for Quds Studio.
///
/// Replaces rows of flat directional/action text pills in games with an
/// authentic controller deck:
/// - **Left Side**: Sculpted 4-way Cross D-Pad (when discrete directional
///   buttons like `up`/`down`/`left`/`right`, Snake, 2048, Tetris, or
///   `g.dpad()` are present) OR a smooth spring-back Analog Thumbstick that
///   drives live steering (`__quds_pointer` + `__quds_dpad`) on touch-steered
///   2D/3D games.
/// - **Center**: Compact Start/Select-style utility pills (`Reset`, `Next`,
///   `Camera`, `Stage`).
/// - **Right Side**: Glossy circular tactile ABXY Action Buttons (`Jump`,
///   `Fire`, `Dash`, `Turbo`, `Rotate`, etc.) with hold-to-repeat support and
///   subtle haptic feedback.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';

/// Parsed controller slot assignment for a list of game button inputs.
class QudsGamepadSlots {
  const QudsGamepadSlots({
    this.up,
    this.down,
    this.left,
    this.right,
    required this.actions,
    required this.utilities,
  });

  final QudsInteractiveInput? up;
  final QudsInteractiveInput? down;
  final QudsInteractiveInput? left;
  final QudsInteractiveInput? right;
  final List<QudsInteractiveInput> actions;
  final List<QudsInteractiveInput> utilities;

  int get directionCount =>
      (up != null ? 1 : 0) +
      (down != null ? 1 : 0) +
      (left != null ? 1 : 0) +
      (right != null ? 1 : 0);

  bool get hasDiscreteDpad => directionCount >= 2;

  /// Classifies [buttons] into D-Pad directions, ABXY actions, and Start/Select
  /// utility buttons.
  static QudsGamepadSlots classify(List<QudsInteractiveInput> buttons) {
    QudsInteractiveInput? up;
    QudsInteractiveInput? down;
    QudsInteractiveInput? left;
    QudsInteractiveInput? right;
    final actions = <QudsInteractiveInput>[];
    final utilities = <QudsInteractiveInput>[];

    bool isActionJumpOrBoost(String id, String lbl) {
      final lowId = id.toLowerCase();
      return lowId.contains('jump') ||
          lowId.contains('hop') ||
          lowId.contains('boost') ||
          lowId.contains('dash') ||
          lowId.contains('nitro') ||
          lowId.contains('fire') ||
          lowId.contains('shoot') ||
          lowId.contains('throw') ||
          lowId.contains('launch') ||
          lbl.contains('قفز') ||
          lbl.contains('اندفاع') ||
          lbl.contains('تيربو') ||
          lbl.contains('إطلاق') ||
          lbl.contains('اضرب') ||
          lbl.contains('ارم');
    }

    bool isUtilityBtn(String id, String lbl) {
      final lowId = id.toLowerCase();
      return lowId == 'reset' ||
          lowId == 'restart' ||
          lowId == 'next' ||
          lowId == 'cam' ||
          lowId == 'mode' ||
          lowId == 'tier' ||
          lowId == 'stage' ||
          lowId.endsWith('_reset') ||
          lowId.endsWith('_re') ||
          lowId.endsWith('_new') ||
          lowId.endsWith('_next') ||
          lowId.endsWith('_mode') ||
          lowId.contains('reset_') ||
          lowId.contains('next_stage') ||
          lowId.contains('retry_') ||
          lbl.contains('🔄') ||
          lbl.contains('🔁') ||
          lbl.contains('⏭️') ||
          lbl.contains('📷') ||
          lbl.contains('🆕');
    }

    String? detectDir(String id, String lbl) {
      if (isActionJumpOrBoost(id, lbl)) return null;
      final low = id.toLowerCase();
      if (low == 'up' ||
          low.endsWith('_up') ||
          low.endsWith('_u') ||
          lbl == '⬆️' ||
          lbl.contains('أعلى') ||
          lbl.contains('فوق')) {
        return 'up';
      }
      if (low == 'down' ||
          low.endsWith('_down') ||
          low.endsWith('_d') ||
          low.endsWith('_drop') ||
          lbl == '⬇️' ||
          lbl.contains('أسفل') ||
          lbl.contains('تحت') ||
          lbl.contains('إسقاط')) {
        return 'down';
      }
      if (low == 'left' ||
          low.endsWith('_left') ||
          low.endsWith('_l') ||
          low == 'flipl' ||
          lbl == '⬅️' ||
          lbl.contains('يسار')) {
        return 'left';
      }
      if (low == 'right' ||
          low.endsWith('_right') ||
          low.endsWith('_r') ||
          low == 'flipr' ||
          lbl == '➡️' ||
          lbl.contains('يمين')) {
        return 'right';
      }
      return null;
    }

    for (final btn in buttons) {
      final lbl = btn.label ?? btn.id;
      final dir = detectDir(btn.id, lbl);
      if (dir == 'up' && up == null) {
        up = btn;
      } else if (dir == 'down' && down == null) {
        down = btn;
      } else if (dir == 'left' && left == null) {
        left = btn;
      } else if (dir == 'right' && right == null) {
        right = btn;
      } else if (isUtilityBtn(btn.id, lbl)) {
        utilities.add(btn);
      } else {
        actions.add(btn);
      }
    }

    // If only a single directional button matched (e.g. a lone "drop" without
    // left/right), keep it as an action button rather than an empty D-Pad.
    final slots = QudsGamepadSlots(
      up: up,
      down: down,
      left: left,
      right: right,
      actions: actions,
      utilities: utilities,
    );
    if (!slots.hasDiscreteDpad && slots.directionCount == 1) {
      final lone = up ?? down ?? left ?? right;
      return QudsGamepadSlots(
        actions: [if (lone != null) lone, ...actions],
        utilities: utilities,
      );
    }
    return slots;
  }
}

/// Controllable gamepad slots that can be mapped to desktop keyboard keys.
enum QudsGamepadControl {
  up,
  down,
  left,
  right,
  actionA,
  actionB,
  actionX,
  actionY,
  reset;

  String label({required bool isArabic}) => switch (this) {
        QudsGamepadControl.up => isArabic ? 'أعلى (↑)' : 'Up',
        QudsGamepadControl.down => isArabic ? 'أسفل (↓)' : 'Down',
        QudsGamepadControl.left => isArabic ? 'يسار (←)' : 'Left',
        QudsGamepadControl.right => isArabic ? 'يمين (→)' : 'Right',
        QudsGamepadControl.actionA => isArabic ? 'زر الفعل A' : 'Action A',
        QudsGamepadControl.actionB => isArabic ? 'زر الفعل B' : 'Action B',
        QudsGamepadControl.actionX => isArabic ? 'زر الفعل X' : 'Action X',
        QudsGamepadControl.actionY => isArabic ? 'زر الفعل Y' : 'Action Y',
        QudsGamepadControl.reset => isArabic ? 'إعادة / بدء' : 'Reset / Start',
      };
}

/// Global customizable keyboard mapping for [QudsGamepadController].
///
/// Defaults to Arrow Keys (`↑ ↓ ← →`) for directions, `Space` for `A`, `X` for
/// `B`, `C` for `X`, `V` for `Y`, and `R` for `Reset`, with an optional
/// secondary `WASD` + `Enter` fallback that users can customize or toggle from
/// the Key Bindings dialog.
class QudsGamepadKeyBindings extends ChangeNotifier {
  QudsGamepadKeyBindings._();

  static final QudsGamepadKeyBindings instance = QudsGamepadKeyBindings._();

  static final Map<QudsGamepadControl, LogicalKeyboardKey> _defaults = {
    QudsGamepadControl.up: LogicalKeyboardKey.arrowUp,
    QudsGamepadControl.down: LogicalKeyboardKey.arrowDown,
    QudsGamepadControl.left: LogicalKeyboardKey.arrowLeft,
    QudsGamepadControl.right: LogicalKeyboardKey.arrowRight,
    QudsGamepadControl.actionA: LogicalKeyboardKey.space,
    QudsGamepadControl.actionB: LogicalKeyboardKey.keyX,
    QudsGamepadControl.actionX: LogicalKeyboardKey.keyC,
    QudsGamepadControl.actionY: LogicalKeyboardKey.keyV,
    QudsGamepadControl.reset: LogicalKeyboardKey.keyR,
  };

  final Map<QudsGamepadControl, LogicalKeyboardKey> _bindings =
      Map<QudsGamepadControl, LogicalKeyboardKey>.from(_defaults);

  bool _enableWasdFallback = true;
  bool isCapturingRebind = false;

  bool get enableWasdFallback => _enableWasdFallback;

  set enableWasdFallback(bool value) {
    if (_enableWasdFallback == value) return;
    _enableWasdFallback = value;
    notifyListeners();
  }

  LogicalKeyboardKey keyFor(QudsGamepadControl control) =>
      _bindings[control] ?? _defaults[control]!;

  void setKey(QudsGamepadControl control, LogicalKeyboardKey key) {
    final previous = _bindings[control];
    // Swap if another control already owns this key so bindings stay unambiguous.
    for (final entry in _bindings.entries) {
      if (entry.key != control && entry.value == key && previous != null) {
        _bindings[entry.key] = previous;
        break;
      }
    }
    _bindings[control] = key;
    notifyListeners();
  }

  void resetDefaults() {
    _bindings
      ..clear()
      ..addAll(_defaults);
    _enableWasdFallback = true;
    notifyListeners();
  }

  /// Resolves [key] to a [QudsGamepadControl] using primary bindings first,
  /// then the optional `WASD` + `Enter` secondary bindings.
  QudsGamepadControl? matchKey(LogicalKeyboardKey key) {
    for (final entry in _bindings.entries) {
      if (entry.value == key) return entry.key;
    }
    if (_enableWasdFallback) {
      if (key == LogicalKeyboardKey.keyW) return QudsGamepadControl.up;
      if (key == LogicalKeyboardKey.keyS) return QudsGamepadControl.down;
      if (key == LogicalKeyboardKey.keyA) return QudsGamepadControl.left;
      if (key == LogicalKeyboardKey.keyD) return QudsGamepadControl.right;
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        return QudsGamepadControl.actionA;
      }
    }
    return null;
  }

  /// Formats a [LogicalKeyboardKey] into a crisp keycap badge label.
  static String formatKeyLabel(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.arrowUp) return '↑';
    if (key == LogicalKeyboardKey.arrowDown) return '↓';
    if (key == LogicalKeyboardKey.arrowLeft) return '←';
    if (key == LogicalKeyboardKey.arrowRight) return '→';
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return 'Enter';
    }
    if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      return 'Shift';
    }
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    final lbl = key.keyLabel.trim();
    if (lbl.isNotEmpty) {
      return lbl.length == 1 ? lbl.toUpperCase() : lbl;
    }
    return key.debugName ?? '?';
  }
}

/// Interactive dialog letting desktop players rebind any gamepad control key.
Future<void> showQudsGamepadKeyBindingsDialog(
  BuildContext context, {
  required bool isArabic,
  required bool isDark,
}) async {
  final store = QudsGamepadKeyBindings.instance;
  QudsGamepadControl? listeningFor;

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          bool captureHandler(KeyEvent event) {
            if (listeningFor == null || event is! KeyDownEvent) return false;
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.escape) {
              store.isCapturingRebind = false;
              setDialogState(() => listeningFor = null);
              return true;
            }
            // Ignore bare modifier-only presses except Shift
            if (key == LogicalKeyboardKey.controlLeft ||
                key == LogicalKeyboardKey.controlRight ||
                key == LogicalKeyboardKey.altLeft ||
                key == LogicalKeyboardKey.altRight ||
                key == LogicalKeyboardKey.metaLeft ||
                key == LogicalKeyboardKey.metaRight) {
              return true;
            }
            store.setKey(listeningFor!, key);
            store.isCapturingRebind = false;
            setDialogState(() => listeningFor = null);
            return true;
          }

          return _KeyCaptureScope(
            active: listeningFor != null,
            onKey: captureHandler,
            child: Directionality(
              textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: AlertDialog(
                key: const Key('quds_key_bindings_dialog'),
                backgroundColor:
                    isDark ? const Color(0xFF0F172A) : Colors.white,
                title: Row(
                  children: [
                    const Icon(Icons.keyboard_rounded,
                        color: Color(0xFF38BDF8), size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isArabic
                            ? 'تخصيص مفاتيح التحكم (لوحة المفاتيح)'
                            : 'Customize Gamepad Key Bindings',
                        style: const TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 390,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          isArabic
                              ? 'اضغط على أي مفتاح ثم اضغط المفتاح الجديد على الكيبورد للتعديل (Esc للإلغاء).'
                              : 'Click any control below, then press a new keyboard key to rebind (Esc to cancel).',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final ctrl in QudsGamepadControl.values) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: listeningFor == ctrl
                                  ? const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.16)
                                  : (isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: listeningFor == ctrl
                                    ? const Color(0xFF38BDF8)
                                    : (isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFCBD5E1)),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    ctrl.label(isArabic: isArabic),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                OutlinedButton(
                                  key: Key('rebind_${ctrl.name}'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 4),
                                    side: BorderSide(
                                      color: listeningFor == ctrl
                                          ? const Color(0xFF38BDF8)
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                  onPressed: () {
                                    store.isCapturingRebind = true;
                                    setDialogState(() => listeningFor = ctrl);
                                  },
                                  child: Text(
                                    listeningFor == ctrl
                                        ? (isArabic
                                            ? 'اضغط مفتاحاً...'
                                            : 'Press a key...')
                                        : QudsGamepadKeyBindings.formatKeyLabel(
                                            store.keyFor(ctrl),
                                          ),
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: listeningFor == ctrl
                                          ? const Color(0xFF38BDF8)
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        SwitchListTile.adaptive(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: store.enableWasdFallback,
                          title: Text(
                            isArabic
                                ? 'تفعيل مفاتيح WASD كبديل إضافي للاتجاهات'
                                : 'Enable WASD secondary movement keys',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          onChanged: (v) {
                            store.enableWasdFallback = v;
                            setDialogState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('btn_reset_key_bindings'),
                    onPressed: () {
                      store.isCapturingRebind = false;
                      store.resetDefaults();
                      setDialogState(() => listeningFor = null);
                    },
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label:
                        Text(isArabic ? 'استعادة الافتراضي' : 'Reset Defaults'),
                  ),
                  FilledButton(
                    onPressed: () {
                      store.isCapturingRebind = false;
                      Navigator.of(dialogCtx).pop();
                    },
                    child: Text(isArabic ? 'تم' : 'Done'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  store.isCapturingRebind = false;
}

class _KeyCaptureScope extends StatefulWidget {
  const _KeyCaptureScope({
    required this.active,
    required this.onKey,
    required this.child,
  });

  final bool active;
  final KeyEventCallback onKey;
  final Widget child;

  @override
  State<_KeyCaptureScope> createState() => _KeyCaptureScopeState();
}

class _KeyCaptureScopeState extends State<_KeyCaptureScope> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent event) => widget.active && widget.onKey(event);

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Real console-style Gamepad Controller deck for Quds Studio games.
class QudsGamepadController extends StatefulWidget {
  const QudsGamepadController({
    super.key,
    required this.buttons,
    required this.onTriggerButton,
    required this.isDark,
    this.onAnalogStick,
    this.showAnalogStickWhenNoDpad = true,
    this.compact = false,
    this.keyPrefix = 'standalone_btn_',
    this.isArabic = true,
    this.enableKeyboardControls = true,
  });

  final List<QudsInteractiveInput> buttons;
  final void Function(QudsInteractiveInput btn) onTriggerButton;

  /// Called continuously with normalized `(x, y, down)` where `x, y in [-1, 1]`
  /// (y positive = up) when the user drags the left-side Analog Thumbstick,
  /// Cross D-Pad, or desktop keyboard arrow keys.
  final void Function(double x, double y, bool down)? onAnalogStick;
  final bool showAnalogStickWhenNoDpad;
  final bool isDark;
  final bool compact;
  final String keyPrefix;
  final bool isArabic;
  final bool enableKeyboardControls;

  @override
  State<QudsGamepadController> createState() => _QudsGamepadControllerState();
}

class _QudsGamepadControllerState extends State<QudsGamepadController> {
  String? _heldDir;
  Timer? _repeatTimer;
  Offset _stickOffset = Offset.zero;
  bool _stickDown = false;
  final Set<String> _pressedActions = <String>{};
  final Map<String, Timer> _actionTimers = <String, Timer>{};
  final Set<String> _kbHeldDirs = <String>{};

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleEarlyKeyEvent);
    QudsGamepadKeyBindings.instance.addListener(_onKeyBindingsChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleEarlyKeyEvent);
    QudsGamepadKeyBindings.instance.removeListener(_onKeyBindingsChanged);
    _repeatTimer?.cancel();
    for (final t in _actionTimers.values) {
      t.cancel();
    }
    super.dispose();
  }

  void _onKeyBindingsChanged() {
    if (mounted) setState(() {});
  }

  bool _isEditableTextFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    if (focusCtx.widget is EditableText) return true;
    return focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _shouldIgnoreHardwareKey() {
    if (!mounted || !widget.enableKeyboardControls) return true;
    if (QudsGamepadKeyBindings.instance.isCapturingRebind) return true;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return true;
    if (_isEditableTextFocused()) return true;
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isMetaPressed || hw.isAltPressed) {
      return true;
    }
    return false;
  }

  void _syncKeyboardAnalogStick() {
    double dx = 0.0;
    double dy = 0.0;
    if (_kbHeldDirs.contains('left')) dx -= 1.0;
    if (_kbHeldDirs.contains('right')) dx += 1.0;
    if (_kbHeldDirs.contains('up')) dy += 1.0;
    if (_kbHeldDirs.contains('down')) dy -= 1.0;

    if (dx == 0.0 && dy == 0.0) {
      _releaseAnalog();
      return;
    }
    final len = math.sqrt(dx * dx + dy * dy);
    if (len > 1.0) {
      dx /= len;
      dy /= len;
    }
    final padSize = widget.compact ? 94.0 : 114.0;
    final visualRadius = padSize * 0.28;
    setState(() {
      _stickOffset = Offset(dx * visualRadius, -dy * visualRadius);
      _stickDown = true;
    });
    // Calm, comfortable desktop keyboard steering speed
    widget.onAnalogStick?.call(dx * 0.68, dy * 0.68, true);
  }

  KeyEventResult _handleEarlyKeyEvent(KeyEvent event) =>
      _handleHardwareKey(event)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;

  bool _handleHardwareKey(KeyEvent event) {
    if (_shouldIgnoreHardwareKey()) return false;
    final control = QudsGamepadKeyBindings.instance.matchKey(event.logicalKey);
    if (control == null) return false;

    final slots = QudsGamepadSlots.classify(widget.buttons);

    String? dirName;
    switch (control) {
      case QudsGamepadControl.up:
        dirName = 'up';
      case QudsGamepadControl.down:
        dirName = 'down';
      case QudsGamepadControl.left:
        dirName = 'left';
      case QudsGamepadControl.right:
        dirName = 'right';
      default:
        dirName = null;
    }

    if (dirName != null) {
      final hasDirTarget =
          slots.hasDiscreteDpad || widget.onAnalogStick != null;
      if (!hasDirTarget) return false;
      if (event is KeyDownEvent) {
        _kbHeldDirs.add(dirName);
        if (slots.hasDiscreteDpad) {
          _setHeldDirection(dirName, slots);
        } else {
          _syncKeyboardAnalogStick();
        }
        return true;
      } else if (event is KeyUpEvent) {
        _kbHeldDirs.remove(dirName);
        if (slots.hasDiscreteDpad) {
          _setHeldDirection(
              _kbHeldDirs.isEmpty ? null : _kbHeldDirs.last, slots);
        } else {
          _syncKeyboardAnalogStick();
        }
        return true;
      } else if (event is KeyRepeatEvent) {
        return true;
      }
      return false;
    }

    QudsInteractiveInput? actionTarget;
    switch (control) {
      case QudsGamepadControl.actionA:
        if (slots.actions.isNotEmpty) actionTarget = slots.actions[0];
      case QudsGamepadControl.actionB:
        if (slots.actions.length > 1) actionTarget = slots.actions[1];
      case QudsGamepadControl.actionX:
        if (slots.actions.length > 2) actionTarget = slots.actions[2];
      case QudsGamepadControl.actionY:
        if (slots.actions.length > 3) actionTarget = slots.actions[3];
      case QudsGamepadControl.reset:
        if (slots.utilities.isNotEmpty) {
          actionTarget = slots.utilities.firstWhere(
            (u) =>
                u.id.toLowerCase().contains('reset') ||
                u.id.toLowerCase().contains('restart') ||
                (u.label ?? '').contains('🔄'),
            orElse: () => slots.utilities.first,
          );
        }
      default:
        break;
    }

    if (actionTarget == null) return false;
    if (control == QudsGamepadControl.reset) {
      if (event is KeyDownEvent) {
        _triggerInput(actionTarget);
        return true;
      }
      return false;
    }

    if (event is KeyDownEvent) {
      if (!_pressedActions.contains(actionTarget.id)) {
        _pressAction(actionTarget);
      }
      return true;
    } else if (event is KeyUpEvent) {
      _releaseAction(actionTarget);
      return true;
    } else if (event is KeyRepeatEvent) {
      return true;
    }
    return false;
  }

  void _triggerInput(QudsInteractiveInput btn) {
    HapticFeedback.selectionClick();
    widget.onTriggerButton(btn);
  }

  void _setHeldDirection(String? dir, QudsGamepadSlots slots) {
    if (_heldDir == dir) return;
    _repeatTimer?.cancel();
    _repeatTimer = null;
    setState(() => _heldDir = dir);

    QudsInteractiveInput? target;
    double ax = 0.0;
    double ay = 0.0;
    switch (dir) {
      case 'up':
        target = slots.up;
        ay = 1.0;
      case 'down':
        target = slots.down;
        ay = -1.0;
      case 'left':
        target = slots.left;
        ax = -1.0;
      case 'right':
        target = slots.right;
        ax = 1.0;
    }

    if (target != null) {
      _triggerInput(target);
      widget.onAnalogStick?.call(ax * 0.72, ay * 0.72, true);
      final heldTarget = target;
      // Comfortable initial hold delay (240ms) before calm repeat (210ms)
      _repeatTimer = Timer(const Duration(milliseconds: 240), () {
        if (!mounted || _heldDir != dir) return;
        _repeatTimer = Timer.periodic(const Duration(milliseconds: 210), (_) {
          if (!mounted || _heldDir != dir) {
            _repeatTimer?.cancel();
            return;
          }
          widget.onTriggerButton(heldTarget);
          widget.onAnalogStick?.call(ax * 0.72, ay * 0.72, true);
        });
      });
    } else {
      widget.onAnalogStick?.call(0.0, 0.0, false);
    }
  }

  void _handleDpadPointer(
      Offset localPos, double size, QudsGamepadSlots slots) {
    final center = Offset(size / 2, size / 2);
    final delta = localPos - center;
    if (delta.distance < size * 0.14) {
      _setHeldDirection(null, slots);
      return;
    }
    if (delta.dx.abs() >= delta.dy.abs()) {
      final want = delta.dx < 0 ? 'left' : 'right';
      if ((want == 'left' && slots.left != null) ||
          (want == 'right' && slots.right != null)) {
        _setHeldDirection(want, slots);
        return;
      }
    }
    final wantY = delta.dy < 0 ? 'up' : 'down';
    if ((wantY == 'up' && slots.up != null) ||
        (wantY == 'down' && slots.down != null)) {
      _setHeldDirection(wantY, slots);
    } else if (delta.dx < 0 && slots.left != null) {
      _setHeldDirection('left', slots);
    } else if (delta.dx > 0 && slots.right != null) {
      _setHeldDirection('right', slots);
    }
  }

  double _applyStickCurve(double raw) {
    const deadzone = 0.14;
    final mag = raw.abs();
    if (mag <= deadzone) return 0.0;
    final scaled = ((mag - deadzone) / (1.0 - deadzone)).clamp(0.0, 1.0);
    // Gentle progressive curve for fine precision near center and comfortable max speed
    final curved = math.pow(scaled, 1.45).toDouble() * 0.78;
    return raw < 0 ? -curved : curved;
  }

  void _handleAnalogPointer(Offset localPos, double size) {
    final center = Offset(size / 2, size / 2);
    final maxRadius = size * 0.36;
    var delta = localPos - center;
    if (delta.distance > maxRadius) {
      delta = Offset.fromDirection(delta.direction, maxRadius);
    }
    final nx = _applyStickCurve((delta.dx / maxRadius).clamp(-1.0, 1.0));
    final ny = _applyStickCurve((-delta.dy / maxRadius).clamp(-1.0, 1.0));
    setState(() {
      _stickOffset = delta;
      _stickDown = true;
    });
    widget.onAnalogStick?.call(nx, ny, true);
  }

  void _releaseAnalog() {
    if (!_stickDown && _stickOffset == Offset.zero) return;
    setState(() {
      _stickOffset = Offset.zero;
      _stickDown = false;
    });
    widget.onAnalogStick?.call(0.0, 0.0, false);
  }

  void _pressAction(QudsInteractiveInput btn) {
    setState(() => _pressedActions.add(btn.id));
    _triggerInput(btn);
    _actionTimers[btn.id]?.cancel();
    // Calm hold-to-repeat for continuous fire/boost actions
    _actionTimers[btn.id] =
        Timer.periodic(const Duration(milliseconds: 280), (_) {
      if (!mounted || !_pressedActions.contains(btn.id)) {
        _actionTimers[btn.id]?.cancel();
        return;
      }
      widget.onTriggerButton(btn);
    });
  }

  void _releaseAction(QudsInteractiveInput btn) {
    _actionTimers[btn.id]?.cancel();
    _actionTimers.remove(btn.id);
    if (_pressedActions.contains(btn.id)) {
      setState(() => _pressedActions.remove(btn.id));
    }
  }

  Widget _buildKeyHintsBar(QudsGamepadSlots slots) {
    final bindings = QudsGamepadKeyBindings.instance;
    final dirHint =
        '${QudsGamepadKeyBindings.formatKeyLabel(bindings.keyFor(QudsGamepadControl.left))}'
        '${QudsGamepadKeyBindings.formatKeyLabel(bindings.keyFor(QudsGamepadControl.up))}'
        '${QudsGamepadKeyBindings.formatKeyLabel(bindings.keyFor(QudsGamepadControl.down))}'
        '${QudsGamepadKeyBindings.formatKeyLabel(bindings.keyFor(QudsGamepadControl.right))}';
    final aKey = QudsGamepadKeyBindings.formatKeyLabel(
      bindings.keyFor(QudsGamepadControl.actionA),
    );
    final bKey = QudsGamepadKeyBindings.formatKeyLabel(
      bindings.keyFor(QudsGamepadControl.actionB),
    );
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _keycapChip(dirHint, muted),
        if (slots.actions.isNotEmpty) _keycapChip('A:$aKey', muted),
        if (slots.actions.length > 1) _keycapChip('B:$bKey', muted),
        InkWell(
          key: const Key('btn_gamepad_key_bindings'),
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(999),
          onTap: () => showQudsGamepadKeyBindingsDialog(
            context,
            isArabic: widget.isArabic,
            isDark: widget.isDark,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: const Color(0xFF38BDF8).withValues(alpha: 0.14),
              border: Border.all(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.42),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.keyboard_rounded,
                    size: 12, color: Color(0xFF38BDF8)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    widget.isArabic ? 'المفاتيح' : 'Keys',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _keycapChip(String text, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        color: widget.isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.9)
            : const Color(0xFFF8FAFC),
        border: Border.all(
          color:
              widget.isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slots = QudsGamepadSlots.classify(widget.buttons);
    final showLeftPad = slots.hasDiscreteDpad ||
        (widget.showAnalogStickWhenNoDpad && widget.onAnalogStick != null);
    final isDesktopViewport = MediaQuery.of(context).size.width >= 700;
    final padSize = widget.compact ? 94.0 : 114.0;
    final deckBgTop =
        widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0);
    final deckBgBot =
        widget.isDark ? const Color(0xFF070C17) : const Color(0xFFCBD5E1);
    final borderCol =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFF94A3B8);

    return Directionality(
      // Gamepad physical ergonomics are universal: D-Pad on Left, ABXY on Right
      textDirection: TextDirection.ltr,
      child: Container(
        key: const Key('quds_gamepad_controller'),
        padding: EdgeInsets.fromLTRB(
          widget.compact ? 10 : 14,
          widget.compact ? 6 : 8,
          widget.compact ? 10 : 14,
          widget.compact ? 8 : 10,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [deckBgTop, deckBgBot],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: Border(top: BorderSide(color: borderCol, width: 1.2)),
          boxShadow: [
            BoxShadow(
              color:
                  Colors.black.withValues(alpha: widget.isDark ? 0.45 : 0.14),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useWideDeck = constraints.maxWidth >= 500;
            if (useWideDeck) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (showLeftPad)
                        slots.hasDiscreteDpad
                            ? _buildCrossDpad(slots, padSize)
                            : _buildAnalogStick(padSize),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (slots.utilities.isNotEmpty) ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (final u in slots.utilities)
                                      _buildUtilityPill(u),
                                  ],
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (widget.enableKeyboardControls)
                                _buildKeyHintsBar(slots),
                            ],
                          ),
                        ),
                      ),
                      if (slots.actions.isNotEmpty)
                        Flexible(
                          child: _buildActionCluster(slots.actions),
                        ),
                    ],
                  ),
                ),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Start / Select Utility Pills (Reset, Next, Camera, Mode)
                if (slots.utilities.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(bottom: widget.compact ? 4 : 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final u in slots.utilities) _buildUtilityPill(u),
                      ],
                    ),
                  ),
                // Main Controller Row: Left D-Pad/Stick + Right ABXY Action Cluster
                Row(
                  mainAxisAlignment: showLeftPad && slots.actions.isNotEmpty
                      ? MainAxisAlignment.spaceBetween
                      : MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (showLeftPad)
                      slots.hasDiscreteDpad
                          ? _buildCrossDpad(slots, padSize)
                          : _buildAnalogStick(padSize),
                    if (showLeftPad && slots.actions.isNotEmpty)
                      const SizedBox(width: 12),
                    if (slots.actions.isNotEmpty)
                      Flexible(
                        child: _buildActionCluster(slots.actions),
                      ),
                  ],
                ),
                if (isDesktopViewport && widget.enableKeyboardControls) ...[
                  const SizedBox(height: 6),
                  _buildKeyHintsBar(slots),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCrossDpad(QudsGamepadSlots slots, double size) {
    final arm = size * 0.34;
    final shellBg =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1);
    final armIdle =
        widget.isDark ? const Color(0xFF283548) : const Color(0xFFF8FAFC);
    final armBorder =
        widget.isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    Widget buildArm({
      required String dir,
      required QudsInteractiveInput? input,
      required Alignment alignment,
      required double width,
      required double height,
      required BorderRadius radius,
      required IconData icon,
    }) {
      final enabled = input != null;
      final active = _heldDir == dir;
      final child = AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: active
              ? const LinearGradient(
                  colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                )
              : null,
          color: active
              ? null
              : (enabled
                  ? armIdle
                  : armIdle.withValues(alpha: widget.isDark ? 0.32 : 0.45)),
          border: Border.all(
            color: active ? const Color(0xFF7DD3FC) : armBorder,
            width: active ? 1.5 : 1.0,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.55),
                    blurRadius: 10,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 3,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Center(
          child: Icon(
            icon,
            size: widget.compact ? 20 : 24,
            color: active
                ? Colors.white
                : (enabled
                    ? (widget.isDark
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF0F172A))
                    : const Color(0xFF64748B).withValues(alpha: 0.45)),
          ),
        ),
      );

      return Align(
        alignment: alignment,
        child: enabled
            ? GestureDetector(
                key: Key('${widget.keyPrefix}${input.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _triggerInput(input),
                child: Semantics(
                  button: true,
                  label: input.label ?? input.id,
                  child: Tooltip(
                    message: input.label ?? input.id,
                    child: child,
                  ),
                ),
              )
            : child,
      );
    }

    return SizedBox(
      key: const Key('quds_dpad_cross'),
      width: size,
      height: size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => _handleDpadPointer(d.localPosition, size, slots),
        onPanUpdate: (d) => _handleDpadPointer(d.localPosition, size, slots),
        onPanEnd: (_) => _setHeldDirection(null, slots),
        onPanCancel: () => _setHeldDirection(null, slots),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Recessed circular base pad
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: shellBg.withValues(alpha: 0.65),
                border: Border.all(
                  color: armBorder.withValues(alpha: 0.45),
                  width: 1.2,
                ),
              ),
            ),
            buildArm(
              dir: 'up',
              input: slots.up,
              alignment: Alignment.topCenter,
              width: arm,
              height: size * 0.44,
              radius: const BorderRadius.vertical(top: Radius.circular(10)),
              icon: Icons.keyboard_arrow_up_rounded,
            ),
            buildArm(
              dir: 'down',
              input: slots.down,
              alignment: Alignment.bottomCenter,
              width: arm,
              height: size * 0.44,
              radius: const BorderRadius.vertical(bottom: Radius.circular(10)),
              icon: Icons.keyboard_arrow_down_rounded,
            ),
            buildArm(
              dir: 'left',
              input: slots.left,
              alignment: Alignment.centerLeft,
              width: size * 0.44,
              height: arm,
              radius: const BorderRadius.horizontal(left: Radius.circular(10)),
              icon: Icons.keyboard_arrow_left_rounded,
            ),
            buildArm(
              dir: 'right',
              input: slots.right,
              alignment: Alignment.centerRight,
              width: size * 0.44,
              height: arm,
              radius: const BorderRadius.horizontal(right: Radius.circular(10)),
              icon: Icons.keyboard_arrow_right_rounded,
            ),
            // Tactile concave center pivot
            IgnorePointer(
              child: Container(
                width: arm * 0.88,
                height: arm * 0.88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: widget.isDark
                        ? const [Color(0xFF0F172A), Color(0xFF1E293B)]
                        : const [Color(0xFFCBD5E1), Color(0xFFE2E8F0)],
                  ),
                  border: Border.all(color: armBorder.withValues(alpha: 0.5)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalogStick(double size) {
    final ringCol =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1);
    final borderCol =
        widget.isDark ? const Color(0xFF334155) : const Color(0xFF94A3B8);
    final knobSize = size * 0.44;
    final activeGlow = _stickDown;

    return SizedBox(
      key: const Key('quds_analog_stick'),
      width: size,
      height: size,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (d) => _handleAnalogPointer(d.localPosition, size),
        onPanUpdate: (d) => _handleAnalogPointer(d.localPosition, size),
        onPanEnd: (_) => _releaseAnalog(),
        onPanCancel: _releaseAnalog,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ringCol.withValues(alpha: 0.72),
                border: Border.all(
                  color: activeGlow
                      ? const Color(0xFF38BDF8)
                      : borderCol.withValues(alpha: 0.85),
                  width: activeGlow ? 2.0 : 1.4,
                ),
              ),
              child: Stack(
                children: [
                  Align(
                    alignment: const Alignment(0, -0.82),
                    child: Icon(Icons.arrow_drop_up_rounded,
                        size: 16,
                        color: const Color(0xFF94A3B8).withValues(
                            alpha: _stickOffset.dy < -6 ? 1 : 0.45)),
                  ),
                  Align(
                    alignment: const Alignment(0, 0.82),
                    child: Icon(Icons.arrow_drop_down_rounded,
                        size: 16,
                        color: const Color(0xFF94A3B8)
                            .withValues(alpha: _stickOffset.dy > 6 ? 1 : 0.45)),
                  ),
                  Align(
                    alignment: const Alignment(-0.82, 0),
                    child: Icon(Icons.arrow_left_rounded,
                        size: 16,
                        color: const Color(0xFF94A3B8).withValues(
                            alpha: _stickOffset.dx < -6 ? 1 : 0.45)),
                  ),
                  Align(
                    alignment: const Alignment(0.82, 0),
                    child: Icon(Icons.arrow_right_rounded,
                        size: 16,
                        color: const Color(0xFF94A3B8)
                            .withValues(alpha: _stickOffset.dx > 6 ? 1 : 0.45)),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: _stickOffset,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 50),
                width: knobSize,
                height: knobSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.35),
                    colors: activeGlow
                        ? const [Color(0xFF7DD3FC), Color(0xFF0284C7)]
                        : (widget.isDark
                            ? const [Color(0xFF475569), Color(0xFF1E293B)]
                            : const [Color(0xFFFFFFFF), Color(0xFF94A3B8)]),
                  ),
                  border: Border.all(
                    color: activeGlow ? Colors.white : borderCol,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: activeGlow
                          ? const Color(0xFF38BDF8).withValues(alpha: 0.5)
                          : Colors.black.withValues(alpha: 0.4),
                      blurRadius: activeGlow ? 12 : 6,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.sports_esports_rounded,
                  size: 18,
                  color: Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCluster(List<QudsInteractiveInput> actions) {
    const palettes = <(String, Color, Color)>[
      ('A', Color(0xFF10B981), Color(0xFF047857)), // Emerald
      ('B', Color(0xFFF43F5E), Color(0xFFBE123C)), // Coral Red
      ('X', Color(0xFF38BDF8), Color(0xFF0369A1)), // Sky Blue
      ('Y', Color(0xFFF59E0B), Color(0xFFB45309)), // Amber Gold
    ];

    final btnDiameter = widget.compact ? 48.0 : 58.0;

    return Wrap(
      spacing: widget.compact ? 8 : 12,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < actions.length; i++)
          Builder(builder: (context) {
            final btn = actions[i];
            final (badge, cTop, cBot) = palettes[i % palettes.length];
            final pressed = _pressedActions.contains(btn.id);
            final fullLabel = (btn.label ?? btn.id).trim();
            // Extract concise readable text for under the tactile dome
            final shortLabel = fullLabel.length > 14
                ? '${fullLabel.substring(0, 13)}…'
                : fullLabel;

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  key: Key('${widget.keyPrefix}${btn.id}'),
                  onTap: () => _triggerInput(btn),
                  onLongPressStart: (_) => _pressAction(btn),
                  onLongPressEnd: (_) => _releaseAction(btn),
                  onLongPressCancel: () => _releaseAction(btn),
                  child: Tooltip(
                    message: fullLabel,
                    child: AnimatedScale(
                      scale: pressed ? 0.90 : 1.0,
                      duration: const Duration(milliseconds: 60),
                      child: Container(
                        width: i == 0 && actions.length <= 2
                            ? btnDiameter + 6
                            : btnDiameter,
                        height: i == 0 && actions.length <= 2
                            ? btnDiameter + 6
                            : btnDiameter,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(-0.32, -0.38),
                            colors: [
                              Color.lerp(cTop, Colors.white, 0.22)!,
                              cTop,
                              cBot,
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.45),
                            width: 1.6,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  cTop.withValues(alpha: pressed ? 0.65 : 0.36),
                              blurRadius: pressed ? 14 : 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              badge,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: widget.compact ? 14 : 16,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 82),
                  child: Text(
                    shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: widget.compact ? 9.5 : 10.5,
                      fontWeight: FontWeight.w700,
                      color: widget.isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            );
          }),
      ],
    );
  }

  Widget _buildUtilityPill(QudsInteractiveInput u) {
    final lbl = u.label ?? u.id;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('${widget.keyPrefix}${u.id}'),
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(999),
        onTap: () => _triggerInput(u),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: widget.isDark
                ? const Color(0xFF1E293B)
                : const Color(0xFFF8FAFC),
            border: Border.all(
              color: widget.isDark
                  ? const Color(0xFF334155)
                  : const Color(0xFF94A3B8),
            ),
          ),
          child: Text(
            lbl,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: widget.isDark
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF334155),
            ),
          ),
        ),
      ),
    );
  }
}

/// Computes normalized steering coordinates for either a 3D scene (`[-1, 1]`)
/// or a 2D geometry scene (`[minX..maxX, minY..maxY]`) from a `[-1, 1]`
/// gamepad stick vector.
Map<String, Object?> buildGamepadSteeringPatch({
  required double nx,
  required double ny,
  required bool down,
  QudsGeometrySceneOutput? scene2d,
}) {
  double px = nx.clamp(-1.0, 1.0);
  double py = ny.clamp(-1.0, 1.0);
  if (scene2d != null) {
    final b = scene2d.bounds;
    final cx = (b.minX + b.maxX) * 0.5;
    final cy = (b.minY + b.maxY) * 0.5;
    final rx = math.max(0.5, (b.maxX - b.minX) * 0.45);
    final ry = math.max(0.5, (b.maxY - b.minY) * 0.45);
    px = cx + px * rx;
    py = cy + py * ry;
  }
  return <String, Object?>{
    '__quds_dpad': <String, Object?>{
      'x': nx.clamp(-1.0, 1.0),
      'y': ny.clamp(-1.0, 1.0),
      'active': down,
    },
    '__quds_pointer': <String, Object?>{
      'x': px,
      'y': py,
      'down': down,
      'tapX': px,
      'tapY': py,
      'taps': 0,
      'vx': nx * 3.5,
      'vy': ny * 3.5,
      'active': down,
    },
  };
}
