/// Unified file-based and static-asset router for Quds Web Engine.
///
/// Resolves:
/// 1. File-based routes under `routes/` (or project root when `routes/` is absent),
///    supporting `index.qhtml`/`index.quds`, `[id]` dynamic segments,
///    `[...slug]` catch-all segments, nested `_guard.quds`, and `_layout.qhtml`.
/// 2. Static assets under `public/` with MIME detection and path-traversal protection.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'env_loader.dart';
import 'web_config.dart';
import 'web_types.dart';

enum QudsFileMatchKind {
  qudsRoute,
  qhtmlTemplate,
  staticAsset,
}

class QudsFileRouteMatch {
  const QudsFileRouteMatch({
    required this.kind,
    required this.filePath,
    this.routeParams = const {},
    this.guards = const [],
    this.layouts = const [],
  });

  final QudsFileMatchKind kind;
  final String filePath;
  final Map<String, String> routeParams;

  /// Root-to-leaf list of `_guard.quds` files covering this route.
  final List<String> guards;

  /// Leaf-to-root list of `_layout.qhtml` files wrapping this template.
  final List<String> layouts;
}

class QudsWebRouter {
  const QudsWebRouter._();

  /// Resolves [requestPath] against [files] using [config].
  static QudsFileRouteMatch? resolveFileRoute(
    String requestPath,
    QudsWebFileSource files,
    QudsWebConfig config,
  ) {
    if (isProtectedWebPath(requestPath)) return null;

    final segments = requestPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(Uri.decodeComponent)
        .toList();

    final routesRoot = _detectRoutesRoot(files, config);
    final allFiles = files.listFiles();

    // 1. Dynamic / file-based route match inside routesRoot
    final routeMatch = _matchRouteFiles(
      segments: segments,
      routesRoot: routesRoot,
      allFiles: allFiles,
      apiOnly: config.mode == QudsWebMode.apiOnly,
    );
    if (routeMatch != null) {
      final guards = _collectMiddlewareAndGuards(
        routeMatch.filePath,
        routesRoot,
        files,
      );
      final layouts = config.mode == QudsWebMode.apiOnly
          ? const <String>[]
          : _collectAncestors(
              routeMatch.filePath,
              routesRoot,
              '_layout.qhtml',
              files,
              rootToLeaf: false,
            );
      return QudsFileRouteMatch(
        kind: routeMatch.kind,
        filePath: routeMatch.filePath,
        routeParams: routeMatch.routeParams,
        guards: guards,
        layouts: layouts,
      );
    }

    // 2. Static asset under `public/` (disabled in apiOnly mode)
    if (config.mode != QudsWebMode.apiOnly && segments.isNotEmpty) {
      final pubDir = config.publicDir.replaceAll(RegExp(r'^/+|/+$'), '');
      final relAsset = segments.join('/');
      final pubCandidate = pubDir.isEmpty ? relAsset : '$pubDir/$relAsset';
      if (!isProtectedWebPath(relAsset) && files.exists(pubCandidate)) {
        return QudsFileRouteMatch(
          kind: QudsFileMatchKind.staticAsset,
          filePath: pubCandidate,
        );
      }
    }

    return null;
  }

  /// Resolves a public static asset path for `web.asset("/css/app.css")`.
  static String? resolvePublicAssetFile(
    String rawAssetPath,
    QudsWebFileSource files,
    QudsWebConfig config,
  ) {
    final clean =
        rawAssetPath.split('?').first.replaceFirst(RegExp(r'^/+'), '');
    if (clean.isEmpty || isProtectedWebPath(clean)) return null;
    final pubDir = config.publicDir.replaceAll(RegExp(r'^/+|/+$'), '');
    final candidate = pubDir.isEmpty ? clean : '$pubDir/$clean';
    if (files.exists(candidate)) return candidate;
    return null;
  }

  static String _detectRoutesRoot(
    QudsWebFileSource files,
    QudsWebConfig config,
  ) {
    if (config.routesDir != null) {
      return config.routesDir!.replaceAll(RegExp(r'^/+|/+$'), '');
    }
    if (files.listFiles(prefix: 'app').isNotEmpty) {
      return 'app';
    }
    if (files.listFiles(prefix: 'routes').isNotEmpty) {
      return 'routes';
    }
    return '';
  }

  static QudsFileRouteMatch? _matchRouteFiles({
    required List<String> segments,
    required String routesRoot,
    required List<String> allFiles,
    required bool apiOnly,
  }) {
    final candidates = <_RouteCandidate>[];
    final prefixWithSlash = routesRoot.isEmpty ? '' : '$routesRoot/';

    for (final file in allFiles) {
      if (prefixWithSlash.isNotEmpty && !file.startsWith(prefixWithSlash)) {
        continue;
      }
      final rel = prefixWithSlash.isEmpty
          ? file
          : file.substring(prefixWithSlash.length);

      // Ignore root-level reserved files when routesRoot is ''
      if (routesRoot.isEmpty) {
        final top = rel.split('/').first.toLowerCase();
        if (const {
          'public',
          'lib',
          'plugins',
          'native',
          'bin',
          'routes.quds',
          'quds_web.yaml',
          'quds_web.yml',
          'pubspec.yaml',
          'pubspec.lock',
        }.contains(top)) {
          continue;
        }
      }

      // Skip private files/dirs (starting with `_` or `.`)
      final relSegs = rel.split('/');
      if (relSegs.any((s) => s.startsWith('_') || s.startsWith('.'))) {
        continue;
      }

      final isQuds = rel.endsWith('.quds');
      final isQhtml = rel.endsWith('.qhtml');
      if (!isQuds && !isQhtml) continue;
      if (apiOnly && isQhtml) continue;

      final stripped = isQuds
          ? rel.substring(0, rel.length - 5)
          : rel.substring(0, rel.length - 6);
      final patternSegs =
          stripped.split('/').where((s) => s.isNotEmpty).toList();
      if (patternSegs.isNotEmpty && patternSegs.last == 'index') {
        patternSegs.removeLast();
      }
      // Exclude explicit error pages `404` / `500` from normal routing
      if (patternSegs.length == 1 &&
          (patternSegs.first == '404' || patternSegs.first == '500')) {
        continue;
      }

      final match = _matchSegments(patternSegs, segments);
      if (match != null) {
        candidates.add(_RouteCandidate(
          filePath: file,
          kind: isQuds
              ? QudsFileMatchKind.qudsRoute
              : QudsFileMatchKind.qhtmlTemplate,
          params: match.params,
          score: match.score + (isQuds ? 1 : 0),
        ));
      }
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.score.compareTo(a.score));
    final best = candidates.first;
    return QudsFileRouteMatch(
      kind: best.kind,
      filePath: best.filePath,
      routeParams: best.params,
    );
  }

  static ({Map<String, String> params, int score})? _matchSegments(
    List<String> pattern,
    List<String> input,
  ) {
    final params = <String, String>{};
    var score = 0;

    for (var i = 0; i < pattern.length; i++) {
      final seg = pattern[i];
      if (seg.startsWith('[...') && seg.endsWith(']') && seg.length > 5) {
        if (i >= input.length) return null;
        final name = seg.substring(4, seg.length - 1);
        params[name] = input.sublist(i).join('/');
        score += 10;
        return (params: params, score: score);
      }
      if (i >= input.length) return null;
      if (seg.startsWith('[') && seg.endsWith(']') && seg.length > 2) {
        final name = seg.substring(1, seg.length - 1);
        params[name] = input[i];
        score += 50;
      } else if (seg == input[i]) {
        score += 100;
      } else {
        return null;
      }
    }

    if (pattern.length != input.length) return null;
    return (params: params, score: score);
  }

  /// Collects `_middleware.quds` and `_guard.quds` per folder in root-to-leaf order.
  static List<String> _collectMiddlewareAndGuards(
    String filePath,
    String routesRoot,
    QudsWebFileSource files,
  ) {
    final found = <String>[];
    final parts = filePath.split('/');
    final dirs = <String>[];
    for (var len = parts.length - 1; len >= 0; len--) {
      final dir = parts.sublist(0, len).join('/');
      dirs.add(dir);
      if (dir == routesRoot) break;
    }
    for (final dir in dirs.reversed) {
      for (final name in const ['_middleware.quds', '_guard.quds']) {
        final candidate = dir.isEmpty ? name : '$dir/$name';
        if (files.exists(candidate)) {
          found.add(candidate);
        }
      }
    }
    return found;
  }

  static List<String> _collectAncestors(
    String filePath,
    String routesRoot,
    String targetName,
    QudsWebFileSource files, {
    required bool rootToLeaf,
  }) {
    final found = <String>[];
    final parts = filePath.split('/');
    // Directory chain from leaf directory up to routesRoot
    final dirs = <String>[];
    for (var len = parts.length - 1; len >= 0; len--) {
      final dir = parts.sublist(0, len).join('/');
      dirs.add(dir);
      if (dir == routesRoot) break;
    }
    final ordered = rootToLeaf ? dirs.reversed : dirs;
    for (final dir in ordered) {
      final candidate = dir.isEmpty ? targetName : '$dir/$targetName';
      if (files.exists(candidate)) {
        found.add(candidate);
      }
    }
    return found;
  }

  /// Resolves MIME Content-Type for static files.
  static String mimeTypeFor(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm')) {
      return 'text/html; charset=utf-8';
    }
    if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
    if (lower.endsWith('.svg')) return 'image/svg+xml; charset=utf-8';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.ico')) return 'image/x-icon';
    if (lower.endsWith('.bmp')) return 'image/bmp';
    if (lower.endsWith('.woff2')) return 'font/woff2';
    if (lower.endsWith('.woff')) return 'font/woff';
    if (lower.endsWith('.txt') || lower.endsWith('.md')) {
      return 'text/plain; charset=utf-8';
    }
    if (lower.endsWith('.xml')) return 'application/xml; charset=utf-8';
    return 'application/octet-stream';
  }
}

class _RouteCandidate {
  const _RouteCandidate({
    required this.filePath,
    required this.kind,
    required this.params,
    required this.score,
  });

  final String filePath;
  final QudsFileMatchKind kind;
  final Map<String, String> params;
  final int score;
}
