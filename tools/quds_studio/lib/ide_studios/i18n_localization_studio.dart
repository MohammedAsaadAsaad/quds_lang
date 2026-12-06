/// Multi-language i18n and localization manager (AR / EN / FR) with missing-key scanner.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import 'studio_ui_helpers.dart';

// =============================================================================
// #6 — i18n & Localization Manager (AR / EN / FR Matrix + Missing Key Scanner)
// =============================================================================

class QudsI18nEntry {
  QudsI18nEntry({
    required this.key,
    required this.ar,
    required this.en,
    required this.fr,
  });

  final String key;
  String ar;
  String en;
  String fr;

  bool get hasMissing =>
      ar.trim().isEmpty || en.trim().isEmpty || fr.trim().isEmpty;
}

/// Exports one locale map (`ar` / `en` / `fr`) as pretty-printed JSON.
String exportI18nLocaleJson(List<QudsI18nEntry> entries, String locale) {
  final map = <String, String>{};
  for (final e in entries) {
    map[e.key] = locale == 'ar' ? e.ar : (locale == 'fr' ? e.fr : e.en);
  }
  return const JsonEncoder.withIndent('  ').convert(map);
}

class QudsI18nManagerStudioWidget extends StatefulWidget {
  const QudsI18nManagerStudioWidget({
    super.key,
    required this.arabic,
    required this.isDark,
    required this.onExportLocale,
    required this.onClose,
  });

  final bool arabic;
  final bool isDark;
  final void Function(String fileName, String json) onExportLocale;
  final VoidCallback onClose;

  @override
  State<QudsI18nManagerStudioWidget> createState() =>
      _QudsI18nManagerStudioWidgetState();
}

class _QudsI18nManagerStudioWidgetState
    extends State<QudsI18nManagerStudioWidget> {
  final List<QudsI18nEntry> _entries = [
    QudsI18nEntry(
      key: 'app.title',
      ar: 'بوابة قدس الذكية',
      en: 'Quds Smart Portal',
      fr: 'Portail Intelligent Quds',
    ),
    QudsI18nEntry(
      key: 'auth.login',
      ar: 'تسجيل الدخول',
      en: 'Sign In',
      fr: 'Connexion',
    ),
    QudsI18nEntry(
      key: 'dashboard.welcome',
      ar: 'مرحباً بك في لوحة التحكم',
      en: 'Welcome to Dashboard',
      fr: 'Bienvenue sur le tableau',
    ),
    QudsI18nEntry(
      key: 'invoice.pay_now',
      ar: 'ادفع الفاتورة الآن',
      en: 'Pay Invoice Now',
      fr: '',
    ),
    QudsI18nEntry(
      key: 'settings.theme',
      ar: 'المظهر واللغة',
      en: 'Theme & Language',
      fr: 'Thème et Langue',
    ),
  ];
  bool _missingOnly = false;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF0F141D) : const Color(0xFFF8FAFC);
    final panel =
        widget.isDark ? const Color(0xFF161D2A) : const Color(0xFFFFFFFF);
    final border =
        widget.isDark ? const Color(0xFF283449) : const Color(0xFFDCE3EE);
    final text =
        widget.isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1E293B);
    final muted =
        widget.isDark ? const Color(0xFF8B949E) : const Color(0xFF64748B);

    final totalCells = _entries.length * 3;
    final filledCells = _entries.fold<int>(
      0,
      (acc, e) =>
          acc +
          (e.ar.isNotEmpty ? 1 : 0) +
          (e.en.isNotEmpty ? 1 : 0) +
          (e.fr.isNotEmpty ? 1 : 0),
    );
    final pct =
        totalCells == 0 ? 100 : ((filledCells * 100) / totalCells).round();
    final visible =
        _missingOnly ? _entries.where((e) => e.hasMissing).toList() : _entries;

    return Material(
      key: const Key('ide_i18n_studio_view'),
      color: bg,
      child: Column(
        children: [
          studioHeaderBar(
            icon: Icons.translate_rounded,
            accent: const Color(0xFFF59E0B),
            title: widget.arabic
                ? 'استوديو الترجمة وتعدد اللغات (i18n AR / EN / FR — اكتمال $pct%)'
                : 'i18n & Localization Manager ($pct% complete)',
            panel: panel,
            border: border,
            text: text,
            muted: muted,
            onClose: widget.onClose,
            actions: [
              FilterChip(
                selected: _missingOnly,
                label: Text(widget.arabic ? 'الناقصة فقط' : 'Missing Only',
                    style: const TextStyle(fontSize: 11)),
                onSelected: (v) => setState(() => _missingOnly = v),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const Key('ide_i18n_export_btn'),
                onPressed: () {
                  widget.onExportLocale(
                    'locales/ar.json',
                    exportI18nLocaleJson(_entries, 'ar'),
                  );
                  setState(() => _status = widget.arabic
                      ? '✓ تم تصدير locales/ar.json بنجاح (${_entries.length} مفتاح)'
                      : '✓ Exported locales/ar.json (${_entries.length} keys)');
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.download_rounded, size: 14),
                label: Text(
                    widget.arabic ? 'تصدير locales/*.json' : 'Export JSON',
                    style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          if (_status != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              child: Text(_status!,
                  style: const TextStyle(
                      color: Color(0xFF34D399),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _colHead('Key', 2, muted),
                      _colHead('العربية (AR)', 3, const Color(0xFF38BDF8)),
                      _colHead('English (EN)', 3, const Color(0xFF34D399)),
                      _colHead('Français (FR)', 3, const Color(0xFFA78BFA)),
                      _colHead(widget.arabic ? 'الحالة' : 'Status', 1, muted),
                    ],
                  ),
                  Divider(color: border),
                  Expanded(
                    child: ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (ctx, i) {
                        final e = visible[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 9),
                          decoration: BoxDecoration(
                            color: e.hasMissing
                                ? const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.09)
                                : Colors.black.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: e.hasMissing
                                  ? const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45)
                                  : border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(e.key,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11.5,
                                        color: Color(0xFF7DD3FC))),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(e.ar,
                                    style:
                                        TextStyle(color: text, fontSize: 12)),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(e.en,
                                    textDirection: TextDirection.ltr,
                                    style:
                                        TextStyle(color: text, fontSize: 12)),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  e.fr.isEmpty ? '⚠ Missing FR' : e.fr,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    color: e.fr.isEmpty
                                        ? const Color(0xFFFBBF24)
                                        : text,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 1,
                                child: Icon(
                                  e.hasMissing
                                      ? Icons.warning_amber_rounded
                                      : Icons.check_circle_rounded,
                                  size: 16,
                                  color: e.hasMissing
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFF34D399),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colHead(String label, int flex, Color color) => Expanded(
        flex: flex,
        child: Text(label,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w800, fontSize: 11.5)),
      );
}
