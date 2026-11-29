/// Capability-aware `quds:web` host module exposing ergonomic request,
/// response, routing, environment, validation, session, caching, asset
/// versioning, template inclusion, and server-rendered SVG helpers.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';
import 'dart:convert';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/outputs.dart';
import '../interpreter/values.dart';
import 'env_loader.dart';
import 'web_types.dart';

/// Internal signal thrown by `res.abort(...)`, `res.redirect(...)`, or
/// `req.require(...)` to halt route execution immediately with a prepared response.
class QudsWebAbortSignal implements Exception {
  const QudsWebAbortSignal({
    required this.statusCode,
    this.message,
    this.jsonPayload,
  });

  final int statusCode;
  final String? message;
  final Map<String, Object?>? jsonPayload;
}

/// An explicit route definition registered programmatically via `web.router()`.
class QudsExplicitRouteDef {
  QudsExplicitRouteDef({
    required String method,
    required this.pattern,
    required this.handler,
  })  : method = method.toUpperCase(),
        _compiled = _compilePattern(pattern);

  final String method;
  final String pattern;
  final Object handler; // QudsCallable or function name
  final _CompiledRoutePattern _compiled;

  Map<String, String>? matchPath(String requestPath) =>
      _compiled.match(requestPath);
}

class _CompiledRoutePattern {
  _CompiledRoutePattern(this.regex, this.paramNames);
  final RegExp regex;
  final List<String> paramNames;

  Map<String, String>? match(String path) {
    final norm = _normalizeRoutePath(path);
    final m = regex.firstMatch(norm);
    if (m == null) return null;
    final params = <String, String>{};
    for (var i = 0; i < paramNames.length; i++) {
      params[paramNames[i]] = Uri.decodeComponent(m.group(i + 1) ?? '');
    }
    return params;
  }
}

String _normalizeRoutePath(String raw) {
  var p = raw.trim();
  if (!p.startsWith('/')) p = '/$p';
  if (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

_CompiledRoutePattern _compilePattern(String pattern) {
  final norm = _normalizeRoutePath(pattern);
  if (norm == '/') {
    return _CompiledRoutePattern(RegExp(r'^/$'), const []);
  }
  final segments = norm.split('/').where((s) => s.isNotEmpty).toList();
  final paramNames = <String>[];
  final regexBuf = StringBuffer('^');
  for (final seg in segments) {
    regexBuf.write('/');
    if (seg.startsWith('*') && seg.length > 1) {
      paramNames.add(seg.substring(1));
      regexBuf.write('(.+)');
    } else if (seg.startsWith(':') && seg.length > 1) {
      paramNames.add(seg.substring(1));
      regexBuf.write('([^/]+)');
    } else if (seg.startsWith('[...') && seg.endsWith(']') && seg.length > 5) {
      paramNames.add(seg.substring(4, seg.length - 1));
      regexBuf.write('(.+)');
    } else if (seg.startsWith('[') && seg.endsWith(']') && seg.length > 2) {
      paramNames.add(seg.substring(1, seg.length - 1));
      regexBuf.write('([^/]+)');
    } else {
      regexBuf.write(RegExp.escape(seg));
    }
  }
  regexBuf.write(r'$');
  return _CompiledRoutePattern(RegExp(regexBuf.toString()), paramNames);
}

/// Mutable router registry populated when evaluating `routes.quds`.
class QudsWebRouteRegistry {
  final List<QudsExplicitRouteDef> routes = [];
}

/// Callback used by `web.include(...)` / `res.render(...)` to render a nested
/// template inside [QudsWebEngine].
typedef QudsTemplateRendererCallback = FutureOr<String> Function(
  String templatePath,
  Map<String, Object?> data,
);

/// Callback resolving a versioned public asset URL (`web.asset("/css/app.css")`).
typedef QudsAssetUrlResolver = String Function(String assetPath);

/// Builds the per-request `quds:web` [QudsHostModule] bound to [request],
/// [response], [env], [sessionData], and optional router/template hooks.
QudsHostModule buildQudsWebModule({
  required QudsWebRequest request,
  required QudsWebResponse response,
  required QudsEnvStore env,
  required QudsWebSessionData sessionData,
  required String cacheVersion,
  required List<Object> sessionOutputs,
  QudsWebRouteRegistry? routeRegistry,
  QudsAssetUrlResolver? assetResolver,
  QudsTemplateRendererCallback? includeRenderer,
  String slotContent = '',
  Map<String, Object?> templateData = const {},
  bool enforceEnvCapability = false,
}) {
  final envCap = enforceEnvCapability ? 'sys.env' : null;

  Object? readInputField(String key, [Object? fallback]) {
    if (request.jsonBody is Map) {
      final m = request.jsonBody as Map;
      if (m.containsKey(key)) return m[key];
    }
    if (request.formFields.containsKey(key)) {
      return request.formFields[key];
    }
    if (request.queryParams.containsKey(key)) {
      return request.queryParams[key];
    }
    if (request.routeParams.containsKey(key)) {
      return request.routeParams[key];
    }
    return fallback;
  }

  Map<String, Object?> requireFields(List<Object?> pos, QudsCallContext ctx) {
    final fields = <String>[];
    if (pos.length == 1 && pos[0] is Iterable) {
      for (final f in (pos[0] as Iterable)) {
        fields.add('$f');
      }
    } else {
      for (final f in pos) {
        fields.add('$f');
      }
    }

    final collected = <String, Object?>{};
    final missing = <String>[];
    for (final field in fields) {
      final val = readInputField(field);
      final emptyString = val is String && val.trim().isEmpty;
      if (val == null || emptyString) {
        missing.add(field);
      } else {
        collected[field] = val;
      }
    }

    if (missing.isNotEmpty) {
      final payload = <String, Object?>{
        'error': 'Missing required fields',
        'missing': missing,
      };
      response.statusCode = 400;
      response.setBodyText(
        jsonEncode(payload),
        contentType: 'application/json; charset=utf-8',
      );
      response.aborted = true;
      throw QudsWebAbortSignal(
        statusCode: 400,
        message: 'Missing required fields: ${missing.join(', ')}',
        jsonPayload: payload,
      );
    }

    // Merge remaining fields from JSON/form body for convenience
    final full = <String, Object?>{};
    if (request.jsonBody is Map) {
      for (final e in (request.jsonBody as Map).entries) {
        full['${e.key}'] = e.value;
      }
    }
    for (final e in request.formFields.entries) {
      full.putIfAbsent(e.key, () => e.value);
    }
    full.addAll(collected);
    return full;
  }

  Object? encodeJsonResponse(
    List<Object?> pos,
    Map<String, Object?> named,
  ) {
    final payload = pos.isNotEmpty ? pos[0] : named['data'];
    final status = (named['status'] as num?)?.toInt();
    if (status != null) response.statusCode = status;
    response.setBodyText(
      jsonEncode(_toJsonSafe(payload)),
      contentType: 'application/json; charset=utf-8',
    );
    return null;
  }

  void applyCacheDirective(
    List<Object?> pos,
    Map<String, Object?> named,
  ) {
    final maxAge = (named['maxAge'] as num?)?.toInt() ??
        (pos.isNotEmpty && pos[0] is num ? (pos[0] as num).toInt() : 60);
    final swr = (named['staleWhileRevalidate'] as num?)?.toInt();
    final isPublic =
        (named['public'] as bool?) ?? !((named['private'] as bool?) ?? false);
    final immutable = (named['immutable'] as bool?) ?? false;
    final noStore = (named['noStore'] as bool?) ?? false;
    final version = named['version']?.toString();
    response.cacheDirective = QudsCacheDirective(
      maxAge: maxAge,
      staleWhileRevalidate: swr,
      isPublic: isPublic,
      immutable: immutable,
      noStore: noStore,
      version: version,
    );
  }

  void applyCookie(List<Object?> pos, Map<String, Object?> named) {
    final name = pos.isNotEmpty ? '${pos[0]}' : '${named['name'] ?? ''}';
    final value = pos.length > 1 ? '${pos[1]}' : '${named['value'] ?? ''}';
    if (name.isEmpty) return;
    response.setCookies.add(QudsWebCookie(
      name: name,
      value: value,
      path: (named['path'] as String?) ?? '/',
      maxAge: (named['maxAge'] as num?)?.toInt(),
      httpOnly: (named['httpOnly'] as bool?) ?? true,
      secure: (named['secure'] as bool?) ?? false,
      sameSite: (named['sameSite'] as String?) ?? 'Lax',
    ));
  }

  String renderVizSvg(List<Object?> pos, Map<String, Object?> named) {
    final width = (named['width'] as num?)?.toInt() ?? 680;
    final height = (named['height'] as num?)?.toInt() ?? 340;
    if (pos.isNotEmpty) {
      final target = pos[0];
      if (target is QudsPlot2DOutput) {
        return target.toSvg(width: width, height: height);
      }
      if (target is QudsSurface3DOutput) {
        return target.toSvg(width: width, height: height);
      }
      if (target is QudsGeometrySceneOutput) {
        return target.toSvg(width: width, height: height);
      }
    }
    for (var i = sessionOutputs.length - 1; i >= 0; i--) {
      final out = sessionOutputs[i];
      if (out is QudsPlot2DOutput) {
        return out.toSvg(width: width, height: height);
      }
      if (out is QudsSurface3DOutput) {
        return out.toSvg(width: width, height: height);
      }
      if (out is QudsGeometrySceneOutput) {
        return out.toSvg(width: width, height: height);
      }
    }
    return '';
  }

  QudsNamespace makeRouterNamespace(String prefix) {
    void register(String method, List<Object?> p, Map<String, Object?> n,
        QudsCallContext ctx) {
      if (routeRegistry == null) {
        throw QudsRuntimeException(
          'web.router() can only register routes inside `routes.quds`.',
          ctx.span,
        );
      }
      if (p.length < 2) {
        throw QudsRuntimeException(
          'router.${method.toLowerCase()} requires (pattern, handler).',
          ctx.span,
        );
      }
      final sub = '${p[0]}';
      final fullPattern = prefix.isEmpty
          ? sub
          : '${prefix.replaceFirst(RegExp(r'/+$'), '')}/${sub.replaceFirst(RegExp(r'^/+'), '')}';
      routeRegistry.routes.add(QudsExplicitRouteDef(
        method: method,
        pattern: fullPattern,
        handler: p[1]!,
      ));
    }

    late QudsNamespace routerNs;
    routerNs = QudsNamespace('QudsWebRouter', {
      'get': QudsNativeFunction('router.get', (p, n, c) {
        register('GET', p, n, c);
        return routerNs;
      }),
      'post': QudsNativeFunction('router.post', (p, n, c) {
        register('POST', p, n, c);
        return routerNs;
      }),
      'put': QudsNativeFunction('router.put', (p, n, c) {
        register('PUT', p, n, c);
        return routerNs;
      }),
      'patch': QudsNativeFunction('router.patch', (p, n, c) {
        register('PATCH', p, n, c);
        return routerNs;
      }),
      'delete': QudsNativeFunction('router.delete', (p, n, c) {
        register('DELETE', p, n, c);
        return routerNs;
      }),
      'any': QudsNativeFunction('router.any', (p, n, c) {
        register('*', p, n, c);
        return routerNs;
      }),
      'group': QudsNativeFunction('router.group', (p, n, c) {
        final subPrefix = p.isNotEmpty ? '${p[0]}' : '';
        final combined = prefix.isEmpty
            ? subPrefix
            : '${prefix.replaceFirst(RegExp(r'/+$'), '')}/${subPrefix.replaceFirst(RegExp(r'^/+'), '')}';
        return makeRouterNamespace(combined);
      }),
    });
    return routerNs;
  }

  // Build ergonomic `req` namespace
  final reqNamespace = QudsNamespace('QudsWebRequest', {
    'method': QudsNativeFunction('req.method', (p, n, c) => request.method),
    'path': QudsNativeFunction('req.path', (p, n, c) => request.path),
    'param': QudsNativeFunction('req.param', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return request.routeParams[k] ?? (p.length > 1 ? p[1] : null);
    }),
    'params': QudsNativeFunction(
      'req.params',
      (p, n, c) => Map<String, Object?>.from(request.routeParams),
    ),
    'query': QudsNativeFunction('req.query', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return request.queryParams[k] ?? (p.length > 1 ? p[1] : null);
    }),
    'queries': QudsNativeFunction(
      'req.queries',
      (p, n, c) => Map<String, Object?>.from(request.queryParams),
    ),
    'post': QudsNativeFunction('req.post', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      if (request.formFields.containsKey(k)) return request.formFields[k];
      if (request.jsonBody is Map && (request.jsonBody as Map).containsKey(k)) {
        return (request.jsonBody as Map)[k];
      }
      return p.length > 1 ? p[1] : null;
    }),
    'input': QudsNativeFunction('req.input', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return readInputField(k, p.length > 1 ? p[1] : null);
    }),
    'json': QudsNativeFunction(
        'req.json', (p, n, c) => request.jsonBody ?? <String, Object?>{}),
    'rawBody': QudsNativeFunction('req.rawBody', (p, n, c) => request.rawBody),
    'require':
        QudsNativeFunction('req.require', (p, n, c) => requireFields(p, c)),
    'header': QudsNativeFunction('req.header', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return request.header(k) ?? (p.length > 1 ? p[1] : null);
    }),
    'headers': QudsNativeFunction(
      'req.headers',
      (p, n, c) => Map<String, Object?>.from(request.headers),
    ),
    'cookie': QudsNativeFunction('req.cookie', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return request.cookies[k] ?? (p.length > 1 ? p[1] : null);
    }),
    'isPost':
        QudsNativeFunction('req.isPost', (p, n, c) => request.method == 'POST'),
    'isJson': QudsNativeFunction('req.isJson', (p, n, c) => request.isJson),
    'env': QudsNativeFunction(
      'req.env',
      (p, n, c) {
        final k = p.isNotEmpty ? '${p[0]}' : '';
        final def = p.length > 1 ? p[1]?.toString() : null;
        return env.get(k, def);
      },
      requiredCapability: envCap,
    ),
    'envInt': QudsNativeFunction(
      'req.envInt',
      (p, n, c) {
        final k = p.isNotEmpty ? '${p[0]}' : '';
        final def = p.length > 1 && p[1] is num ? (p[1] as num).toInt() : 0;
        return env.getInt(k, def);
      },
      requiredCapability: envCap,
    ),
    'envBool': QudsNativeFunction(
      'req.envBool',
      (p, n, c) {
        final k = p.isNotEmpty ? '${p[0]}' : '';
        final def = p.length > 1 && p[1] is bool ? p[1] as bool : false;
        return env.getBool(k, def);
      },
      requiredCapability: envCap,
    ),
  });

  // Build ergonomic `res` namespace
  final resNamespace = QudsNamespace('QudsWebResponse', {
    'status': QudsNativeFunction('res.status', (p, n, c) {
      if (p.isNotEmpty && p[0] is num) {
        response.statusCode = (p[0] as num).toInt();
      }
      return null;
    }),
    'setHeader': QudsNativeFunction('res.setHeader', (p, n, c) {
      if (p.length >= 2) {
        response.headers['${p[0]}'] = '${p[1]}';
      }
      return null;
    }),
    'setCookie': QudsNativeFunction('res.setCookie', (p, n, c) {
      applyCookie(p, n);
      return null;
    }),
    'clearCookie': QudsNativeFunction('res.clearCookie', (p, n, c) {
      if (p.isNotEmpty) {
        response.setCookies.add(QudsWebCookie(
          name: '${p[0]}',
          value: '',
          maxAge: 0,
        ));
      }
      return null;
    }),
    'cache': QudsNativeFunction('res.cache', (p, n, c) {
      applyCacheDirective(p, n);
      return null;
    }),
    'etag': QudsNativeFunction('res.etag', (p, n, c) {
      if (p.isNotEmpty) response.etag = '${p[0]}';
      return null;
    }),
    'write': QudsNativeFunction('res.write', (p, n, c) {
      if (p.isNotEmpty && p[0] != null) {
        response.bodyBuffer.write('${p[0]}');
        response.hasExplicitBody = true;
      }
      return null;
    }),
    'writeEscaped': QudsNativeFunction('res.writeEscaped', (p, n, c) {
      if (p.isNotEmpty && p[0] != null) {
        response.bodyBuffer.write(escapeHtml(p[0]));
        response.hasExplicitBody = true;
      }
      return null;
    }),
    'json':
        QudsNativeFunction('res.json', (p, n, c) => encodeJsonResponse(p, n)),
    'text': QudsNativeFunction('res.text', (p, n, c) {
      final status = (n['status'] as num?)?.toInt();
      if (status != null) response.statusCode = status;
      response.setBodyText(
        p.isNotEmpty ? '${p[0]}' : '',
        contentType: 'text/plain; charset=utf-8',
      );
      return null;
    }),
    'html': QudsNativeFunction('res.html', (p, n, c) {
      final status = (n['status'] as num?)?.toInt();
      if (status != null) response.statusCode = status;
      response.setBodyText(
        p.isNotEmpty ? '${p[0]}' : '',
        contentType: 'text/html; charset=utf-8',
      );
      return null;
    }),
    'render': QudsNativeFunction('res.render', (p, n, c) async {
      if (includeRenderer == null || p.isEmpty) return null;
      final tplPath = '${p[0]}';
      final data = <String, Object?>{
        if (p.length > 1 && p[1] is Map)
          for (final e in (p[1] as Map).entries) '${e.key}': e.value,
        ...n,
      };
      final rendered = await includeRenderer(tplPath, data);
      response.setBodyText(rendered, contentType: 'text/html; charset=utf-8');
      return null;
    }),
    'redirect': QudsNativeFunction('res.redirect', (p, n, c) {
      final target = p.isNotEmpty ? '${p[0]}' : '/';
      final code = (n['status'] as num?)?.toInt() ??
          (p.length > 1 && p[1] is num ? (p[1] as num).toInt() : 302);
      response.statusCode = code;
      response.headers['location'] = target;
      response.setBodyText('', contentType: 'text/plain; charset=utf-8');
      response.aborted = true;
      throw QudsWebAbortSignal(
          statusCode: code, message: 'Redirect to $target');
    }),
    'abort': QudsNativeFunction('res.abort', (p, n, c) {
      final code = p.isNotEmpty && p[0] is num ? (p[0] as num).toInt() : 400;
      final msg = p.length > 1 ? '${p[1]}' : 'Request aborted';
      response.statusCode = code;
      response.aborted = true;
      throw QudsWebAbortSignal(statusCode: code, message: msg);
    }),
  });

  final b = QudsHostModule.builder(
    'quds:web',
    description:
        'Quds Web server request/response, routing, .env, caching, and template helpers.',
  );

  b.constant('req', reqNamespace);
  b.constant('res', resNamespace);
  b.constant('data', Map<String, Object?>.from(templateData));

  // Top-level convenience mirrors for templates & direct scripts
  b.function('method', (p, n, c) => request.method);
  b.function('path', (p, n, c) => request.path);
  b.function('param', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return request.routeParams[k] ?? (p.length > 1 ? p[1] : null);
  });
  b.function('query', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return request.queryParams[k] ?? (p.length > 1 ? p[1] : null);
  });
  b.function('post', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    if (request.formFields.containsKey(k)) return request.formFields[k];
    if (request.jsonBody is Map && (request.jsonBody as Map).containsKey(k)) {
      return (request.jsonBody as Map)[k];
    }
    return p.length > 1 ? p[1] : null;
  });
  b.function('input', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return readInputField(k, p.length > 1 ? p[1] : null);
  });
  b.function('json', (p, n, c) => request.jsonBody ?? <String, Object?>{});
  b.function('require', (p, n, c) => requireFields(p, c));
  b.function('header', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return request.header(k) ?? (p.length > 1 ? p[1] : null);
  });
  b.function('cookie', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return request.cookies[k] ?? (p.length > 1 ? p[1] : null);
  });
  b.function(
    'env',
    (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      final def = p.length > 1 ? p[1]?.toString() : null;
      return env.get(k, def);
    },
    capability: envCap,
  );
  b.function(
    'envInt',
    (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      final def = p.length > 1 && p[1] is num ? (p[1] as num).toInt() : 0;
      return env.getInt(k, def);
    },
    capability: envCap,
  );
  b.function(
    'envBool',
    (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      final def = p.length > 1 && p[1] is bool ? p[1] as bool : false;
      return env.getBool(k, def);
    },
    capability: envCap,
  );

  b.function('status', (p, n, c) {
    if (p.isNotEmpty && p[0] is num) {
      response.statusCode = (p[0] as num).toInt();
    }
    return null;
  });
  b.function('setHeader', (p, n, c) {
    if (p.length >= 2) response.headers['${p[0]}'] = '${p[1]}';
    return null;
  });
  b.function('setCookie', (p, n, c) {
    applyCookie(p, n);
    return null;
  });
  b.function('cache', (p, n, c) {
    applyCacheDirective(p, n);
    return null;
  });
  b.function('etag', (p, n, c) {
    if (p.isNotEmpty) response.etag = '${p[0]}';
    return null;
  });
  b.function('write', (p, n, c) {
    if (p.isNotEmpty && p[0] != null) {
      response.bodyBuffer.write('${p[0]}');
      response.hasExplicitBody = true;
    }
    return null;
  });
  b.function('echo', (p, n, c) {
    if (p.isNotEmpty && p[0] != null) {
      response.bodyBuffer.write('${p[0]}');
      response.hasExplicitBody = true;
    }
    return null;
  });
  b.function('writeEscaped', (p, n, c) {
    if (p.isNotEmpty && p[0] != null) {
      response.bodyBuffer.write(escapeHtml(p[0]));
      response.hasExplicitBody = true;
    }
    return null;
  });
  b.function('sendJson', (p, n, c) => encodeJsonResponse(p, n));
  b.function('sendText', (p, n, c) {
    response.setBodyText(
      p.isNotEmpty ? '${p[0]}' : '',
      contentType: 'text/plain; charset=utf-8',
    );
    return null;
  });
  b.function('redirect', (p, n, c) {
    final target = p.isNotEmpty ? '${p[0]}' : '/';
    final code = (n['status'] as num?)?.toInt() ??
        (p.length > 1 && p[1] is num ? (p[1] as num).toInt() : 302);
    response.statusCode = code;
    response.headers['location'] = target;
    response.setBodyText('', contentType: 'text/plain; charset=utf-8');
    response.aborted = true;
    throw QudsWebAbortSignal(statusCode: code, message: 'Redirect to $target');
  });
  b.function('abort', (p, n, c) {
    final code = p.isNotEmpty && p[0] is num ? (p[0] as num).toInt() : 400;
    final msg = p.length > 1 ? '${p[1]}' : 'Request aborted';
    response.statusCode = code;
    response.aborted = true;
    throw QudsWebAbortSignal(statusCode: code, message: msg);
  });

  b.function('escape', (p, n, c) => p.isNotEmpty ? escapeHtml(p[0]) : '');
  b.function('cacheVersion', (p, n, c) => cacheVersion);
  b.function('asset', (p, n, c) {
    final raw = p.isNotEmpty ? '${p[0]}' : '';
    return assetResolver != null ? assetResolver(raw) : raw;
  });
  b.function('slot', (p, n, c) => slotContent);
  b.function('layout', (p, n, c) {
    if (p.isNotEmpty) {
      response.layoutPath = '${p[0]}';
      response.layoutData = {
        if (p.length > 1 && p[1] is Map)
          for (final e in (p[1] as Map).entries) '${e.key}': e.value,
        ...n,
      };
    }
    return null;
  });
  b.function('include', (p, n, c) {
    if (includeRenderer == null || p.isEmpty) return '';
    final tplPath = '${p[0]}';
    final data = <String, Object?>{
      if (p.length > 1 && p[1] is Map)
        for (final e in (p[1] as Map).entries) '${e.key}': e.value,
      ...n,
    };
    return includeRenderer(tplPath, data);
  });
  b.function('vizSvg', (p, n, c) async {
    await Future<void>.delayed(Duration.zero);
    return renderVizSvg(p, n);
  });

  // Sessions, flash messages & CSRF
  b.function('session', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return sessionData.values[k] ?? (p.length > 1 ? p[1] : null);
  });
  b.function('setSession', (p, n, c) {
    if (p.length >= 2) {
      sessionData.values['${p[0]}'] = p[1];
      sessionData.dirty = true;
    }
    return null;
  });
  b.function('flash', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    final val = sessionData.flash.remove(k);
    if (val != null) sessionData.dirty = true;
    return val ?? (p.length > 1 ? p[1] : null);
  });
  b.function('setFlash', (p, n, c) {
    if (p.length >= 2) {
      sessionData.flash['${p[0]}'] = p[1];
      sessionData.dirty = true;
    }
    return null;
  });
  b.function('csrfToken', (p, n, c) {
    sessionData.dirty = true;
    return sessionData.csrfToken;
  });
  b.function('verifyCsrf', (p, n, c) {
    final supplied = p.isNotEmpty
        ? p[0]?.toString()
        : (readInputField('_csrf')?.toString() ??
            request.header('x-csrf-token'));
    return supplied != null && supplied == sessionData.csrfToken;
  });

  // Programmatic router factory (used inside `routes.quds`)
  b.function('router', (p, n, c) {
    final prefix = p.isNotEmpty ? '${p[0]}' : '';
    return makeRouterNamespace(prefix);
  });

  return b.build();
}

/// Converts Quds runtime values into JSON-encodable Dart structures.
Object? _toJsonSafe(Object? value) {
  if (value == null || value is bool || value is num || value is String) {
    return value;
  }
  if (value is List) {
    return [for (final item in value) _toJsonSafe(item)];
  }
  if (value is Set) {
    return [for (final item in value) _toJsonSafe(item)];
  }
  if (value is Map) {
    return {
      for (final e in value.entries) '${e.key}': _toJsonSafe(e.value),
    };
  }
  if (value is QudsInstance) {
    return {
      for (final e in value.fields.entries) e.key: _toJsonSafe(e.value),
    };
  }
  if (value is QudsRecord) {
    return {
      for (var i = 0; i < value.positional.length; i++)
        '$i': _toJsonSafe(value.positional[i]),
      for (final e in value.named.entries) e.key: _toJsonSafe(e.value),
    };
  }
  return value.toString();
}
