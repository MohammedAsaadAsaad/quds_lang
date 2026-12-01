/// Pure-Dart Dependency Injection container supporting `singleton`, `scoped`
/// (per-request with automatic disposal), and `transient` service lifetimes.
library;

import 'dart:async';

/// Lifetime policy for a registered service in [QudsServiceContainer].
enum QudsServiceLifetime {
  /// Created once per container and shared across all requests.
  singleton,

  /// Created once per HTTP request scope and disposed automatically when the
  /// request completes.
  scoped,

  /// Created freshly on every resolution call.
  transient,
}

typedef QudsServiceFactory = FutureOr<Object?> Function(QudsServiceScope scope);
typedef QudsServiceDisposer = FutureOr<void> Function(Object? instance);

class _ServiceRegistration {
  _ServiceRegistration({
    required this.name,
    required this.lifetime,
    required this.factory,
    this.disposer,
    this.cachedSingleton,
    this.hasSingleton = false,
  });

  final String name;
  final QudsServiceLifetime lifetime;
  final QudsServiceFactory factory;
  final QudsServiceDisposer? disposer;
  Object? cachedSingleton;
  bool hasSingleton;
}

/// Root service registry shared by a [QudsWebEngine] instance.
class QudsServiceContainer {
  final Map<String, _ServiceRegistration> _registrations = {};

  void registerSingleton(
    String name,
    QudsServiceFactory factory, {
    QudsServiceDisposer? onDispose,
  }) {
    _registrations[name] = _ServiceRegistration(
      name: name,
      lifetime: QudsServiceLifetime.singleton,
      factory: factory,
      disposer: onDispose,
    );
  }

  void registerInstance(
    String name,
    Object? instance, {
    QudsServiceDisposer? onDispose,
  }) {
    _registrations[name] = _ServiceRegistration(
      name: name,
      lifetime: QudsServiceLifetime.singleton,
      factory: (_) => instance,
      disposer: onDispose,
      cachedSingleton: instance,
      hasSingleton: true,
    );
  }

  void registerScoped(
    String name,
    QudsServiceFactory factory, {
    QudsServiceDisposer? onDispose,
  }) {
    _registrations[name] = _ServiceRegistration(
      name: name,
      lifetime: QudsServiceLifetime.scoped,
      factory: factory,
      disposer: onDispose,
    );
  }

  void registerTransient(String name, QudsServiceFactory factory) {
    _registrations[name] = _ServiceRegistration(
      name: name,
      lifetime: QudsServiceLifetime.transient,
      factory: factory,
    );
  }

  bool isRegistered(String name) => _registrations.containsKey(name);

  List<String> get registeredNames => _registrations.keys.toList()..sort();

  /// Creates an isolated per-request [QudsServiceScope].
  QudsServiceScope createScope() => QudsServiceScope._(this);

  /// Disposes all materialized singleton instances (called on server shutdown).
  Future<void> disposeSingletons() async {
    for (final reg in _registrations.values) {
      if (reg.lifetime == QudsServiceLifetime.singleton &&
          reg.hasSingleton &&
          reg.disposer != null) {
        try {
          await reg.disposer!(reg.cachedSingleton);
        } catch (_) {}
      }
      if (reg.lifetime == QudsServiceLifetime.singleton) {
        reg.hasSingleton = false;
        reg.cachedSingleton = null;
      }
    }
  }
}

/// Request-scoped service resolver that caches `scoped` services for the
/// duration of a single HTTP request and disposes them cleanly on completion.
class QudsServiceScope {
  QudsServiceScope._(this._container);

  final QudsServiceContainer _container;
  final Map<String, Object?> _scopedInstances = {};
  final Set<String> _resolving = {};
  bool _disposed = false;

  bool get isDisposed => _disposed;

  Future<Object?> resolve(String name) async {
    if (_disposed) {
      throw StateError('Cannot resolve service "$name" from a disposed scope.');
    }
    final reg = _container._registrations[name];
    if (reg == null) {
      throw StateError('Service "$name" is not registered.');
    }
    if (reg.lifetime == QudsServiceLifetime.singleton && reg.hasSingleton) {
      return reg.cachedSingleton;
    }
    if (reg.lifetime == QudsServiceLifetime.scoped &&
        _scopedInstances.containsKey(name)) {
      return _scopedInstances[name];
    }
    if (!_resolving.add(name)) {
      throw StateError(
          'Circular service dependency detected involving "$name".');
    }
    try {
      final instance = await reg.factory(this);
      if (reg.lifetime == QudsServiceLifetime.singleton) {
        reg.cachedSingleton = instance;
        reg.hasSingleton = true;
      } else if (reg.lifetime == QudsServiceLifetime.scoped) {
        _scopedInstances[name] = instance;
      }
      return instance;
    } finally {
      _resolving.remove(name);
    }
  }

  /// Synchronous resolution helper for already-created singletons/scoped
  /// services or synchronous factories.
  Object? resolveSync(String name) {
    if (_disposed) {
      throw StateError('Cannot resolve service "$name" from a disposed scope.');
    }
    final reg = _container._registrations[name];
    if (reg == null) {
      throw StateError('Service "$name" is not registered.');
    }
    if (reg.lifetime == QudsServiceLifetime.singleton && reg.hasSingleton) {
      return reg.cachedSingleton;
    }
    if (reg.lifetime == QudsServiceLifetime.scoped &&
        _scopedInstances.containsKey(name)) {
      return _scopedInstances[name];
    }
    if (!_resolving.add(name)) {
      throw StateError(
          'Circular service dependency detected involving "$name".');
    }
    try {
      final res = reg.factory(this);
      if (res is Future) {
        throw StateError(
          'Service "$name" has an async factory; resolve it with await.',
        );
      }
      if (reg.lifetime == QudsServiceLifetime.singleton) {
        reg.cachedSingleton = res;
        reg.hasSingleton = true;
      } else if (reg.lifetime == QudsServiceLifetime.scoped) {
        _scopedInstances[name] = res;
      }
      return res;
    } finally {
      _resolving.remove(name);
    }
  }

  /// Disposes all `scoped` instances created in this request scope in reverse
  /// registration order.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final entries = _scopedInstances.entries.toList().reversed;
    _scopedInstances.clear();
    for (final entry in entries) {
      final reg = _container._registrations[entry.key];
      if (reg?.disposer != null) {
        try {
          await reg!.disposer!(entry.value);
        } catch (_) {}
      }
    }
  }
}
