/// Capability-aware `quds:web` host module exposing ergonomic request,
/// response, routing, environment, validation, session, caching, asset
/// versioning, template inclusion, and server-rendered SVG helpers.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import '../interpreter/outputs.dart';
import '../interpreter/values.dart';
import 'background_jobs.dart';
import 'env_loader.dart';
import 'multipart_parser.dart';
import 'realtime_hub.dart';
import 'request_telemetry.dart';
import 'service_container.dart';
import 'shared_store.dart';
import 'web_auth.dart';
import 'web_i18n.dart';
import 'web_types.dart';
import 'web_validation.dart';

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
    this.summary,
    this.description,
    this.tags = const [],
    this.authRequired = false,
    this.roles = const [],
    this.requestSchema,
    this.responseSchema,
  })  : method = method.toUpperCase(),
        _compiled = _compilePattern(pattern);

  final String method;
  final String pattern;
  final Object handler; // QudsCallable or function name
  final String? summary;
  final String? description;
  final List<String> tags;
  final bool authRequired;
  final List<String> roles;
  final Map<String, Object?>? requestSchema;
  final Map<String, Object?>? responseSchema;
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
  QudsWebEventBus? eventBus,
  QudsAuthPolicyRegistry? authPolicies,
  QudsServiceScope? serviceScope,
  QudsJobScheduler? jobScheduler,
  QudsRealtimeHub? realtimeHub,
  QudsSharedStore? sharedStore,
  QudsWebI18n? i18n,
  String? activeLocale,
  QudsRequestTrace? requestTrace,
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

  final routeDecoratorTags = Expando<(String, String)>('quds_web_route_tag');

  String joinRoutePath(String base, String sub) {
    final cleanBase = base.trim().replaceFirst(RegExp(r'/+$'), '');
    final cleanSub = sub.trim().replaceFirst(RegExp(r'^/+'), '');
    if (cleanBase.isEmpty) {
      return cleanSub.isEmpty ? '/' : '/$cleanSub';
    }
    if (cleanSub.isEmpty) {
      return cleanBase.startsWith('/') ? cleanBase : '/$cleanBase';
    }
    final joined = '$cleanBase/$cleanSub';
    return joined.startsWith('/') ? joined : '/$joined';
  }

  QudsCallable adaptRouteHandler(Object handler) {
    if (handler is QudsUserFunction) {
      final hasVariadic = handler.parameters.any((p) => p.variadic);
      final posCount = handler.parameters.where((p) => !p.isNamed).length;
      if (!hasVariadic && posCount < 2) {
        return QudsNativeFunction(
          handler.name,
          (callPos, callNamed, callCtx) {
            final trimmed = posCount == 0
                ? const <Object?>[]
                : callPos.take(posCount).toList();
            return callCtx.invokeCallable(
                handler, trimmed, callNamed, callCtx.span);
          },
          isSync: false,
        );
      }
      return handler;
    }
    if (handler is QudsCallable) return handler;
    throw StateError('Route handler must be callable.');
  }

  QudsNativeFunction makeRouteDecorator(
    String method,
    String fullPattern,
  ) {
    final wrapper = QudsNativeFunction(
      'web.${method.toLowerCase()}',
      (innerPos, innerNamed, innerCtx) {
        if (routeRegistry == null) {
          throw QudsRuntimeException(
            '@web.${method.toLowerCase()}() can only register routes inside `routes.quds`.',
            innerCtx.span,
          );
        }
        if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
          throw QudsRuntimeException(
            '@web.${method.toLowerCase()}("$fullPattern") must decorate a route handler function.',
            innerCtx.span,
            code: 'R210',
          );
        }
        final handler = innerPos[0] as QudsCallable;
        routeRegistry.routes.add(QudsExplicitRouteDef(
          method: method,
          pattern: fullPattern,
          handler: adaptRouteHandler(handler),
        ));
        return handler;
      },
      isSync: true,
      isDecorator: true,
    );
    routeDecoratorTags[wrapper] = (method, fullPattern);
    return wrapper;
  }

  QudsNamespace makeRouterNamespace(String prefix) {
    Object? handleRouteCall(String method, List<Object?> p,
        Map<String, Object?> n, QudsCallContext ctx, QudsNamespace routerNs) {
      if (p.isEmpty) {
        throw QudsRuntimeException(
          'router.${method.toLowerCase()} requires at least a route pattern.',
          ctx.span,
        );
      }
      final sub = '${p[0]}';
      final fullPattern = joinRoutePath(prefix, sub);
      if (p.length == 1) {
        return makeRouteDecorator(method, fullPattern);
      }
      if (routeRegistry == null) {
        throw QudsRuntimeException(
          'web.router() can only register routes inside `routes.quds`.',
          ctx.span,
        );
      }
      final rawHandler = p[1]!;
      final tags = <String>[
        if (n['tags'] is List)
          for (final t in n['tags'] as List) '$t',
      ];
      final roles = <String>[
        if (n['roles'] is List)
          for (final r in n['roles'] as List) '$r',
      ];
      final reqSchema = n['schema'] is Map
          ? (n['schema'] as Map).map((k, v) => MapEntry('$k', v))
          : null;
      final respSchema = n['responseSchema'] is Map
          ? (n['responseSchema'] as Map).map((k, v) => MapEntry('$k', v))
          : null;
      routeRegistry.routes.add(QudsExplicitRouteDef(
        method: method,
        pattern: fullPattern,
        handler: rawHandler is QudsCallable
            ? adaptRouteHandler(rawHandler)
            : rawHandler,
        summary: n['summary']?.toString(),
        description: n['description']?.toString(),
        tags: tags,
        authRequired: n['auth'] == true || roles.isNotEmpty,
        roles: roles,
        requestSchema: reqSchema,
        responseSchema: respSchema,
      ));
      return routerNs;
    }

    late QudsNamespace routerNs;
    routerNs = QudsNamespace('QudsWebRouter', {
      'get': QudsNativeFunction(
        'router.get',
        (p, n, c) => handleRouteCall('GET', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'post': QudsNativeFunction(
        'router.post',
        (p, n, c) => handleRouteCall('POST', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'put': QudsNativeFunction(
        'router.put',
        (p, n, c) => handleRouteCall('PUT', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'patch': QudsNativeFunction(
        'router.patch',
        (p, n, c) => handleRouteCall('PATCH', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'delete': QudsNativeFunction(
        'router.delete',
        (p, n, c) => handleRouteCall('DELETE', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'any': QudsNativeFunction(
        'router.any',
        (p, n, c) => handleRouteCall('*', p, n, c, routerNs),
        isSync: true,
        isDecorator: true,
      ),
      'group': QudsNativeFunction('router.group', (p, n, c) {
        final subPrefix = p.isNotEmpty ? '${p[0]}' : '';
        final combined = joinRoutePath(prefix, subPrefix);
        return makeRouterNamespace(combined);
      }),
    });
    return routerNs;
  }

  // Build ergonomic `req` namespace
  final reqNamespace = QudsNamespace('QudsWebRequest', {
    'method': QudsNativeFunction('req.method', (p, n, c) => request.method),
    'path': QudsNativeFunction('req.path', (p, n, c) => request.path),
    'isPartial':
        QudsNativeFunction('req.isPartial', (p, n, c) => request.isPartial),
    'isFragment': QudsNativeFunction(
        'req.isFragment', (p, n, c) => request.isFragmentOnly),
    'partialTarget': QudsNativeFunction(
        'req.partialTarget', (p, n, c) => request.partialTarget),
    'set': QudsNativeFunction('req.set', (p, n, c) {
      if (p.length >= 2) request.locals['${p[0]}'] = p[1];
      return null;
    }),
    'get': QudsNativeFunction('req.get', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      return request.locals.containsKey(k)
          ? request.locals[k]
          : (p.length > 1 ? p[1] : null);
    }),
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
    'file': QudsNativeFunction('req.file', (p, n, c) {
      final k = p.isNotEmpty ? '${p[0]}' : '';
      final f = request.file(k);
      return f == null ? null : _uploadedFileToMap(f);
    }),
    'files': QudsNativeFunction('req.files', (p, n, c) {
      final list = p.isNotEmpty && p[0] != null
          ? request.filesForField('${p[0]}')
          : request.uploadedFiles;
      return [for (final f in list) _uploadedFileToMap(f)];
    }),
    'validate': QudsNativeFunction('req.validate', (p, n, c) {
      final rawSchema = p.isNotEmpty && p[0] is Map
          ? (p[0] as Map).map((k, v) => MapEntry('$k', v))
          : <String, Object?>{};
      final source = p.length > 1 && p[1] is Map
          ? (p[1] as Map).map((k, v) => MapEntry('$k', v))
          : _collectRequestInputMap(request);
      final result = QudsSchemaValidator.validate(source, rawSchema);
      if (!result.isValid) {
        final pd = result.toProblemDetails(instance: request.path).toJson();
        response.statusCode = 422;
        response.setBodyText(
          jsonEncode(pd),
          contentType: 'application/problem+json; charset=utf-8',
        );
        response.aborted = true;
        throw QudsWebAbortSignal(
          statusCode: 422,
          message: 'Validation failed.',
          jsonPayload: pd,
        );
      }
      return result.data;
    }),
    'bearerToken': QudsNativeFunction(
      'req.bearerToken',
      (p, n, c) => QudsJwt.extractBearerToken(request.header('authorization')),
    ),
    'locale': QudsNativeFunction(
      'req.locale',
      (p, n, c) => activeLocale ?? i18n?.resolveLocale(request) ?? 'en',
    ),
    'dir': QudsNativeFunction(
      'req.dir',
      (p, n, c) => QudsWebI18n.directionFor(
        activeLocale ?? i18n?.resolveLocale(request) ?? 'en',
      ),
    ),
    'requestId': QudsNativeFunction(
      'req.requestId',
      (p, n, c) =>
          requestTrace?.requestId ?? request.header('x-request-id') ?? '',
    ),
    'service': QudsNativeFunction(
      'req.service',
      (p, n, c) async {
        final name = p.isNotEmpty ? '${p[0]}' : '';
        if (serviceScope == null) {
          throw QudsRuntimeException(
            'No service scope is active for resolving "$name".',
            c.span,
          );
        }
        return serviceScope.resolve(name);
      },
      isSync: false,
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
    'reactivity': QudsNativeFunction('res.reactivity', (p, n, c) {
      final enabled = p.isNotEmpty ? p[0] == true : true;
      response.reactivityOverride = enabled;
      return null;
    }),
    'writeChunk': QudsNativeFunction('res.writeChunk', (p, n, c) {
      if (p.isNotEmpty && p[0] != null) {
        final chunk = '${p[0]}';
        response.streamedChunks.add(chunk);
        response.bodyBuffer.write(chunk);
        response.hasExplicitBody = true;
      }
      return null;
    }),
    'flush': QudsNativeFunction('res.flush', (p, n, c) {
      final buffered = response.bodyBuffer.toString();
      if (buffered.isNotEmpty) {
        final already = response.streamedChunks.fold<int>(
          0,
          (sum, s) => sum + s.length,
        );
        if (buffered.length > already) {
          response.streamedChunks.add(buffered.substring(already));
        }
      }
      return null;
    }),
    'sse': QudsNativeFunction('res.sse', (p, n, c) {
      final channel =
          '${n['channel'] ?? (p.isNotEmpty ? p[0] : request.path)}'.trim();
      final initEvent = n['initialEvent']?.toString();
      final initRaw = n['initialData'];
      final initData = initRaw == null
          ? null
          : (initRaw is String ? initRaw : jsonEncode(_toJsonSafe(initRaw)));
      final hb = (n['heartbeatSec'] as num?)?.toInt() ?? 15;
      response.realtimeSpec = QudsWebRealtimeSpec(
        kind: QudsWebRealtimeKind.sse,
        channel: channel.isEmpty ? 'default' : channel,
        initialEvent: initEvent,
        initialData: initData,
        heartbeatSeconds: hb.clamp(1, 120),
      );
      response.contentType = 'text/event-stream; charset=utf-8';
      response.hasExplicitBody = true;
      return null;
    }),
    'websocket': QudsNativeFunction('res.websocket', (p, n, c) {
      final channel =
          '${n['channel'] ?? (p.isNotEmpty ? p[0] : request.path)}'.trim();
      response.realtimeSpec = QudsWebRealtimeSpec(
        kind: QudsWebRealtimeKind.webSocket,
        channel: channel.isEmpty ? 'default' : channel,
      );
      response.hasExplicitBody = true;
      return null;
    }),
    'outputCache': QudsNativeFunction('res.outputCache', (p, n, c) {
      final ttl = (n['ttl'] as num?)?.toInt() ??
          (p.isNotEmpty && p[0] is num ? (p[0] as num).toInt() : 60);
      final tags = <String>[
        if (n['tags'] is List)
          for (final t in n['tags'] as List) '$t',
      ];
      final varyQ = <String>[
        if (n['varyByQuery'] is List)
          for (final q in n['varyByQuery'] as List) '$q',
      ];
      final varyH = <String>[
        if (n['varyByHeaders'] is List)
          for (final h in n['varyByHeaders'] as List) '$h',
      ];
      response.outputCachePolicy = QudsOutputCachePolicy(
        ttlSeconds: ttl.clamp(1, 86400 * 7),
        tags: tags,
        varyByQuery: varyQ,
        varyByHeaders: varyH,
      );
      return null;
    }),
    'problem': QudsNativeFunction('res.problem', (p, n, c) {
      final status = (n['status'] as num?)?.toInt() ??
          (p.isNotEmpty && p[0] is num ? (p[0] as num).toInt() : 400);
      final title = n['title']?.toString() ??
          (p.length > 1 ? '${p[1]}' : 'Request Error');
      final detail =
          n['detail']?.toString() ?? (p.length > 2 ? p[2]?.toString() : null);
      final type = n['type']?.toString() ?? 'about:blank';
      final errMap = <String, List<String>>{};
      final rawErrs = n['errors'];
      if (rawErrs is Map) {
        rawErrs.forEach((k, v) {
          if (v is List) {
            errMap['$k'] = [for (final item in v) '$item'];
          } else {
            errMap['$k'] = ['$v'];
          }
        });
      }
      final pd = QudsProblemDetails(
        status: status,
        title: title,
        detail: detail,
        type: type,
        instance: request.path,
        errors: errMap,
      ).toJson();
      response.statusCode = status;
      response.setBodyText(
        jsonEncode(pd),
        contentType: 'application/problem+json; charset=utf-8',
      );
      response.aborted = true;
      throw QudsWebAbortSignal(
        statusCode: status,
        message: title,
        jsonPayload: pd,
      );
    }),
    'download': QudsNativeFunction('res.download', (p, n, c) {
      final filePath = p.isNotEmpty ? '${p[0]}' : '';
      final filename = n['filename']?.toString() ??
          (p.length > 1 && p[1] != null ? '${p[1]}' : null);
      final ct = n['contentType']?.toString();
      response.fileStreamSpec = QudsFileStreamSpec(
        filePath: filePath,
        downloadFilename: filename,
        contentType: ct,
        inline: false,
      );
      response.hasExplicitBody = true;
      return null;
    }),
    'streamFile': QudsNativeFunction('res.streamFile', (p, n, c) {
      final filePath = p.isNotEmpty ? '${p[0]}' : '';
      final ct = n['contentType']?.toString() ??
          (p.length > 1 && p[1] != null ? '${p[1]}' : null);
      response.fileStreamSpec = QudsFileStreamSpec(
        filePath: filePath,
        contentType: ct,
        inline: true,
      );
      response.hasExplicitBody = true;
      return null;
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
  b.decorator('post', (p, n, c) {
    if (p.length == 2 && p[1] is QudsCallable && routeRegistry != null) {
      routeRegistry.routes.add(QudsExplicitRouteDef(
        method: 'POST',
        pattern: joinRoutePath('', '${p[0]}'),
        handler: adaptRouteHandler(p[1]!),
      ));
      return p[1];
    }
    if (routeRegistry != null &&
        p.length == 1 &&
        p[0] is String &&
        (p[0] as String).startsWith('/')) {
      return makeRouteDecorator('POST', joinRoutePath('', p[0] as String));
    }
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

  // Request locals, partial reactivity & real-time pub/sub helpers
  b.function('isPartial', (p, n, c) => request.isPartial);
  b.function('isFragment', (p, n, c) => request.isFragmentOnly);
  b.function('partialTarget', (p, n, c) => request.partialTarget);
  b.function('reactivity', (p, n, c) {
    response.reactivityOverride = p.isNotEmpty ? p[0] == true : true;
    return null;
  });
  b.function('setLocal', (p, n, c) {
    if (p.length >= 2) request.locals['${p[0]}'] = p[1];
    return null;
  });
  b.function('local', (p, n, c) {
    final k = p.isNotEmpty ? '${p[0]}' : '';
    return request.locals.containsKey(k)
        ? request.locals[k]
        : (p.length > 1 ? p[1] : null);
  });
  b.function('publish', (p, n, c) {
    if (eventBus == null) return 0;
    final channel =
        '${n['channel'] ?? (p.isNotEmpty ? p[0] : 'default')}'.trim();
    final event = '${n['event'] ?? (p.length > 1 ? p[1] : 'message')}'.trim();
    final rawData =
        n.containsKey('data') ? n['data'] : (p.length > 2 ? p[2] : '');
    final payload = rawData is String ? rawData : _toJsonSafe(rawData);
    return eventBus.publish(channel, event, payload);
  });

  // Built-in pure-Dart Auth & salted SHA-256 password helpers
  b.function('hashPassword', (p, n, c) {
    final password = p.isNotEmpty ? '${p[0]}' : '';
    final rounds = (n['rounds'] as num?)?.toInt() ?? 10000;
    return hashQudsPassword(password, rounds: rounds);
  });
  b.function('verifyPassword', (p, n, c) {
    if (p.length < 2) return false;
    return verifyQudsPassword('${p[0]}', '${p[1]}');
  });
  b.function('login', (p, n, c) {
    final userVal = p.isNotEmpty ? _toJsonSafe(p[0]) : <String, Object?>{};
    sessionData.values['__quds_auth_user'] = userVal;
    sessionData.dirty = true;
    request.locals['user'] = userVal;
    return userVal;
  });
  b.function('logout', (p, n, c) {
    sessionData.values.remove('__quds_auth_user');
    sessionData.dirty = true;
    request.locals.remove('user');
    return null;
  });
  b.function('user', (p, n, c) {
    return request.locals['user'] ?? sessionData.values['__quds_auth_user'];
  });
  b.function('isAuthenticated', (p, n, c) {
    return (request.locals['user'] ?? sessionData.values['__quds_auth_user']) !=
        null;
  });
  b.function('requireAuth', (p, n, c) {
    final current =
        request.locals['user'] ?? sessionData.values['__quds_auth_user'];
    if (current != null) return current;
    final redirectTo = n['redirectTo']?.toString() ??
        (p.isNotEmpty && p[0] != null ? '${p[0]}' : null);
    if (redirectTo != null &&
        redirectTo.isNotEmpty &&
        !request.isJson &&
        !request.isPartial) {
      response.statusCode = 302;
      response.headers['location'] = redirectTo;
      response.setBodyText('', contentType: 'text/plain; charset=utf-8');
      response.aborted = true;
      throw QudsWebAbortSignal(
          statusCode: 302, message: 'Redirect to $redirectTo');
    }
    response.statusCode = 401;
    response.aborted = true;
    throw const QudsWebAbortSignal(
      statusCode: 401,
      message: 'Authentication required.',
      jsonPayload: {'error': 'Authentication required.', 'status': 401},
    );
  });
  b.function('requireRole', (p, n, c) {
    final requiredRole = p.isNotEmpty ? '${p[0]}' : '';
    final current =
        request.locals['user'] ?? sessionData.values['__quds_auth_user'];
    if (current == null) {
      response.statusCode = 401;
      response.aborted = true;
      throw const QudsWebAbortSignal(
        statusCode: 401,
        message: 'Authentication required.',
        jsonPayload: {'error': 'Authentication required.', 'status': 401},
      );
    }
    var allowed = false;
    if (current is Map) {
      final single = current['role']?.toString();
      if (single == requiredRole) allowed = true;
      final roles = current['roles'];
      if (roles is List && roles.any((r) => '$r' == requiredRole)) {
        allowed = true;
      }
    }
    if (!allowed) {
      response.statusCode = 403;
      response.aborted = true;
      throw QudsWebAbortSignal(
        statusCode: 403,
        message: 'Forbidden: requires role "$requiredRole".',
        jsonPayload: {
          'error': 'Forbidden: requires role "$requiredRole".',
          'status': 403,
        },
      );
    }
    return current;
  });

  // Built-in JWT (HS256) & Named Authorization Policy helpers
  String resolveJwtSecret(Map<String, Object?> named, [Object? positional]) {
    final fromArg = named['secret']?.toString() ?? positional?.toString();
    if (fromArg != null && fromArg.isNotEmpty) return fromArg;
    return env.get('JWT_SECRET') ?? env.get('APP_SECRET') ?? '';
  }

  Object? resolveAuthenticatedPrincipal([String? sessionKey]) {
    final existing = request.locals['user'] ??
        sessionData.values['__quds_auth_user'] ??
        (sessionKey != null ? sessionData.values[sessionKey] : null);
    if (existing != null) return existing;
    final bearer = QudsJwt.extractBearerToken(request.header('authorization'));
    final secret = env.get('JWT_SECRET') ?? env.get('APP_SECRET') ?? '';
    if (bearer != null && secret.isNotEmpty) {
      final verified = QudsJwt.verify(bearer, secret: secret);
      if (verified != null) {
        request.locals['user'] = verified.payload;
        return verified.payload;
      }
    }
    return null;
  }

  b.function('signJwt', (p, n, c) {
    final claims = p.isNotEmpty && p[0] is Map
        ? (p[0] as Map).map((k, v) => MapEntry('$k', _toJsonSafe(v)))
        : <String, Object?>{};
    final secret = resolveJwtSecret(n, p.length > 1 ? p[1] : null);
    final expSec = (n['expiresIn'] as num?)?.toInt() ??
        (p.length > 2 && p[2] is num ? (p[2] as num).toInt() : 3600);
    return QudsJwt.sign(
      claims,
      secret: secret,
      expiresInSeconds: expSec,
      issuer: n['issuer']?.toString(),
      audience: n['audience']?.toString(),
      subject: n['subject']?.toString(),
    );
  });
  b.function('verifyJwt', (p, n, c) {
    if (p.isEmpty || p[0] == null) return null;
    final secret = resolveJwtSecret(n, p.length > 1 ? p[1] : null);
    final verified = QudsJwt.verify(
      '${p[0]}',
      secret: secret,
      expectedIssuer: n['issuer']?.toString(),
      expectedAudience: n['audience']?.toString(),
    );
    return verified?.payload;
  });
  b.function(
    'bearerToken',
    (p, n, c) => QudsJwt.extractBearerToken(request.header('authorization')),
  );
  b.function('requirePolicy', (p, n, c) {
    final policyName = p.isNotEmpty ? '${p[0]}' : '';
    final principal = resolveAuthenticatedPrincipal();
    if (principal == null) {
      final pd = QudsProblemDetails(
        status: 401,
        title: 'Authentication required.',
        instance: request.path,
      ).toJson();
      response.statusCode = 401;
      response.setBodyText(
        jsonEncode(pd),
        contentType: 'application/problem+json; charset=utf-8',
      );
      response.aborted = true;
      throw QudsWebAbortSignal(
        statusCode: 401,
        message: 'Authentication required.',
        jsonPayload: pd,
      );
    }
    final userMap = principal is Map
        ? principal.map((k, v) => MapEntry('$k', v))
        : <String, Object?>{'value': principal};
    final ok = authPolicies != null &&
        authPolicies.evaluate(policyName, userMap, request);
    if (!ok) {
      final pd = QudsProblemDetails(
        status: 403,
        title: 'Policy authorization denied.',
        detail: 'Policy "$policyName" rejected this request.',
        instance: request.path,
      ).toJson();
      response.statusCode = 403;
      response.setBodyText(
        jsonEncode(pd),
        contentType: 'application/problem+json; charset=utf-8',
      );
      response.aborted = true;
      throw QudsWebAbortSignal(
        statusCode: 403,
        message: 'Policy "$policyName" denied.',
        jsonPayload: pd,
      );
    }
    return userMap;
  });

  // DI service resolution helper
  b.function(
    'service',
    (p, n, c) async {
      final name = p.isNotEmpty ? '${p[0]}' : '';
      if (serviceScope == null) {
        throw QudsRuntimeException(
          'No service scope is active for resolving "$name".',
          c.span,
        );
      }
      return serviceScope.resolve(name);
    },
    isSync: false,
  );

  // Background Jobs & Queue helpers
  b.function('enqueueJob', (p, n, c) {
    if (jobScheduler == null) {
      throw QudsRuntimeException(
          'Background job scheduler is unavailable.', c.span);
    }
    final name = p.isNotEmpty ? '${p[0]}' : '';
    final payload = p.length > 1 && p[1] is Map
        ? (p[1] as Map).map((k, v) => MapEntry('$k', _toJsonSafe(v)))
        : <String, Object?>{};
    final maxRetries = (n['maxRetries'] as num?)?.toInt() ?? 2;
    final delayMs = (n['delayMs'] as num?)?.toInt() ?? 0;
    final job = jobScheduler.enqueue(
      name,
      payload: payload,
      maxRetries: maxRetries,
      delay: Duration(milliseconds: delayMs.clamp(0, 600000)),
    );
    return job.toJson();
  });
  b.function(
    'jobStats',
    (p, n, c) => jobScheduler?.stats() ?? const <String, Object?>{},
  );

  // Realtime Hub (Rooms / User Presence / Broadcast)
  b.function('hubBroadcast', (p, n, c) {
    if (realtimeHub == null) return 0;
    final room = p.isNotEmpty ? '${p[0]}' : 'default';
    final event = p.length > 1 ? '${p[1]}' : 'message';
    final data = p.length > 2 ? _toJsonSafe(p[2]) : null;
    return realtimeHub.broadcast(room, event, data);
  });
  b.function('hubSendToUser', (p, n, c) {
    if (realtimeHub == null || p.length < 2) return 0;
    final userId = '${p[0]}';
    final event = '${p[1]}';
    final data = p.length > 2 ? _toJsonSafe(p[2]) : null;
    return realtimeHub.sendToUser(userId, event, data);
  });
  b.function('hubRooms', (p, n, c) => realtimeHub?.rooms() ?? const <String>[]);
  b.function('hubMembers', (p, n, c) {
    final room = p.isNotEmpty ? '${p[0]}' : '';
    return realtimeHub?.members(room) ?? const <Map<String, Object?>>[];
  });

  // Shared Cache & Tag Invalidation
  b.function('cacheGet', (p, n, c) {
    if (sharedStore == null || p.isEmpty) return null;
    return sharedStore.get('${p[0]}');
  });
  b.function('cacheSet', (p, n, c) {
    if (sharedStore == null || p.length < 2) return false;
    final ttlSec = (n['ttl'] as num?)?.toInt() ??
        (p.length > 2 && p[2] is num ? (p[2] as num).toInt() : null);
    final tags = <String>[
      if (n['tags'] is List)
        for (final t in n['tags'] as List) '$t',
    ];
    sharedStore.set(
      '${p[0]}',
      _toJsonSafe(p[1]),
      ttl: ttlSec != null ? Duration(seconds: ttlSec) : null,
      tags: tags,
    );
    return true;
  });
  b.function('cacheDelete', (p, n, c) {
    if (sharedStore == null || p.isEmpty) return false;
    return sharedStore.delete('${p[0]}');
  });
  b.function('cacheInvalidateTag', (p, n, c) {
    if (sharedStore == null || p.isEmpty) return 0;
    return sharedStore.invalidateTag('${p[0]}');
  });

  // Built-in i18n / Localization & Request Tracing
  b.function('t', (p, n, c) {
    final key = p.isNotEmpty ? '${p[0]}' : '';
    final params = p.length > 1 && p[1] is Map
        ? (p[1] as Map).map((k, v) => MapEntry('$k', v))
        : <String, Object?>{};
    final loc = activeLocale ?? i18n?.resolveLocale(request) ?? 'en';
    final fallback = n['fallback']?.toString();
    return i18n?.translate(loc, key, params: params, fallback: fallback) ??
        fallback ??
        key;
  });
  b.function(
    'locale',
    (p, n, c) => activeLocale ?? i18n?.resolveLocale(request) ?? 'en',
  );
  b.function(
    'dir',
    (p, n, c) => QudsWebI18n.directionFor(
      activeLocale ?? i18n?.resolveLocale(request) ?? 'en',
    ),
  );
  b.function(
    'requestId',
    (p, n, c) =>
        requestTrace?.requestId ?? request.header('x-request-id') ?? '',
  );

  // ---------------------------------------------------------------------------
  // QUDS-116 Declarative Route, Controller & Middleware Decorators
  // ---------------------------------------------------------------------------
  void registerTopRouteDecorator(String name, String method) {
    b.decorator(name, (p, n, c) {
      if (p.isEmpty) {
        throw QudsRuntimeException(
          '@web.$name requires a route pattern (e.g. `@web.$name("/api/items")`).',
          c.span,
        );
      }
      final fullPattern = joinRoutePath('', '${p[0]}');
      if (p.length >= 2 && p[1] is QudsCallable) {
        if (routeRegistry == null) {
          throw QudsRuntimeException(
            'web.$name() can only register routes inside `routes.quds`.',
            c.span,
          );
        }
        routeRegistry.routes.add(QudsExplicitRouteDef(
          method: method,
          pattern: fullPattern,
          handler: adaptRouteHandler(p[1]!),
        ));
        return p[1];
      }
      return makeRouteDecorator(method, fullPattern);
    });
  }

  registerTopRouteDecorator('get', 'GET');
  registerTopRouteDecorator('put', 'PUT');
  registerTopRouteDecorator('patch', 'PATCH');
  registerTopRouteDecorator('delete', 'DELETE');
  registerTopRouteDecorator('any', '*');

  b.decorator('controller', (p, n, c) {
    final prefix = p.isNotEmpty ? '${p[0]}' : '${n['prefix'] ?? ''}';
    return QudsNativeFunction(
      'web.controller',
      (innerPos, innerNamed, innerCtx) async {
        if (innerPos.isEmpty || innerPos[0] is! QudsClass) {
          throw QudsRuntimeException(
            '@web.controller("$prefix") must decorate a class declaration.',
            innerCtx.span,
            code: 'R210',
          );
        }
        final klass = innerPos[0] as QudsClass;
        if (routeRegistry == null) {
          return klass;
        }
        final instance = await innerCtx.invokeCallable(
            klass, const [], const {}, innerCtx.span);
        if (instance is! QudsInstance) return klass;
        for (final entry in klass.methodDecorators.entries) {
          final methodName = entry.key;
          final rawMethod = klass.lookupMethod(methodName);
          if (rawMethod == null) continue;
          final routeTags = <(String, String)>[];
          final middlewareDecs = <QudsCallable>[];
          for (final dec in entry.value) {
            final tag = routeDecoratorTags[dec];
            if (tag != null) {
              routeTags.add(tag);
            } else {
              middlewareDecs.add(dec);
            }
          }
          if (routeTags.isEmpty) continue;
          Object? bound = rawMethod.bind(instance);
          for (var i = middlewareDecs.length - 1; i >= 0; i--) {
            bound = await innerCtx.invokeCallable(
                middlewareDecs[i], [bound], const {}, innerCtx.span);
          }
          if (bound is! QudsCallable) {
            throw QudsRuntimeException(
              'Controller middleware decorator on `${klass.name}.$methodName` must return a callable.',
              innerCtx.span,
              code: 'R210',
            );
          }
          final adapted = adaptRouteHandler(bound);
          for (final (method, subPattern) in routeTags) {
            routeRegistry.routes.add(QudsExplicitRouteDef(
              method: method,
              pattern: joinRoutePath(prefix, subPattern),
              handler: adapted,
            ));
          }
        }
        return klass;
      },
      isSync: false,
      isDecorator: true,
    );
  });

  b.decorator('auth', (p, n, c) {
    QudsNativeFunction wrapAuth(
      QudsCallable target, {
      String? role,
      List<String> roles = const [],
      String? policy,
      String? sessionKey,
      String? redirectTo,
    }) {
      final adapted = adaptRouteHandler(target);
      final allRoles = <String>[
        if (role != null && role.isNotEmpty) role,
        ...roles,
      ];
      return QudsNativeFunction(
        target.name,
        (callPos, callNamed, callCtx) async {
          final current = resolveAuthenticatedPrincipal(sessionKey);
          if (current == null) {
            if (redirectTo != null && redirectTo.isNotEmpty) {
              response.statusCode = 302;
              response.headers['location'] = redirectTo;
              response.setBodyText('',
                  contentType: 'text/plain; charset=utf-8');
              response.aborted = true;
              throw QudsWebAbortSignal(
                  statusCode: 302, message: 'Redirect to $redirectTo');
            }
            const payload = {
              'error': 'Authentication required.',
              'status': 401,
            };
            response.statusCode = 401;
            response.setBodyText(jsonEncode(payload),
                contentType: 'application/json; charset=utf-8');
            response.aborted = true;
            throw const QudsWebAbortSignal(
              statusCode: 401,
              message: 'Authentication required.',
              jsonPayload: payload,
            );
          }
          final userMap = current is Map
              ? current.map((k, v) => MapEntry('$k', v))
              : <String, Object?>{'value': current};
          if (allRoles.isNotEmpty &&
              !QudsAuthPolicyRegistry.userHasAnyRole(userMap, allRoles)) {
            final payload = {
              'error': 'Forbidden: requires role "${allRoles.join(', ')}".',
              'status': 403,
            };
            response.statusCode = 403;
            response.setBodyText(jsonEncode(payload),
                contentType: 'application/json; charset=utf-8');
            response.aborted = true;
            throw QudsWebAbortSignal(
              statusCode: 403,
              message: 'Forbidden: requires role "${allRoles.join(', ')}".',
              jsonPayload: payload,
            );
          }
          if (policy != null && policy.isNotEmpty) {
            final ok = authPolicies != null &&
                authPolicies.evaluate(policy, userMap, request);
            if (!ok) {
              final payload = {
                'error': 'Forbidden: policy "$policy" denied.',
                'status': 403,
              };
              response.statusCode = 403;
              response.setBodyText(jsonEncode(payload),
                  contentType: 'application/json; charset=utf-8');
              response.aborted = true;
              throw QudsWebAbortSignal(
                statusCode: 403,
                message: 'Forbidden: policy "$policy" denied.',
                jsonPayload: payload,
              );
            }
          }
          return callCtx.invokeCallable(
              adapted, callPos, callNamed, callCtx.span);
        },
        isSync: false,
      );
    }

    if (p.length == 1 && p[0] is QudsCallable && n.isEmpty) {
      return wrapAuth(p[0] as QudsCallable);
    }
    final role = n['role']?.toString() ?? (p.isNotEmpty ? '${p[0]}' : null);
    final roles = <String>[
      if (n['roles'] is List)
        for (final r in n['roles'] as List) '$r',
    ];
    final policy = n['policy']?.toString();
    final sessionKey = n['sessionKey']?.toString();
    final redirectTo = n['redirect']?.toString();
    return QudsNativeFunction(
      'web.auth',
      (innerPos, _, innerCtx) {
        if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
          throw QudsRuntimeException(
            '@web.auth must decorate a route handler function.',
            innerCtx.span,
            code: 'R210',
          );
        }
        return wrapAuth(
          innerPos[0] as QudsCallable,
          role: role,
          roles: roles,
          policy: policy,
          sessionKey: sessionKey,
          redirectTo: redirectTo,
        );
      },
      isSync: true,
      isDecorator: true,
    );
  });

  b.decorator('requireFields', (p, n, c) {
    final fields = <String>[];
    for (final arg in p) {
      if (arg is List) {
        for (final item in arg) {
          fields.add('$item');
        }
      } else if (arg != null) {
        fields.add('$arg');
      }
    }
    return QudsNativeFunction(
      'web.requireFields',
      (innerPos, _, innerCtx) {
        if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
          throw QudsRuntimeException(
            '@web.requireFields must decorate a route handler function.',
            innerCtx.span,
            code: 'R210',
          );
        }
        final adapted = adaptRouteHandler(innerPos[0] as QudsCallable);
        return QudsNativeFunction(
          adapted.name,
          (callPos, callNamed, callCtx) async {
            final missing = <String>[];
            for (final f in fields) {
              final v = readInputField(f, null);
              if (v == null || (v is String && v.trim().isEmpty)) {
                missing.add(f);
              }
            }
            if (missing.isNotEmpty) {
              final payload = {
                'error': 'Missing required fields',
                'missing': missing,
                'status': 422,
              };
              response.statusCode = 422;
              response.setBodyText(jsonEncode(payload),
                  contentType: 'application/json; charset=utf-8');
              response.aborted = true;
              throw QudsWebAbortSignal(
                statusCode: 422,
                message: 'Missing required fields: ${missing.join(', ')}',
                jsonPayload: payload,
              );
            }
            return callCtx.invokeCallable(
                adapted, callPos, callNamed, callCtx.span);
          },
          isSync: false,
        );
      },
      isSync: true,
      isDecorator: true,
    );
  });

  b.decorator('withHeader', (p, n, c) {
    final headerName = p.isNotEmpty ? '${p[0]}' : '${n['name'] ?? ''}';
    final headerVal = p.length > 1 ? '${p[1]}' : '${n['value'] ?? ''}';
    return QudsNativeFunction(
      'web.withHeader',
      (innerPos, _, innerCtx) {
        if (innerPos.isEmpty || innerPos[0] is! QudsCallable) {
          throw QudsRuntimeException(
            '@web.withHeader must decorate a route handler function.',
            innerCtx.span,
            code: 'R210',
          );
        }
        final adapted = adaptRouteHandler(innerPos[0] as QudsCallable);
        return QudsNativeFunction(
          adapted.name,
          (callPos, callNamed, callCtx) async {
            if (headerName.isNotEmpty) {
              response.headers[headerName.toLowerCase()] = headerVal;
            }
            return callCtx.invokeCallable(
                adapted, callPos, callNamed, callCtx.span);
          },
          isSync: false,
        );
      },
      isSync: true,
      isDecorator: true,
    );
  });

  return b.build();
}

/// Hashes [password] with a 16-byte random salt and iterated pure-Dart SHA-256.
/// Format: `qpw$sha256$<rounds>$<saltHex>$<digestHex>`.
String hashQudsPassword(String password, {int rounds = 10000}) {
  final safeRounds = rounds.clamp(1000, 200000);
  final rng = math.Random.secure();
  final saltBytes = Uint8List.fromList(
    List<int>.generate(16, (_) => rng.nextInt(256)),
  );
  final saltHex = _bytesToHex(saltBytes);
  final digestHex = _iteratedSha256Hex(password, saltBytes, safeRounds);
  return 'qpw\$sha256\$$safeRounds\$$saltHex\$$digestHex';
}

/// Verifies [password] against a [storedHash] created by [hashQudsPassword]
/// using constant-time byte comparison.
bool verifyQudsPassword(String password, String storedHash) {
  final parts = storedHash.split(r'$');
  if (parts.length != 5 || parts[0] != 'qpw' || parts[1] != 'sha256') {
    return false;
  }
  final rounds = int.tryParse(parts[2]);
  if (rounds == null || rounds < 1) return false;
  final saltBytes = _hexToBytes(parts[3]);
  if (saltBytes == null) return false;
  final expected = parts[4];
  final actual = _iteratedSha256Hex(password, saltBytes, rounds);
  if (actual.length != expected.length) return false;
  var diff = 0;
  for (var i = 0; i < actual.length; i++) {
    diff |= actual.codeUnitAt(i) ^ expected.codeUnitAt(i);
  }
  return diff == 0;
}

String _iteratedSha256Hex(String password, Uint8List salt, int rounds) {
  final passBytes = utf8.encode(password);
  var state = _sha256(Uint8List.fromList([...salt, ...passBytes]));
  for (var i = 1; i < rounds; i++) {
    state = _sha256(Uint8List.fromList([...state, ...salt, ...passBytes]));
  }
  return _bytesToHex(state);
}

String _bytesToHex(List<int> bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

Uint8List? _hexToBytes(String hex) {
  if (hex.length.isOdd) return null;
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    final v = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    if (v == null) return null;
    out[i] = v;
  }
  return out;
}

/// Pure-Dart FIPS 180-4 SHA-256 (zero external package dependencies).
Uint8List _sha256(Uint8List input) {
  const k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];
  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final bitLen = input.length * 8;
  final padLen = ((input.length + 9 + 63) ~/ 64) * 64;
  final data = Uint8List(padLen);
  data.setAll(0, input);
  data[input.length] = 0x80;
  final bd = ByteData.sublistView(data);
  bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff);
  bd.setUint32(padLen - 4, bitLen & 0xffffffff);

  final w = Uint32List(64);
  int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  for (var offset = 0; offset < padLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(offset + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }
    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final out = Uint8List(32);
  final outBd = ByteData.sublistView(out);
  outBd.setUint32(0, h0);
  outBd.setUint32(4, h1);
  outBd.setUint32(8, h2);
  outBd.setUint32(12, h3);
  outBd.setUint32(16, h4);
  outBd.setUint32(20, h5);
  outBd.setUint32(24, h6);
  outBd.setUint32(28, h7);
  return out;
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

Map<String, Object?> _uploadedFileToMap(QudsUploadedFile f) => {
      'fieldName': f.fieldName,
      'filename': f.filename,
      'safeFilename': f.safeFilename,
      'extension': f.extension,
      'contentType': f.contentType,
      'size': f.size,
      'text': f.readAsString(),
      'bytes': f.bytes.toList(),
    };

Map<String, Object?> _collectRequestInputMap(QudsWebRequest request) {
  final out = <String, Object?>{};
  request.routeParams.forEach((k, v) => out[k] = v);
  request.queryParams.forEach((k, v) => out[k] = v);
  request.formFields.forEach((k, v) => out[k] = v);
  if (request.jsonBody is Map) {
    (request.jsonBody as Map).forEach((k, v) => out['$k'] = v);
  }
  return out;
}
