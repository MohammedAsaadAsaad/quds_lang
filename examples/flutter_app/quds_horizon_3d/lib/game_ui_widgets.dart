import 'package:flutter/material.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

/// Builds bespoke AAA Sci-Fi Mobile Game widgets registered in [QudsSduiRenderer]
/// so `hud.quds` (`quds:ui`) controls the entire game intro, cockpit HUD,
/// ergonomic thumb controls, and mission debrief while rendering with console-grade
/// polish, crisp high-contrast Arabic/English typography, and zero clutter.
Map<String, QudsCustomWidgetBuilder> buildHorizonCustomWidgets({
  required bool isArabic,
  required String activeSlot,
  required double frameMs,
  required VoidCallback onToggleLanguage,
  required VoidCallback onOpenSource,
}) {
  return {
    'intro_screen': (context, props, dispatch) => _HorizonIntroScreen(
          props: props,
          isArabic: isArabic,
          activeSlot: activeSlot,
          dispatch: dispatch,
          onToggleLanguage: onToggleLanguage,
          onOpenSource: onOpenSource,
        ),
    'hud_bar': (context, props, dispatch) => _HorizonCockpitHud(
          props: props,
          dispatch: dispatch,
          onOpenSource: onOpenSource,
        ),
    'action_dock': (context, props, dispatch) => _HorizonActionDock(
          props: props,
          dispatch: dispatch,
        ),
    'game_over_modal': (context, props, dispatch) => _HorizonGameOverModal(
          props: props,
          dispatch: dispatch,
        ),
  };
}

Color _colorProp(Map<String, Object?> props, String key, int fallback) =>
    Color((props[key] as num?)?.toInt() ?? fallback);

double _numProp(Map<String, Object?> props, String key, double fallback) =>
    (props[key] as num?)?.toDouble() ?? fallback;

int _intProp(Map<String, Object?> props, String key, int fallback) =>
    (props[key] as num?)?.toInt() ?? fallback;

// =============================================================================
// 1. CINEMATIC AAA INTRO & HANGAR LOBBY SCREEN (driven by hud.quds)
// =============================================================================
class _HorizonIntroScreen extends StatelessWidget {
  const _HorizonIntroScreen({
    required this.props,
    required this.isArabic,
    required this.activeSlot,
    required this.dispatch,
    required this.onToggleLanguage,
    required this.onOpenSource,
  });

  final Map<String, Object?> props;
  final bool isArabic;
  final String activeSlot;
  final QudsSduiActionDispatcher dispatch;
  final VoidCallback onToggleLanguage;
  final VoidCallback onOpenSource;

  @override
  Widget build(BuildContext context) {
    final primary = _colorProp(props, 'primary', 0xFF06B6D4);
    final accent = _colorProp(props, 'accent', 0xFF14B8A6);
    final badge = '${props['badge'] ?? 'v1.0.0'}';
    final title = '${props['title'] ?? 'أفق القدس 3D'}';
    final subtitle = '${props['subtitle'] ?? ''}';
    final playLabel = '${props['playLabel'] ?? 'إقلاع للمهمة'}';
    final otaLabel = '${props['otaLabel'] ?? 'ترقية اللعبة عبر CodePush'}';
    final otaHint = '${props['otaHint'] ?? ''}';
    final rawStages = props['stages'] is List ? props['stages'] as List : const [];

    return Stack(
      fit: StackFit.expand,
      children: [
        // Full-bleed AAA Key Art Poster with rich dark cinematic vignette
        Image.asset(
          'assets/textures/splash_hero.jpg',
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.28, 0.56, 0.84, 1.0],
              colors: [
                const Color(0xD8020617),
                const Color(0x44020617),
                const Color(0x55020617),
                const Color(0xEC020617),
                const Color(0xFA020617),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Bar: Edition Badge + Live .quds + Language Toggle
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.75),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: primary,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(color: primary, blurRadius: 8),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  badge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _GlassCircleBtn(
                      key: const Key('intro_code_btn'),
                      icon: Icons.code_rounded,
                      tooltip: isArabic ? 'كود .quds الحي' : 'Live .quds',
                      onTap: onOpenSource,
                    ),
                    const SizedBox(width: 6),
                    _GlassCircleBtn(
                      key: const Key('intro_lang_btn'),
                      icon: Icons.translate_rounded,
                      tooltip: 'AR / EN',
                      onTap: onToggleLanguage,
                    ),
                  ],
                ),

                const Spacer(),

                // Game Emblem + Glowing Title
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(colors: [primary, accent]),
                      boxShadow: [
                        BoxShadow(
                          color: primary.withValues(alpha: 0.55),
                          blurRadius: 24,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(21),
                      child: Image.asset(
                        'assets/textures/hero_icon.jpg',
                        width: 78,
                        height: 78,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.4,
                    shadows: [
                      Shadow(color: primary.withValues(alpha: 0.85), blurRadius: 20),
                      const Shadow(color: Colors.black, blurRadius: 8),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Colors.white.withValues(alpha: 0.88),
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),

                // Interactive Stage Cards Strip
                SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: rawStages.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final item = rawStages[idx] is Map
                          ? rawStages[idx] as Map
                          : const {};
                      final id = (item['id'] as num?)?.toInt() ?? (idx + 1);
                      final name = '${item['name'] ?? ''}';
                      final unlocked = item['unlocked'] == true;
                      final col = Color(
                          (item['color'] as num?)?.toInt() ?? 0xFF06B6D4);

                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            if (unlocked) {
                              dispatch('level:$id');
                            } else {
                              dispatch('open_codepush');
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: unlocked
                                  ? col.withValues(alpha: 0.2)
                                  : Colors.white.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: unlocked
                                    ? col.withValues(alpha: 0.8)
                                    : Colors.white24,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              name,
                              style: TextStyle(
                                color: unlocked
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.72),
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Primary Glowing Launch CTA
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      colors: [primary, accent],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.5),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('intro_play_btn'),
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => dispatch('start'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.play_arrow_rounded,
                                color: Colors.white, size: 28),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                playLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Secondary Prominent CodePush OTA Upgrade CTA
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('intro_codepush_btn'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => dispatch('open_codepush'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0F172A),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.85),
                          width: 1.4,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.rocket_launch_rounded,
                              color: accent, size: 20),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              otaLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (otaHint.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    otaHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: 0.68),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 2. SLEEK TRANSLUCENT SCI-FI COCKPIT TOP HUD (driven by hud.quds)
// =============================================================================
class _HorizonCockpitHud extends StatelessWidget {
  const _HorizonCockpitHud({
    required this.props,
    required this.dispatch,
    required this.onOpenSource,
  });

  final Map<String, Object?> props;
  final QudsSduiActionDispatcher dispatch;
  final VoidCallback onOpenSource;

  @override
  Widget build(BuildContext context) {
    final primary = _colorProp(props, 'primary', 0xFF06B6D4);
    final accent = _colorProp(props, 'accent', 0xFF14B8A6);
    final version = '${props['version'] ?? 'v1.0'}';
    final stageText = '${props['stageText'] ?? ''}';
    final score = _intProp(props, 'score', 0);
    final scoreLabel = '${props['scoreLabel'] ?? 'النقاط'}';
    final hp = _numProp(props, 'hp', 100.0).clamp(0.0, 100.0);
    final shieldLabel = '${props['shieldLabel'] ?? 'الدرع'}';
    final hasNitro = props['hasNitro'] == true;
    final nitro = _numProp(props, 'nitro', 0.0).clamp(0.0, 100.0);
    final nitroLabel = '${props['nitroLabel'] ?? 'النيترو'}';
    final hasCombo = props['hasCombo'] == true;
    final combo = _intProp(props, 'combo', 1);
    final hasKills = props['hasKills'] == true;
    final kills = _intProp(props, 'kills', 0);
    final killsLabel = '${props['killsLabel'] ?? 'تدمير'}';
    final showUpdateDot = props['showUpdateDot'] == true;
    final activeStage = _intProp(props, 'stage', 1);
    final rawStages = props['stages'] is List ? props['stages'] as List : const [];

    final hpColor = hp > 55
        ? const Color(0xFF10B981)
        : (hp > 28 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Main Slim Cockpit Strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xBA040B1A),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: primary.withValues(alpha: 0.55),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primary.withValues(alpha: 0.18),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  // Score & Stage Readout
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: primary.withValues(alpha: 0.8)),
                              ),
                              child: Text(
                                version,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                stageText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$scoreLabel ',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  score.toString().padLeft(5, '0'),
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (hasCombo && combo > 1)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                      colors: [primary, accent]),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '×$combo',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            if (hasKills)
                              Text(
                                '💥 $kills $killsLabel',
                                style: const TextStyle(
                                  color: Color(0xFFF472B6),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Compact Corner Action Icons
                  _GlassCircleBtn(
                    key: const Key('hud_menu_btn'),
                    icon: Icons.home_rounded,
                    tooltip: 'Lobby',
                    onTap: () => dispatch('menu'),
                  ),
                  const SizedBox(width: 6),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _GlassCircleBtn(
                        key: const Key('hud_codepush_btn'),
                        icon: Icons.rocket_launch_rounded,
                        iconColor: accent,
                        borderColor: accent.withValues(alpha: 0.75),
                        tooltip: 'CodePush OTA',
                        onTap: () => dispatch('open_codepush'),
                      ),
                      if (showUpdateDot)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF59E0B),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  _GlassCircleBtn(
                    key: const Key('hud_code_btn'),
                    icon: Icons.code_rounded,
                    tooltip: '.quds',
                    onTap: onOpenSource,
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // High-Contrast Glowing Shield & Optional Nitro Gauges
              Row(
                children: [
                  Expanded(
                    child: _NeonGaugeBar(
                      label: '$shieldLabel ${hp.round()}%',
                      value: hp / 100.0,
                      color: hpColor,
                    ),
                  ),
                  if (hasNitro) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _NeonGaugeBar(
                        label: '$nitroLabel ⚡ ${nitro.round()}%',
                        value: nitro / 100.0,
                        color: primary,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        // Slim Floating Stage Picker Strip (appears automatically in CodePush v1.1+ & v1.2!)
        if (rawStages.isNotEmpty) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: rawStages.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final item =
                    rawStages[i] is Map ? rawStages[i] as Map : const {};
                final id = (item['id'] as num?)?.toInt() ?? (i + 1);
                final label = '${item['label'] ?? '$id'}';
                final selected = id == activeStage;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => dispatch('level:$id'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected
                            ? primary
                            : const Color(0xAA060E1F),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.85)
                              : primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight:
                              selected ? FontWeight.w900 : FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _NeonGaugeBar extends StatelessWidget {
  const _NeonGaugeBar({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            children: [
              Container(
                height: 7,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              FractionallySizedBox(
                widthFactor: value.clamp(0.0, 1.0),
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    boxShadow: [
                      BoxShadow(color: color.withValues(alpha: 0.8), blurRadius: 6),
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
}

// =============================================================================
// 3. ERGONOMIC AAA MOBILE THUMB CONTROLS (driven by hud.quds)
// =============================================================================
class _HorizonActionDock extends StatelessWidget {
  const _HorizonActionDock({
    required this.props,
    required this.dispatch,
  });

  final Map<String, Object?> props;
  final QudsSduiActionDispatcher dispatch;

  @override
  Widget build(BuildContext context) {
    final primary = _colorProp(props, 'primary', 0xFF06B6D4);
    final accent = _colorProp(props, 'accent', 0xFF14B8A6);
    final over = props['over'] == true;
    final hasTurbo = props['hasTurbo'] == true;
    final nitro = _numProp(props, 'nitro', 0.0);
    final boostActive = props['boostActive'] == true;
    final turboLabel = '${props['turboLabel'] ?? 'تيربو'}';
    final hasLaser = props['hasLaser'] == true;
    final laserLabel = '${props['laserLabel'] ?? 'ليزر'}';
    final upgradeLabel = '${props['upgradeLabel'] ?? 'ترقية OTA'}';

    // Always keep Left/Right spatial orientation consistent regardless of RTL!
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Left Thumb: Crisp Horizontal Steering Pod (never wraps!)
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0x99040B1A),
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: primary.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SteerThumbBtn(
                  icon: Icons.chevron_left_rounded,
                  color: primary,
                  onTap: () => dispatch('left'),
                ),
                const SizedBox(width: 8),
                _SteerThumbBtn(
                  icon: Icons.chevron_right_rounded,
                  color: primary,
                  onTap: () => dispatch('right'),
                ),
              ],
            ),
          ),

          // Right Thumb: Dynamic Weapon / Turbo / CodePush Action Triggers!
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!hasTurbo && !hasLaser)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('dock_codepush_btn'),
                    borderRadius: BorderRadius.circular(30),
                    onTap: () => dispatch('open_codepush'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [primary, accent]),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.45),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.rocket_launch_rounded,
                              color: Colors.white, size: 18),
                          const SizedBox(width: 7),
                          Text(
                            upgradeLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (hasTurbo)
                _CircularAbilityPad(
                  key: const Key('dock_turbo_btn'),
                  label: turboLabel,
                  icon: Icons.bolt_rounded,
                  color: const Color(0xFFF59E0B),
                  active: boostActive,
                  enabled: !over && nitro >= 22.0,
                  charge: (nitro / 100.0).clamp(0.0, 1.0),
                  onTap: () => dispatch('turbo'),
                ),
              if (hasLaser) ...[
                const SizedBox(width: 10),
                _CircularAbilityPad(
                  key: const Key('dock_laser_btn'),
                  label: laserLabel,
                  icon: Icons.local_fire_department_rounded,
                  color: const Color(0xFFEC4899),
                  active: false,
                  enabled: !over,
                  charge: 1.0,
                  onTap: () => dispatch('laser'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SteerThumbBtn extends StatelessWidget {
  const _SteerThumbBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.2),
            border: Border.all(color: color.withValues(alpha: 0.7), width: 1.4),
          ),
          child: Icon(icon, color: Colors.white, size: 34),
        ),
      ),
    );
  }
}

class _CircularAbilityPad extends StatelessWidget {
  const _CircularAbilityPad({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.active,
    required this.enabled,
    required this.charge,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool active;
  final bool enabled;
  final double charge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final opacity = enabled ? 1.0 : 0.4;
    return Opacity(
      opacity: opacity,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 68,
            height: 68,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 68,
                  height: 68,
                  child: CircularProgressIndicator(
                    value: charge,
                    strokeWidth: 3.5,
                    backgroundColor: Colors.white12,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        active ? Colors.white : color,
                        color.withValues(alpha: 0.65),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.55),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: Colors.white, size: 22),
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 4. DRAMATIC GLASSMORPHIC GAME OVER / MISSION DEBRIEF (driven by hud.quds)
// =============================================================================
class _HorizonGameOverModal extends StatelessWidget {
  const _HorizonGameOverModal({
    required this.props,
    required this.dispatch,
  });

  final Map<String, Object?> props;
  final QudsSduiActionDispatcher dispatch;

  @override
  Widget build(BuildContext context) {
    final primary = _colorProp(props, 'primary', 0xFF06B6D4);
    final accent = _colorProp(props, 'accent', 0xFF14B8A6);
    final title = '${props['title'] ?? 'انتهت المهمة'}';
    final subtitle = '${props['subtitle'] ?? ''}';
    final score = _intProp(props, 'score', 0);
    final kills = _intProp(props, 'kills', 0);
    final combo = _intProp(props, 'combo', 1);
    final hasCombat = props['hasCombatStats'] == true;
    final retryLabel = '${props['retryLabel'] ?? 'إعادة الإقلاع'}';
    final menuLabel = '${props['menuLabel'] ?? 'القائمة'}';
    final otaLabel = '${props['otaLabel'] ?? 'ترقية اللعبة عبر CodePush'}';

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xEE081022),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: primary.withValues(alpha: 0.75), width: 1.5),
        boxShadow: [
          BoxShadow(color: primary.withValues(alpha: 0.35), blurRadius: 30),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: primary.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _StatTile(value: '$score', label: 'SCORE', color: primary),
                if (hasCombat)
                  _StatTile(value: '×$combo', label: 'COMBO', color: accent),
                if (kills > 0)
                  _StatTile(
                      value: '$kills',
                      label: 'KILLS',
                      color: const Color(0xFFEC4899)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => dispatch('restart'),
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(retryLabel,
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => dispatch('menu'),
                  child: Text(menuLabel,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: accent, width: 1.4),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => dispatch('open_codepush'),
              icon: Icon(Icons.rocket_launch_rounded, color: accent, size: 18),
              label: Text(otaLabel,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _GlassCircleBtn extends StatelessWidget {
  const _GlassCircleBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor = Colors.white,
    this.borderColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color iconColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xAA0F172A),
              border: Border.all(
                color: borderColor ?? Colors.white.withValues(alpha: 0.22),
              ),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
        ),
      ),
    );
  }
}
