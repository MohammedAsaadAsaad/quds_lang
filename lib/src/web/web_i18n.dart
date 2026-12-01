/// Pure-Dart built-in internationalization (`i18n`) and localization manager for
/// Quds Web supporting `locales/<lang>.json` catalogs, `Accept-Language`
/// negotiation, RTL/LTR detection, and `{param}` interpolation.
library;

import 'dart:convert';

import 'web_types.dart';

/// Manages translation catalogs and per-request locale resolution.
class QudsWebI18n {
  QudsWebI18n({
    this.defaultLocale = 'en',
    this.cookieName = 'quds_lang',
  });

  final String defaultLocale;
  final String cookieName;
  final Map<String, Map<String, String>> _catalogs = {};

  static const Set<String> _rtlLanguages = {'ar', 'he', 'fa', 'ur', 'ps', 'ku'};

  /// Registers or merges key-value translations for [locale].
  void registerCatalog(String locale, Map<String, String> messages) {
    final norm = normalizeLocale(locale);
    _catalogs.putIfAbsent(norm, () => {}).addAll(messages);
  }

  /// Loads `locales/<lang>.json` files from [files] (replaces previous disk
  /// entries while keeping any programmatically added keys).
  void loadFromFileSource(QudsWebFileSource files,
      {String prefix = 'locales'}) {
    final paths = files.listFiles(prefix: prefix);
    for (final p in paths) {
      if (!p.toLowerCase().endsWith('.json')) continue;
      final entry = files.readFile(p);
      final text = entry?.textContent;
      if (text == null || text.trim().isEmpty) continue;
      final fileName = p.split('/').last;
      final lang = fileName.substring(0, fileName.length - 5);
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          final flat = <String, String>{};
          _flattenMap('', decoded, flat);
          registerCatalog(lang, flat);
        }
      } catch (_) {}
    }
  }

  List<String> get supportedLocales => _catalogs.keys.toList()..sort();

  /// Resolves the active locale for [request]:
  /// 1. `?lang=` query parameter
  /// 2. Cookie ([cookieName])
  /// 3. `Accept-Language` header (weighted q-values)
  /// 4. [defaultLocale]
  String resolveLocale(QudsWebRequest request) {
    final fromQuery = request.queryParams['lang'];
    if (fromQuery != null && fromQuery.trim().isNotEmpty) {
      return _matchSupported(fromQuery);
    }
    final fromCookie = request.cookies[cookieName];
    if (fromCookie != null && fromCookie.trim().isNotEmpty) {
      return _matchSupported(fromCookie);
    }
    final accept = request.header('accept-language');
    if (accept != null && accept.trim().isNotEmpty) {
      final parsed = parseAcceptLanguage(accept);
      for (final lang in parsed) {
        final matched = _tryMatchSupported(lang);
        if (matched != null) return matched;
      }
      if (parsed.isNotEmpty) {
        return normalizeLocale(parsed.first);
      }
    }
    return normalizeLocale(defaultLocale);
  }

  /// Returns `'rtl'` for right-to-left languages (Arabic, Hebrew, Persian, Urdu)
  /// and `'ltr'` otherwise.
  static String directionFor(String locale) {
    final primary = normalizeLocale(locale).split('-').first;
    return _rtlLanguages.contains(primary) ? 'rtl' : 'ltr';
  }

  static bool isRtl(String locale) => directionFor(locale) == 'rtl';

  /// Translates [key] for [locale] with optional `{param}` interpolation,
  /// falling back to [defaultLocale] and then [fallback] or [key].
  String translate(
    String locale,
    String key, {
    Map<String, Object?> params = const {},
    String? fallback,
  }) {
    final norm = normalizeLocale(locale);
    final primary = norm.split('-').first;
    final def = normalizeLocale(defaultLocale);

    var template = _catalogs[norm]?[key] ??
        _catalogs[primary]?[key] ??
        _catalogs[def]?[key] ??
        fallback ??
        key;

    if (params.isNotEmpty) {
      params.forEach((k, v) {
        template = template.replaceAll('{$k}', '${v ?? ''}');
      });
    }
    return template;
  }

  String _matchSupported(String raw) =>
      _tryMatchSupported(raw) ?? normalizeLocale(raw);

  String? _tryMatchSupported(String raw) {
    final norm = normalizeLocale(raw);
    if (_catalogs.containsKey(norm)) return norm;
    final primary = norm.split('-').first;
    if (_catalogs.containsKey(primary)) return primary;
    return null;
  }

  static String normalizeLocale(String raw) =>
      raw.trim().replaceAll('_', '-').toLowerCase();

  /// Parses `Accept-Language: ar-SA,ar;q=0.9,en-US;q=0.8,en;q=0.7` sorted by
  /// descending weight.
  static List<String> parseAcceptLanguage(String header) {
    final weighted = <(String, double)>[];
    for (final part in header.split(',')) {
      final segs = part.trim().split(';');
      if (segs.isEmpty) continue;
      final lang = segs.first.trim();
      if (lang.isEmpty || lang == '*') continue;
      var q = 1.0;
      for (final s in segs.skip(1)) {
        final t = s.trim().toLowerCase();
        if (t.startsWith('q=')) {
          q = double.tryParse(t.substring(2)) ?? 1.0;
        }
      }
      weighted.add((lang, q));
    }
    weighted.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final item in weighted) item.$1];
  }

  static void _flattenMap(
    String prefix,
    Map<dynamic, dynamic> src,
    Map<String, String> out,
  ) {
    src.forEach((k, v) {
      final fullKey = prefix.isEmpty ? '$k' : '$prefix.$k';
      if (v is Map) {
        _flattenMap(fullKey, v, out);
      } else {
        out[fullKey] = '${v ?? ''}';
      }
    });
  }
}
