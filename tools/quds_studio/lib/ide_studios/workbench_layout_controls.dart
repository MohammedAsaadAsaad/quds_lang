import 'package:flutter/material.dart';

/// VS Code-style interactive resizable sash/splitter with hover + active highlight
/// and double-click reset to default pane size.
class QudsResizableSplitter extends StatefulWidget {
  const QudsResizableSplitter({
    super.key,
    required this.axis,
    required this.borderColor,
    required this.accentColor,
    required this.onDelta,
    this.onDoubleTapReset,
    this.hitThickness = 6.0,
  });

  /// `Axis.vertical` draws a vertical bar (resizing columns left/right).
  /// `Axis.horizontal` draws a horizontal bar (resizing rows top/bottom).
  final Axis axis;
  final Color borderColor;
  final Color accentColor;
  final ValueChanged<double> onDelta;
  final VoidCallback? onDoubleTapReset;
  final double hitThickness;

  @override
  State<QudsResizableSplitter> createState() => _QudsResizableSplitterState();
}

class _QudsResizableSplitterState extends State<QudsResizableSplitter> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final isVerticalBar = widget.axis == Axis.vertical;
    final active = _hovered || _dragging;
    final lineThickness = active ? 3.0 : 1.0;
    final lineColor = active ? widget.accentColor : widget.borderColor;

    return MouseRegion(
      cursor: isVerticalBar
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onDoubleTapReset,
        onHorizontalDragStart:
            isVerticalBar ? (_) => setState(() => _dragging = true) : null,
        onHorizontalDragUpdate: isVerticalBar
            ? (details) => widget.onDelta(details.delta.dx)
            : null,
        onHorizontalDragEnd:
            isVerticalBar ? (_) => setState(() => _dragging = false) : null,
        onHorizontalDragCancel:
            isVerticalBar ? () => setState(() => _dragging = false) : null,
        onVerticalDragStart:
            !isVerticalBar ? (_) => setState(() => _dragging = true) : null,
        onVerticalDragUpdate: !isVerticalBar
            ? (details) => widget.onDelta(details.delta.dy)
            : null,
        onVerticalDragEnd:
            !isVerticalBar ? (_) => setState(() => _dragging = false) : null,
        onVerticalDragCancel:
            !isVerticalBar ? () => setState(() => _dragging = false) : null,
        child: SizedBox(
          width: isVerticalBar ? widget.hitThickness : double.infinity,
          height: isVerticalBar ? double.infinity : widget.hitThickness,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              width: isVerticalBar ? lineThickness : double.infinity,
              height: isVerticalBar ? double.infinity : lineThickness,
              color: lineColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Draggable dock grip placed inside Sidebar and Panel headers so users can drag
/// panels onto Left / Right / Bottom drop zones just like VS Code.
class QudsDraggableDockGrip extends StatelessWidget {
  const QudsDraggableDockGrip({
    super.key,
    required this.dockId,
    required this.label,
    required this.accentColor,
    required this.mutedColor,
    required this.onDragStarted,
    required this.onDragEnded,
  });

  final String dockId;
  final String label;
  final Color accentColor;
  final Color mutedColor;
  final VoidCallback onDragStarted;
  final VoidCallback onDragEnded;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Draggable<String>(
        data: dockId,
        onDragStarted: onDragStarted,
        onDragEnd: (_) => onDragEnded(),
        onDraggableCanceled: (_, __) => onDragEnded(),
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B).withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: accentColor, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.open_with_rounded, size: 14, color: accentColor),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFFF8FAFC),
                    fontSize: 11.2,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Cairo',
                  ),
                ),
              ],
            ),
          ),
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            child: Icon(
              Icons.drag_indicator_rounded,
              size: 15,
              color: mutedColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Translucent VS Code-style drop zone overlay shown while dragging a Sidebar or Panel.
class QudsDockDropOverlay extends StatelessWidget {
  const QudsDockDropOverlay({
    super.key,
    required this.draggingDockId,
    required this.accentColor,
    required this.isArabic,
    required this.onDropPosition,
  });

  final String draggingDockId;
  final Color accentColor;
  final bool isArabic;
  final ValueChanged<String> onDropPosition;

  String _t(String ar, String en) => isArabic ? ar : en;

  Widget _buildZone({
    required String zoneId,
    required String keyId,
    required IconData icon,
    required String title,
  }) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (_) => onDropPosition(zoneId),
      builder: (context, candidateData, _) {
        final hovering = candidateData.isNotEmpty;
        return AnimatedContainer(
          key: Key(keyId),
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: hovering ? 0.34 : 0.14),
            border: Border.all(
              color: accentColor.withValues(alpha: hovering ? 0.95 : 0.55),
              width: hovering ? 2.2 : 1.2,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: accentColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: accentColor),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 11.2,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowBottom = draggingDockId == 'panel';
    return Positioned.fill(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          color: const Color(0x44000000),
          padding: const EdgeInsets.all(10),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: allowBottom ? 110 : 0,
                width: 170,
                child: _buildZone(
                  zoneId: 'left',
                  keyId: 'ide_dock_drop_left',
                  icon: Icons.align_horizontal_left_rounded,
                  title: _t('إرساء يساراً', 'Dock Left'),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: allowBottom ? 110 : 0,
                width: 170,
                child: _buildZone(
                  zoneId: 'right',
                  keyId: 'ide_dock_drop_right',
                  icon: Icons.align_horizontal_right_rounded,
                  title: _t('إرساء يميناً', 'Dock Right'),
                ),
              ),
              if (allowBottom)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 100,
                  child: _buildZone(
                    zoneId: 'bottom',
                    keyId: 'ide_dock_drop_bottom',
                    icon: Icons.align_vertical_bottom_rounded,
                    title: _t('إرساء بالأسفل', 'Dock Bottom'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Authentic VS Code top-bar layout icon cluster (Toggle Sidebar, Toggle Panel,
/// Customize Layout popup for Left/Right/Bottom docking & Reset Layout).
class QudsVsCodeLayoutToolbar extends StatelessWidget {
  const QudsVsCodeLayoutToolbar({
    super.key,
    required this.showSidebar,
    required this.showPanel,
    required this.sidebarPosition,
    required this.panelPosition,
    required this.panelMaximized,
    required this.accentColor,
    required this.mutedColor,
    required this.borderColor,
    required this.popupBg,
    required this.textColor,
    required this.isArabic,
    required this.onToggleSidebar,
    required this.onTogglePanel,
    required this.onSelectLayoutAction,
  });

  final bool showSidebar;
  final bool showPanel;
  final String sidebarPosition;
  final String panelPosition;
  final bool panelMaximized;
  final Color accentColor;
  final Color mutedColor;
  final Color borderColor;
  final Color popupBg;
  final Color textColor;
  final bool isArabic;
  final VoidCallback onToggleSidebar;
  final VoidCallback onTogglePanel;
  final ValueChanged<String> onSelectLayoutAction;

  String _t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      decoration: BoxDecoration(
        color: borderColor.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: _t(
              'إظهار/إخفاء الشريط الجانبي (Ctrl+B)',
              'Toggle Primary Side Bar (Ctrl+B)',
            ),
            child: InkWell(
              key: const Key('ide_layout_toggle_sidebar'),
              onTap: onToggleSidebar,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.all(3.5),
                child: Icon(
                  sidebarPosition == 'left'
                      ? Icons.view_sidebar_rounded
                      : Icons.view_sidebar_outlined,
                  size: 16,
                  color: showSidebar ? accentColor : mutedColor,
                ),
              ),
            ),
          ),
          Tooltip(
            message: _t('إظهار/إخفاء اللوحة (Ctrl+J)', 'Toggle Panel (Ctrl+J)'),
            child: InkWell(
              key: const Key('ide_layout_toggle_panel'),
              onTap: onTogglePanel,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.all(3.5),
                child: Icon(
                  panelPosition == 'bottom'
                      ? Icons.border_bottom_rounded
                      : (panelPosition == 'left'
                          ? Icons.border_left_rounded
                          : Icons.border_right_rounded),
                  size: 16,
                  color: showPanel ? accentColor : mutedColor,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: const Key('ide_layout_customize_btn'),
            tooltip: _t(
              'تخصيص مواقع وأحجام اللوحات (VS Code Layout)',
              'Customize Layout (Move & Resize Panels)',
            ),
            color: popupBg,
            padding: EdgeInsets.zero,
            onSelected: onSelectLayoutAction,
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                height: 32,
                value: 'sidebar_left',
                child: _menuRow(
                  Icons.align_horizontal_left_rounded,
                  _t('الشريط الجانبي: يسار', 'Primary Side Bar: Left'),
                  sidebarPosition == 'left',
                ),
              ),
              PopupMenuItem<String>(
                height: 32,
                value: 'sidebar_right',
                child: _menuRow(
                  Icons.align_horizontal_right_rounded,
                  _t('الشريط الجانبي: يمين', 'Primary Side Bar: Right'),
                  sidebarPosition == 'right',
                ),
              ),
              const PopupMenuDivider(height: 6),
              PopupMenuItem<String>(
                height: 32,
                value: 'panel_bottom',
                child: _menuRow(
                  Icons.align_vertical_bottom_rounded,
                  _t('موقع اللوحة: أسفل', 'Panel Position: Bottom'),
                  panelPosition == 'bottom',
                ),
              ),
              PopupMenuItem<String>(
                height: 32,
                value: 'panel_left',
                child: _menuRow(
                  Icons.border_left_rounded,
                  _t('موقع اللوحة: يسار', 'Panel Position: Left'),
                  panelPosition == 'left',
                ),
              ),
              PopupMenuItem<String>(
                height: 32,
                value: 'panel_right',
                child: _menuRow(
                  Icons.border_right_rounded,
                  _t('موقع اللوحة: يمين', 'Panel Position: Right'),
                  panelPosition == 'right',
                ),
              ),
              const PopupMenuDivider(height: 6),
              PopupMenuItem<String>(
                height: 32,
                value: 'panel_maximize',
                child: _menuRow(
                  panelMaximized
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  panelMaximized
                      ? _t('استعادة حجم اللوحة', 'Restore Panel Size')
                      : _t('تكبير اللوحة بالكامل', 'Maximize Panel Size'),
                  panelMaximized,
                ),
              ),
              PopupMenuItem<String>(
                height: 32,
                value: 'reset_layout',
                child: _menuRow(
                  Icons.restart_alt_rounded,
                  _t('إعادة ضبط تخطيط الواجهة', 'Reset Workbench Layout'),
                  false,
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.all(3.5),
              child: Icon(
                Icons.dashboard_customize_outlined,
                size: 15.5,
                color: mutedColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuRow(IconData icon, String label, bool selected) {
    return Row(
      children: [
        Icon(icon, size: 15, color: selected ? accentColor : mutedColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? accentColor : textColor,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              fontFamily: 'Cairo',
            ),
          ),
        ),
        if (selected) Icon(Icons.check_rounded, size: 14, color: accentColor),
      ],
    );
  }
}

/// Compact VS Code Panel Header controls: Dock Left / Bottom / Right, Maximize, Close.
class QudsPanelDockControls extends StatelessWidget {
  const QudsPanelDockControls({
    super.key,
    required this.panelPosition,
    required this.showPanel,
    required this.panelMaximized,
    required this.accentColor,
    required this.mutedColor,
    required this.isArabic,
    required this.onMovePanel,
    required this.onToggleMaximize,
    required this.onToggleCollapse,
  });

  final String panelPosition;
  final bool showPanel;
  final bool panelMaximized;
  final Color accentColor;
  final Color mutedColor;
  final bool isArabic;
  final ValueChanged<String> onMovePanel;
  final VoidCallback onToggleMaximize;
  final VoidCallback onToggleCollapse;

  String _t(String ar, String en) => isArabic ? ar : en;

  Widget _btn(
    String keyId,
    IconData icon,
    String tooltip,
    bool active,
    VoidCallback onTap,
  ) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: Key(keyId),
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? accentColor.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(icon, size: 14, color: active ? accentColor : mutedColor),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _btn(
          'ide_panel_dock_left',
          Icons.align_horizontal_left_rounded,
          _t('نقل اللوحة لليسار', 'Move Panel Left'),
          panelPosition == 'left',
          () => onMovePanel('left'),
        ),
        _btn(
          'ide_panel_dock_bottom',
          Icons.align_vertical_bottom_rounded,
          _t('نقل اللوحة للأسفل', 'Move Panel to Bottom'),
          panelPosition == 'bottom',
          () => onMovePanel('bottom'),
        ),
        _btn(
          'ide_panel_dock_right',
          Icons.align_horizontal_right_rounded,
          _t('نقل اللوحة لليمين', 'Move Panel Right'),
          panelPosition == 'right',
          () => onMovePanel('right'),
        ),
        if (panelPosition == 'bottom' && showPanel)
          _btn(
            'ide_panel_maximize_btn',
            panelMaximized
                ? Icons.keyboard_arrow_down_rounded
                : Icons.keyboard_arrow_up_rounded,
            panelMaximized
                ? _t('استعادة ارتفاع اللوحة', 'Restore Panel Size')
                : _t('تكبير ارتفاع اللوحة', 'Maximize Panel Size'),
            panelMaximized,
            onToggleMaximize,
          ),
        _btn(
          'ide_panel_collapse_btn',
          showPanel ? Icons.close_rounded : Icons.unfold_more_rounded,
          _t('إظهار/إخفاء اللوحة (Ctrl+J)', 'Toggle Panel (Ctrl+J)'),
          false,
          onToggleCollapse,
        ),
      ],
    );
  }
}
