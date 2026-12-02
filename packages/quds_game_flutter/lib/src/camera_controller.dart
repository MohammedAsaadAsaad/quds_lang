import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

/// Reusable cinematic 3D camera presets shared across all `quds_game_flutter`
/// games (`Quds Horizon 3D`, `Quds Studio`, and custom Flutter+Quds apps).
enum QudsCameraMode {
  chase(
    id: 'chase',
    labelAr: 'مطاردة',
    labelEn: 'Chase',
    descAr: 'كاميرا مطاردة خلفية متوازنة',
    descEn: 'Balanced rear chase camera',
    icon: Icons.flight_rounded,
    offsetY: 0.0,
    offsetZ: 0.0,
    fovDelta: 0.0,
  ),
  cockpit(
    id: 'cockpit',
    labelAr: 'قمرة',
    labelEn: 'Cockpit',
    descAr: 'منظور قريب غامر وسريع الإحساس',
    descEn: 'Immersive low close-up view',
    icon: Icons.speed_rounded,
    offsetY: -1.4,
    offsetZ: 3.4,
    fovDelta: 7.0,
  ),
  action(
    id: 'action',
    labelAr: 'حركة',
    labelEn: 'Action',
    descAr: 'زاوية منخفضة مائلة مع الانعطاف',
    descEn: 'Dynamic low-angle banking view',
    icon: Icons.bolt_rounded,
    offsetY: -0.95,
    offsetZ: 1.8,
    fovDelta: 5.0,
  ),
  wide(
    id: 'wide',
    labelAr: 'واسعة',
    labelEn: 'Wide',
    descAr: 'بانوراما واسعة لقراءة العالم مبكرًا',
    descEn: 'Wide panoramic horizon overview',
    icon: Icons.panorama_wide_angle_rounded,
    offsetY: 1.5,
    offsetZ: -3.0,
    fovDelta: -2.0,
  ),
  topDown(
    id: 'topdown',
    labelAr: 'علوية',
    labelEn: 'Top-Down',
    descAr: 'رؤية تكتيكية علوية كاملة للمسارات',
    descEn: 'Tactical overhead lane view',
    icon: Icons.radar_rounded,
    offsetY: 7.6,
    offsetZ: -1.2,
    fovDelta: -5.0,
  ),
  cinematic(
    id: 'cinematic',
    labelAr: 'سينمائية',
    labelEn: 'Cinematic',
    descAr: 'زاوية متحركة سينمائية تستعرض العالم',
    descEn: 'Sweeping orbital showcase camera',
    icon: Icons.movie_filter_rounded,
    offsetY: 0.65,
    offsetZ: -1.1,
    fovDelta: 2.0,
  );

  const QudsCameraMode({
    required this.id,
    required this.labelAr,
    required this.labelEn,
    required this.descAr,
    required this.descEn,
    required this.icon,
    required this.offsetY,
    required this.offsetZ,
    required this.fovDelta,
  });

  final String id;
  final String labelAr;
  final String labelEn;
  final String descAr;
  final String descEn;
  final IconData icon;
  final double offsetY;
  final double offsetZ;
  final double fovDelta;

  String label({bool isArabic = true}) => isArabic ? labelAr : labelEn;
  String description({bool isArabic = true}) => isArabic ? descAr : descEn;

  static QudsCameraMode fromId(String? id) {
    final norm = (id ?? '').trim().toLowerCase();
    for (final m in QudsCameraMode.values) {
      if (m.id == norm || m.name.toLowerCase() == norm) return m;
    }
    return QudsCameraMode.chase;
  }
}

/// Reusable stateful 3D camera controller for any `quds_game_flutter` game.
///
/// Manages preset modes ([QudsCameraMode]), smooth spring-damped transitions,
/// user zoom/orbit overrides, and optional scene transformation when a `.quds`
/// game doesn't manually drive `s.cameraRig(...)`.
class QudsCameraController extends ChangeNotifier {
  QudsCameraController({
    QudsCameraMode initialMode = QudsCameraMode.chase,
    double initialZoom = 1.0,
    double smooth = 8.5,
  })  : _mode = initialMode,
        _zoom = initialZoom.clamp(0.65, 1.55),
        _smooth = smooth.clamp(1.0, 25.0);

  QudsCameraMode _mode;
  double _zoom;
  double _orbitYaw = 0.0;
  double _orbitPitch = 0.0;
  final double _smooth;

  double _curOffY = 0.0;
  double _curOffZ = 0.0;
  double _curFov = 0.0;
  double _curZoom = 1.0;

  QudsCameraMode get mode => _mode;
  double get zoom => _zoom;
  double get orbitYaw => _orbitYaw;
  double get orbitPitch => _orbitPitch;

  void setMode(QudsCameraMode next) {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
  }

  void setModeById(String id) => setMode(QudsCameraMode.fromId(id));

  QudsCameraMode cycleMode() {
    final values = QudsCameraMode.values;
    final next = values[(_mode.index + 1) % values.length];
    setMode(next);
    return next;
  }

  void setZoom(double value) {
    final clamped = value.clamp(0.65, 1.55);
    if ((_zoom - clamped).abs() < 0.001) return;
    _zoom = clamped;
    notifyListeners();
  }

  void adjustOrbit({double dYaw = 0.0, double dPitch = 0.0}) {
    _orbitYaw = (_orbitYaw + dYaw).clamp(-0.75, 0.75);
    _orbitPitch = (_orbitPitch + dPitch).clamp(-0.35, 0.45);
    notifyListeners();
  }

  void resetAdjustments() {
    _zoom = 1.0;
    _orbitYaw = 0.0;
    _orbitPitch = 0.0;
    notifyListeners();
  }

  /// Applies this controller's smooth preset/zoom/orbit modifiers to [base].
  QudsCamera3D applyTo(
    QudsCamera3D base, {
    double dt = 1.0 / 60.0,
    double animTime = 0.0,
    bool applyModeOffset = true,
  }) {
    final alpha =
        (1.0 - math.exp(-_smooth * dt.clamp(0.001, 0.1))).clamp(0.02, 1.0);
    final targetOffY = applyModeOffset ? _mode.offsetY : 0.0;
    final targetOffZ = applyModeOffset ? _mode.offsetZ : 0.0;
    final targetFov = applyModeOffset ? _mode.fovDelta : 0.0;

    _curOffY += (targetOffY - _curOffY) * alpha;
    _curOffZ += (targetOffZ - _curOffZ) * alpha;
    _curFov += (targetFov - _curFov) * alpha;
    _curZoom += (_zoom - _curZoom) * alpha;

    var x = base.x;
    var y = base.y + _curOffY;
    var z = base.z + _curOffZ;
    if (applyModeOffset && _mode == QudsCameraMode.cinematic) {
      x += math.sin(animTime * 0.65) * 3.4;
      y += math.cos(animTime * 0.45) * 0.6;
    }

    // Apply zoom & manual orbit around the look target
    final dx = (x - base.tx) * _curZoom;
    final dy = (y - base.ty) * _curZoom;
    final dz = (z - base.tz) * _curZoom;
    final cosY = math.cos(_orbitYaw);
    final sinY = math.sin(_orbitYaw);
    final rx = dx * cosY - dz * sinY;
    final rz = dx * sinY + dz * cosY;
    final ry = dy + _orbitPitch * 6.0;

    return QudsCamera3D(
      x: base.tx + rx,
      y: base.ty + ry,
      z: base.tz + rz,
      tx: base.tx,
      ty: base.ty,
      tz: base.tz,
      ux: base.ux,
      uy: base.uy,
      uz: base.uz,
      fov: (base.fov + _curFov).clamp(28.0, 105.0),
      near: base.near,
      far: base.far,
    );
  }
}

/// Reusable modal camera selector sheet that any `quds_game_flutter` game can
/// open to let players pick a cinematic camera angle & zoom level.
class QudsCameraSelectorSheet extends StatelessWidget {
  const QudsCameraSelectorSheet({
    super.key,
    required this.controller,
    this.isArabic = true,
    this.accentColor = const Color(0xFF38BDF8),
    this.onModeSelected,
  });

  final QudsCameraController controller;
  final bool isArabic;
  final Color accentColor;
  final ValueChanged<QudsCameraMode>? onModeSelected;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Directionality(
          textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Container(
            key: const Key('quds_camera_selector_sheet'),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            decoration: BoxDecoration(
              color: const Color(0xFF070E20),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border(
                top: BorderSide(
                    color: accentColor.withValues(alpha: 0.55), width: 1.4),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.videocam_rounded, color: accentColor, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isArabic
                            ? 'إعدادات الكاميرا السينمائية'
                            : 'Cinematic Camera Options',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: controller.resetAdjustments,
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: Text(isArabic ? 'إعادة ضبط' : 'Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in QudsCameraMode.values)
                      _CameraModeTile(
                        mode: m,
                        selected: controller.mode == m,
                        isArabic: isArabic,
                        accentColor: accentColor,
                        onTap: () {
                          controller.setMode(m);
                          onModeSelected?.call(m);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      isArabic ? 'التقريب / البعد' : 'Camera Distance',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: controller.zoom,
                        min: 0.65,
                        max: 1.55,
                        activeColor: accentColor,
                        onChanged: controller.setZoom,
                      ),
                    ),
                    Text(
                      '${(controller.zoom * 100).round()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CameraModeTile extends StatelessWidget {
  const _CameraModeTile({
    required this.mode,
    required this.selected,
    required this.isArabic,
    required this.accentColor,
    required this.onTap,
  });

  final QudsCameraMode mode;
  final bool selected;
  final bool isArabic;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('cam_mode_${mode.id}'),
      onTap: onTap,
      child: Container(
        width: 106,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.24)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accentColor : Colors.white24,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(mode.icon,
                color: selected ? accentColor : Colors.white70, size: 22),
            const SizedBox(height: 4),
            Text(
              mode.label(isArabic: isArabic),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
