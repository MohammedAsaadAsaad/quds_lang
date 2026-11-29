/// Native Flutter multi-screen application renderer for Quds [QudsAppOutput].
///
/// Renders complete multi-screen mobile/desktop applications driven 100% by
/// Quds code running inside the embedded interpreter:
/// - Animated route transitions + native Back stack
/// - Material 3 Bottom NavigationBar with live numeric badges (e.g. Cart count)
/// - Hero banners, KPI stats grids, image-backed cards (`quds:assets` BMPs),
///   interactive filter chips, text inputs, switches, progress bars, alerts,
///   and primary/tonal/danger action buttons.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

typedef QudsAppEventCallback = void Function({
  required String id,
  required String action,
  Object? value,
  String? navTo,
  String? navParam,
  bool isBack,
  bool isTab,
});

class QudsMultiScreenAppView extends StatelessWidget {
  const QudsMultiScreenAppView({
    super.key,
    required this.screen,
    required this.isDark,
    required this.isArabic,
    required this.onEvent,
    this.workspace,
    this.embeddedInStudio = false,
  });

  final QudsAppOutput screen;
  final bool isDark;
  final bool isArabic;
  final QudsAppEventCallback onEvent;
  final QudsWorkspace? workspace;
  final bool embeddedInStudio;

  Color _parseHex(String? raw, Color fallback) {
    if (raw == null || raw.isEmpty) return fallback;
    final clean = raw.replaceFirst('#', '').trim();
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }

  IconData _mapIcon(String? name) => switch (name) {
        'home' => Icons.home_rounded,
        'store' || 'shop' || 'catalog' => Icons.storefront_rounded,
        'cart' || 'bag' => Icons.shopping_cart_rounded,
        'receipt' || 'orders' => Icons.receipt_long_rounded,
        'settings' => Icons.settings_rounded,
        'doctor' || 'medical' => Icons.medical_services_rounded,
        'people' || 'patients' || 'users' => Icons.groups_rounded,
        'book' || 'protocols' || 'guide' => Icons.menu_book_rounded,
        'shield' || 'security' => Icons.verified_user_rounded,
        'rocket' || 'codepush' || 'deploy' => Icons.rocket_launch_rounded,
        'lab' || 'science' => Icons.biotech_rounded,
        'pill' || 'pharma' => Icons.medication_rounded,
        'alert' || 'emergency' => Icons.emergency_rounded,
        'calendar' || 'booking' => Icons.calendar_month_rounded,
        'heart' || 'vitals' => Icons.monitor_heart_rounded,
        'dashboard' => Icons.dashboard_rounded,
        'check' => Icons.check_circle_rounded,
        'add' => Icons.add_rounded,
        'back' => Icons.arrow_back_rounded,
        'star' => Icons.star_rounded,
        'wallet' => Icons.account_balance_wallet_rounded,
        'bolt' => Icons.bolt_rounded,
        _ => Icons.apps_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final accent = _parseHex(screen.accentColor, const Color(0xFF38BDF8));
    final bg = isDark ? const Color(0xFF070D1B) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderCol =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final fg = isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final subFg = fg.withValues(alpha: 0.68);

    final activeTabIndex = screen.tabs.indexWhere(
      (t) => '${t['id']}' == screen.route,
    );

    final bodyList = ListView.separated(
      key: ValueKey('app_route_${screen.route}_${screen.routeParam}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: screen.blocks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) => _buildBlock(
        ctx,
        screen.blocks[i],
        accent: accent,
        cardBg: cardBg,
        borderCol: borderCol,
        fg: fg,
        subFg: subFg,
      ),
    );

    return Container(
      key: const Key('quds_multiscreen_app_view'),
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // In-App Screen Navigation Header (shows Back button when deep in stack!)
          if (screen.canBack || embeddedInStudio)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(bottom: BorderSide(color: borderCol)),
              ),
              child: Row(
                children: [
                  if (screen.canBack)
                    IconButton(
                      key: const Key('app_nav_back_btn'),
                      visualDensity: VisualDensity.compact,
                      tooltip: isArabic ? 'رجوع' : 'Back',
                      icon: Icon(
                        isArabic
                            ? Icons.arrow_forward_ios_rounded
                            : Icons.arrow_back_ios_new_rounded,
                        size: 16,
                        color: accent,
                      ),
                      onPressed: () => onEvent(
                        id: '__back',
                        action: 'back',
                        isBack: true,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      screen.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '/${screen.route}',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Animated Screen Body
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: bodyList,
            ),
          ),

          // Native Material 3 Bottom NavigationBar driven 100% by Quds tabs!
          if (screen.tabs.length >= 2)
            Container(
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderCol)),
              ),
              child: NavigationBar(
                key: const Key('quds_app_bottom_nav'),
                height: 60,
                backgroundColor: cardBg,
                indicatorColor: accent.withValues(alpha: 0.18),
                selectedIndex: activeTabIndex >= 0 ? activeTabIndex : 0,
                onDestinationSelected: (idx) {
                  final tab = screen.tabs[idx];
                  final tabId = '${tab['id']}';
                  onEvent(
                    id: 'tab_$tabId',
                    action: 'tab',
                    navTo: tabId,
                    isTab: true,
                  );
                },
                destinations: [
                  for (final tab in screen.tabs)
                    NavigationDestination(
                      key: Key('app_tab_${tab['id']}'),
                      icon: _buildTabIcon(
                        _mapIcon(tab['icon']?.toString()),
                        tab['badge'],
                        accent,
                        selected: false,
                      ),
                      selectedIcon: _buildTabIcon(
                        _mapIcon(tab['icon']?.toString()),
                        tab['badge'],
                        accent,
                        selected: true,
                      ),
                      label: '${tab['label'] ?? tab['id']}',
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabIcon(
    IconData icon,
    Object? badgeVal,
    Color accent, {
    required bool selected,
  }) {
    final badgeText = switch (badgeVal) {
      num n when n > 0 => '${n.toInt()}',
      String s when s.trim().isNotEmpty && s.trim() != '0' => s.trim(),
      _ => '',
    };
    final iconWidget = Icon(icon, color: selected ? accent : null, size: 22);
    if (badgeText.isEmpty) return iconWidget;
    return Badge(
      backgroundColor: const Color(0xFFEF4444),
      label: Text(
        badgeText,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
      ),
      child: iconWidget,
    );
  }

  Widget _buildBlock(
    BuildContext context,
    Map<String, Object?> b, {
    required Color accent,
    required Color cardBg,
    required Color borderCol,
    required Color fg,
    required Color subFg,
  }) {
    final type = '${b['type']}';
    switch (type) {
      case 'hero':
        final col = _parseHex(b['color']?.toString(), accent);
        final assetPath = b['imageAsset']?.toString();
        final bytes =
            assetPath != null ? workspace?.readAssetBytes(assetPath) : null;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                col.withValues(alpha: isDark ? 0.30 : 0.18),
                cardBg,
              ],
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: col.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (b['badge'] != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: col.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${b['badge']}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: col,
                              ),
                            ),
                          ),
                        Text(
                          '${b['title'] ?? ''}',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                        if (b['subtitle'] != null &&
                            '${b['subtitle']}'.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${b['subtitle']}',
                            style: TextStyle(fontSize: 12.5, color: subFg),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (bytes != null) ...[
                    const SizedBox(width: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        Uint8List.fromList(bytes),
                        width: 72,
                        height: 54,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.none,
                      ),
                    ),
                  ],
                ],
              ),
              if (b['actionLabel'] != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton(
                    key: Key('app_hero_action_${b['actionId'] ?? b['navTo']}'),
                    style: FilledButton.styleFrom(
                      backgroundColor: col,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => onEvent(
                      id: '${b['actionId'] ?? b['navTo'] ?? 'hero'}',
                      action: 'tap',
                      navTo: b['navTo']?.toString(),
                      navParam: b['navParam']?.toString(),
                    ),
                    child: Text(
                      '${b['actionLabel']}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

      case 'stats':
        final items = (b['items'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, Object?>())
            .toList();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final it in items)
              Container(
                constraints: const BoxConstraints(minWidth: 104),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${it['label'] ?? ''}',
                      style: TextStyle(fontSize: 10.5, color: subFg),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${it['value'] ?? ''}',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _parseHex(it['color']?.toString(), accent),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );

      case 'section':
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${b['title'] ?? ''}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
              if (b['subtitle'] != null)
                Text(
                  '${b['subtitle']}',
                  style: TextStyle(fontSize: 11.5, color: subFg),
                ),
            ],
          ),
        );

      case 'card':
        final cardId = '${b['id'] ?? ''}';
        final col = _parseHex(b['color']?.toString(), accent);
        final assetPath = b['imageAsset']?.toString();
        final bytes =
            assetPath != null ? workspace?.readAssetBytes(assetPath) : null;
        final navTo = b['navTo']?.toString();
        final navParam = b['navParam']?.toString();
        final tappable = navTo != null && navTo.isNotEmpty;
        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: Key('app_card_$cardId'),
            borderRadius: BorderRadius.circular(12),
            onTap: tappable
                ? () => onEvent(
                      id: cardId,
                      action: 'card_tap',
                      navTo: navTo,
                      navParam: navParam,
                    )
                : null,
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderCol),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (bytes != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            Uint8List.fromList(bytes),
                            width: 56,
                            height: 44,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${b['title'] ?? ''}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                ),
                                if (b['trailing'] != null)
                                  Text(
                                    '${b['trailing']}',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: col,
                                    ),
                                  ),
                              ],
                            ),
                            if (b['subtitle'] != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                '${b['subtitle']}',
                                style: TextStyle(fontSize: 11.5, color: subFg),
                              ),
                            ],
                            if (b['badge'] != null) ...[
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: col.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${b['badge']}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: col,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (tappable)
                        Icon(
                          isArabic
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded,
                          size: 18,
                          color: subFg,
                        ),
                    ],
                  ),
                  if (b['actionLabel'] != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton.tonal(
                        key: Key('app_card_btn_${b['actionId'] ?? cardId}'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                        ),
                        onPressed: () => onEvent(
                          id: '${b['actionId'] ?? cardId}',
                          action: 'tap',
                        ),
                        child: Text(
                          '${b['actionLabel']}',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );

      case 'button':
        final btnId = '${b['id'] ?? ''}';
        final rawStyle = b['style']?.toString();
        final style = (rawStyle != null && rawStyle.isNotEmpty)
            ? rawStyle
            : (b['primary'] == false ? 'tonal' : 'primary');
        final btnColor = _parseHex(b['color']?.toString(), accent);
        final rawLabel = (b['label'] ?? b['text'] ?? b['title'])?.toString();
        final labelText =
            (rawLabel != null && rawLabel.trim().isNotEmpty) ? rawLabel : btnId;
        void onPressed() => onEvent(
              id: btnId,
              action: 'tap',
              navTo: b['navTo']?.toString(),
              navParam: b['navParam']?.toString(),
            );
        final label = Text(
          labelText,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        );
        if (style == 'outline') {
          return OutlinedButton(
            key: Key('app_btn_$btnId'),
            style: OutlinedButton.styleFrom(
              foregroundColor: btnColor,
              side: BorderSide(color: btnColor.withValues(alpha: 0.7)),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            ),
            onPressed: onPressed,
            child: label,
          );
        }
        if (style == 'tonal') {
          return FilledButton.tonal(
            key: Key('app_btn_$btnId'),
            style: FilledButton.styleFrom(
              backgroundColor: btnColor.withValues(alpha: isDark ? 0.22 : 0.14),
              foregroundColor: isDark ? Colors.white : btnColor,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            ),
            onPressed: onPressed,
            child: label,
          );
        }
        return FilledButton(
          key: Key('app_btn_$btnId'),
          style: FilledButton.styleFrom(
            backgroundColor:
                style == 'danger' ? const Color(0xFFEF4444) : btnColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          ),
          onPressed: onPressed,
          child: label,
        );

      case 'rowButtons':
        final items = (b['items'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, Object?>())
            .toList();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final it in items)
              () {
                final itId = '${it['id'] ?? ''}';
                final rawLbl =
                    (it['label'] ?? it['text'] ?? it['title'])?.toString();
                final itLabel = (rawLbl != null && rawLbl.trim().isNotEmpty)
                    ? rawLbl
                    : itId;
                final itColor = _parseHex(it['color']?.toString(), accent);
                final isDanger = it['style'] == 'danger';
                final isPrimary =
                    it['style'] == 'primary' || it['primary'] == true;
                final bgCol = isDanger
                    ? const Color(0xFFEF4444).withValues(alpha: 0.20)
                    : isPrimary
                        ? itColor.withValues(alpha: isDark ? 0.28 : 0.18)
                        : itColor.withValues(alpha: isDark ? 0.14 : 0.10);
                return FilledButton.tonal(
                  key: Key('app_btn_$itId'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: bgCol,
                    foregroundColor: isDark ? Colors.white : itColor,
                    side: BorderSide(
                      color: (isDanger ? const Color(0xFFEF4444) : itColor)
                          .withValues(alpha: isPrimary ? 0.55 : 0.30),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                  ),
                  onPressed: () => onEvent(
                    id: itId,
                    action: 'tap',
                    navTo: it['navTo']?.toString(),
                    navParam: it['navParam']?.toString(),
                  ),
                  child: Text(
                    itLabel,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                );
              }(),
          ],
        );

      case 'chips':
        final chipId = '${b['id'] ?? ''}';
        final options =
            (b['options'] as List? ?? const []).map((e) => '$e').toList();
        final selected = '${b['selected'] ?? ''}';
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final opt in options)
              ChoiceChip(
                key: Key('app_chip_${chipId}_$opt'),
                label: Text(opt, style: const TextStyle(fontSize: 12)),
                selected: opt == selected,
                selectedColor: accent.withValues(alpha: 0.24),
                onSelected: (_) => onEvent(
                  id: chipId,
                  action: 'chip',
                  value: opt,
                ),
              ),
          ],
        );

      case 'input':
        return _QudsAppTextField(
          key: ValueKey('app_input_${b['id']}'),
          id: '${b['id'] ?? ''}',
          label: '${b['label'] ?? ''}',
          initialValue: '${b['value'] ?? ''}',
          placeholder: b['placeholder']?.toString(),
          isDark: isDark,
          onSubmitted: (val) => onEvent(
            id: '${b['id'] ?? ''}',
            action: 'input',
            value: val,
          ),
        );

      case 'toggle':
        final id = '${b['id'] ?? ''}';
        final val = b['value'] == true;
        return Material(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderCol),
          ),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            key: Key('app_toggle_$id'),
            dense: true,
            title: Text(
              '${b['label'] ?? id}',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: fg),
            ),
            subtitle: b['subtitle'] != null
                ? Text('${b['subtitle']}',
                    style: TextStyle(fontSize: 11, color: subFg))
                : null,
            value: val,
            activeThumbColor: accent,
            onChanged: (next) => onEvent(
              id: id,
              action: 'toggle',
              value: next,
            ),
          ),
        );

      case 'progress':
        final col = _parseHex(b['color']?.toString(), accent);
        final v = ((b['value'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
        return Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${b['label'] ?? ''}',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: fg),
                    ),
                  ),
                  if (b['trailing'] != null)
                    Text(
                      '${b['trailing']}',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: col,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 7,
                  color: col,
                  backgroundColor: borderCol,
                ),
              ),
            ],
          ),
        );

      case 'alert':
        final tone = '${b['tone'] ?? 'info'}';
        final col = switch (tone) {
          'success' => const Color(0xFF10B981),
          'warning' => const Color(0xFFF59E0B),
          'error' => const Color(0xFFEF4444),
          _ => accent,
        };
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: col.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: col.withValues(alpha: 0.45)),
          ),
          child: Text(
            '${b['text'] ?? ''}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : col,
            ),
          ),
        );

      case 'divider':
        return Divider(color: borderCol, height: 10);

      default:
        return const SizedBox.shrink();
    }
  }
}

class _QudsAppTextField extends StatefulWidget {
  const _QudsAppTextField({
    super.key,
    required this.id,
    required this.label,
    required this.initialValue,
    required this.isDark,
    required this.onSubmitted,
    this.placeholder,
  });

  final String id;
  final String label;
  final String initialValue;
  final String? placeholder;
  final bool isDark;
  final ValueChanged<String> onSubmitted;

  @override
  State<_QudsAppTextField> createState() => _QudsAppTextFieldState();
}

class _QudsAppTextFieldState extends State<_QudsAppTextField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant _QudsAppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue &&
        _ctrl.text != widget.initialValue) {
      _ctrl.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: Key('app_textfield_${widget.id}'),
      controller: _ctrl,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.placeholder,
        isDense: true,
        filled: true,
        fillColor: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        suffixIcon: IconButton(
          key: Key('app_input_apply_${widget.id}'),
          icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
          onPressed: () => widget.onSubmitted(_ctrl.text),
        ),
      ),
      onSubmitted: widget.onSubmitted,
    );
  }
}
