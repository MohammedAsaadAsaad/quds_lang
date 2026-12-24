/// Runtime value representations and events for the embedded Quds interpreter.
///
/// Pure Dart (zero `dart:io` imports) so values can be inspected directly in
/// Flutter Desktop, Mobile, Web, and Dart CLI applications.
library;

import 'dart:async';

import '../ast.dart';
import '../regex_groups.dart';
import '../source.dart';
import 'environment.dart';
import 'exceptions.dart';

/// Context passed into native / host functions invoked from Quds code.
class QudsCallContext {
  const QudsCallContext({
    required this.span,
    required this.functionName,
    required this.emitOutput,
    required this.emitPrint,
    required this.invokeCallable,
    this.interactiveInputs = const {},
  });

  final SourceSpan span;
  final String functionName;
  final void Function(Object output) emitOutput;
  final void Function(String line) emitPrint;
  final Future<Object?> Function(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) invokeCallable;
  final Map<String, Object?> interactiveInputs;
}

/// Signature for a native or host-provided function callable from Quds.
typedef QudsHostCallback = FutureOr<Object?> Function(
  List<Object?> positional,
  Map<String, Object?> named,
  QudsCallContext context,
);

/// Sentinel representing Quds `missing` (QUDS-083).
final class QudsMissing {
  const QudsMissing._();
  static const instance = QudsMissing._();

  @override
  String toString() => 'missing';
}

/// Quds `Optional<T>` value distinguishing omitted arguments from `null`.
final class QudsOptional {
  const QudsOptional.present(this.value) : isPresent = true;
  const QudsOptional.missing()
      : value = null,
        isPresent = false;

  final Object? value;
  final bool isPresent;
  bool get isMissing => !isPresent;

  Object? get valueOrNull => isPresent ? value : null;

  Object? orElse(Object? fallback) => isPresent ? value : fallback;

  @override
  bool operator ==(Object other) =>
      other is QudsOptional &&
      other.isPresent == isPresent &&
      qudsEquals(other.value, value);

  @override
  int get hashCode => Object.hash(isPresent, value);

  @override
  String toString() =>
      isPresent ? 'present(${qudsFormatValue(value)})' : 'missing';
}

/// First-class Quds `Future` wrapper that avoids Dart's automatic flattening
/// of `Future<Future<T>>` when an async evaluator returns an unawaited call.
final class QudsFuture {
  const QudsFuture(this.future);
  final Future<Object?> future;

  @override
  String toString() => '<Future>';
}

/// Quds `Result<T, E>` (`Ok(v)` / `Error(e)`).
final class QudsResult {
  const QudsResult.ok(this.value)
      : error = null,
        isOk = true;
  const QudsResult.error(this.error)
      : value = null,
        isOk = false;

  final Object? value;
  final Object? error;
  final bool isOk;
  bool get isError => !isOk;

  Object? get valueOrNull => isOk ? value : null;
  Object? get errorOrNull => isError ? error : null;

  Object? unwrap() {
    if (isOk) return value;
    throw StateError('Called unwrap() on Error($error)');
  }

  Object? unwrapOr(Object? fallback) => isOk ? value : fallback;

  @override
  bool operator ==(Object other) =>
      other is QudsResult &&
      other.isOk == isOk &&
      (isOk ? qudsEquals(other.value, value) : qudsEquals(other.error, error));

  @override
  int get hashCode => Object.hash(isOk, isOk ? value : error);

  @override
  String toString() => isOk
      ? 'Ok(${qudsFormatValue(value)})'
      : 'Error(${qudsFormatValue(error)})';
}

/// Quds loop context exposed as `$` inside `for`, `while`, and `repeat` loops.
class QudsLoopContext {
  QudsLoopContext({
    required this.index,
    this.count,
    required this.first,
    required this.last,
    this.item,
    this.hasItem = false,
    this.prev,
    this.next,
  });

  final int index;
  final int? count;
  final bool first;
  final bool last;
  final Object? item;
  final bool hasItem;
  final Object? prev;
  final Object? next;

  int get iteration => index + 1;
  int get number => index + 1;
  bool get isFirst => first;
  bool get isLast => last;
  bool get isEven => index.isEven;
  bool get isOdd => index.isOdd;

  Object? getMember(String name, SourceSpan span) => switch (name) {
        'index' => index,
        'iteration' || 'number' => iteration,
        'item' => hasItem
            ? item
            : throw QudsRuntimeException(
                'Loop context `\$.item` is only available inside `for ... in` loops.',
                span,
              ),
        'count' => count,
        'first' || 'isFirst' => first,
        'last' || 'isLast' => last,
        'even' || 'isEven' => isEven,
        'odd' || 'isOdd' => isOdd,
        'prev' => prev,
        'next' => next,
        _ => throw QudsRuntimeException(
            'Loop context `\$` has no member `$name`.', span),
      };

  @override
  String toString() =>
      'LoopContext(index: $index, first: $first, last: $last${count != null ? ', count: $count' : ''})';
}

/// Quds range value (`start..end` inclusive or `start..<end` exclusive).
class QudsRange extends Iterable<int> {
  const QudsRange(this.start, this.end, {this.inclusive = true, this.step = 1});

  final int start;
  final int end;
  final bool inclusive;
  final int step;

  QudsRange withStep(int newStep) =>
      QudsRange(start, end, inclusive: inclusive, step: newStep);

  @override
  Iterator<int> get iterator => _QudsRangeIterator(start, end, inclusive, step);

  @override
  int get length {
    if (step == 0) return 0;
    if (step > 0) {
      final last = inclusive ? end : end - 1;
      if (last < start) return 0;
      return ((last - start) ~/ step) + 1;
    } else {
      final last = inclusive ? end : end + 1;
      if (last > start) return 0;
      return ((start - last) ~/ (-step)) + 1;
    }
  }

  bool containsValue(Object? value) {
    if (value is! num) return false;
    if (step > 0) {
      return value >= start && (inclusive ? value <= end : value < end);
    }
    return value <= start && (inclusive ? value >= end : value > end);
  }

  @override
  String toString() => inclusive ? '$start..$end' : '$start..<$end';
}

class _QudsRangeIterator implements Iterator<int> {
  _QudsRangeIterator(this.start, this.end, this.inclusive, this.step);
  final int start;
  final int end;
  final bool inclusive;
  final int step;
  int? _current;

  @override
  int get current => _current!;

  @override
  bool moveNext() {
    if (step == 0) return false;
    final next = _current == null ? start : _current! + step;
    final ok = step > 0
        ? (inclusive ? next <= end : next < end)
        : (inclusive ? next >= end : next > end);
    if (!ok) return false;
    _current = next;
    return true;
  }
}

/// Quds structural record `(a, b, name: c)`.
class QudsRecord {
  const QudsRecord(this.positional, this.named);

  final List<Object?> positional;
  final Map<String, Object?> named;

  Object? getField(String name, SourceSpan span) {
    if (named.containsKey(name)) return named[name];
    if (name.startsWith(r'$')) {
      final idx = int.tryParse(name.substring(1));
      if (idx != null && idx >= 1 && idx <= positional.length) {
        return positional[idx - 1];
      }
    }
    throw QudsRuntimeException('Record has no field `$name`.', span);
  }

  @override
  bool operator ==(Object other) {
    if (other is! QudsRecord) return false;
    if (positional.length != other.positional.length ||
        named.length != other.named.length) {
      return false;
    }
    for (var i = 0; i < positional.length; i++) {
      if (!qudsEquals(positional[i], other.positional[i])) return false;
    }
    for (final entry in named.entries) {
      if (!other.named.containsKey(entry.key)) return false;
      if (!qudsEquals(entry.value, other.named[entry.key])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(positional),
        Object.hashAllUnordered(
          named.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() {
    final parts = <String>[
      for (final v in positional) qudsFormatValue(v),
      for (final e in named.entries) '${e.key}: ${qudsFormatValue(e.value)}',
    ];
    return '(${parts.join(', ')})';
  }
}

/// Base class for all callable Quds runtime entities.
sealed class QudsCallable {
  const QudsCallable();
  String get name;
}

/// A Quds user-defined function or lambda closure.
class QudsUserFunction extends QudsCallable {
  QudsUserFunction({
    required this.name,
    required this.parameters,
    required this.closure,
    required this.span,
    this.body,
    this.expressionBody,
    this.isAsync = false,
    this.generator = '',
    this.returnType = '',
    this.receiver,
    this.definingClass,
    this.isDecorator = false,
    this.isContextManager = false,
    this.memoizeMaxSize,
    this.requires = const <ContractClause>[],
    this.ensures = const <ContractClause>[],
    Map<String, Object?>? memoCache,
  }) : memoCache =
            memoizeMaxSize != null ? (memoCache ?? <String, Object?>{}) : null;

  @override
  final String name;
  final List<Parameter> parameters;
  final QudsEnvironment closure;
  final SourceSpan span;
  final List<Statement>? body;
  final Expression? expressionBody;
  final bool isAsync;
  final String generator;
  final String returnType;
  final QudsInstance? receiver;
  final QudsClass? definingClass;
  final bool isDecorator;
  final bool isContextManager;
  final int? memoizeMaxSize;
  final List<ContractClause> requires;
  final List<ContractClause> ensures;
  final Map<String, Object?>? memoCache;

  QudsUserFunction bind(QudsInstance instance) => QudsUserFunction(
        name: name,
        parameters: parameters,
        closure: closure,
        span: span,
        body: body,
        expressionBody: expressionBody,
        isAsync: isAsync,
        generator: generator,
        returnType: returnType,
        receiver: instance,
        definingClass: definingClass,
        isDecorator: isDecorator,
        isContextManager: isContextManager,
        memoizeMaxSize: memoizeMaxSize,
        requires: requires,
        ensures: ensures,
        memoCache: memoizeMaxSize == null
            ? null
            : instance.memoCaches.putIfAbsent(name, () => <String, Object?>{}),
      );

  @override
  String toString() => '<fn $name>';
}

/// Parses `@memoize` / `@memoize(maxSize: N)` on a function/method declaration.
int? parseMemoizeMaxSize(List<Metadata> annotations) {
  for (final note in annotations) {
    if (!note.isQualified && note.name == 'memoize') {
      if (note.arguments.isEmpty) return 256;
      final val = note.arguments.single.value;
      if (val is Literal && val.value is int && (val.value as int) > 0) {
        return val.value as int;
      }
      return 256;
    }
  }
  return null;
}

/// Builds an unambiguous structural cache key for `@memoize` argument tuples.
String qudsMemoKey(List<Object?> values) {
  final buf = StringBuffer();
  void encode(Object? v) {
    if (v == null) {
      buf.write('N;');
    } else if (v is int) {
      buf.write('I:$v;');
    } else if (v is double) {
      buf.write('D:$v;');
    } else if (v is bool) {
      buf.write(v ? 'B:1;' : 'B:0;');
    } else if (v is String) {
      buf.write('S:${v.length}:$v;');
    } else if (v is QudsRecord) {
      buf.write('R(');
      for (final p in v.positional) {
        encode(p);
      }
      final keys = v.named.keys.toList()..sort();
      for (final k in keys) {
        buf.write('$k=');
        encode(v.named[k]);
      }
      buf.write(');');
    } else if (v is List) {
      buf.write('L[');
      for (final e in v) {
        encode(e);
      }
      buf.write('];');
    } else {
      buf.write('O:${v.runtimeType}:${v.hashCode}:$v;');
    }
  }

  for (final v in values) {
    encode(v);
  }
  return buf.toString();
}

/// Active handle returned by invoking a `@contextmanager` generator in the interpreter.
class QudsContextManagerHandle {
  QudsContextManagerHandle(this.value, this.closeFn);

  final Object? value;
  final Future<void> Function() closeFn;
}

/// Runtime event channel backing `event name: (...) -> void` and `raise`.
class QudsEventChannel {
  QudsEventChannel(this.name);

  final String name;
  final List<QudsCallable> listeners = [];

  @override
  String toString() => '<event $name>';
}

/// Proxy backing `super.member` dispatch inside subclass methods.
class QudsSuperProxy {
  const QudsSuperProxy(this.instance, this.superclass);

  final QudsInstance instance;
  final QudsClass superclass;
}

/// Holds overloaded Quds functions sharing the same name (QUDS-085).
class QudsOverloadSet extends QudsCallable {
  QudsOverloadSet(this.name, List<QudsUserFunction> overloads)
      : overloads = List<QudsUserFunction>.from(overloads);

  @override
  final String name;
  final List<QudsUserFunction> overloads;

  @override
  String toString() => '<fn $name (${overloads.length} overloads)>';
}

/// A Dart / host function callable from Quds.
class QudsNativeFunction extends QudsCallable {
  const QudsNativeFunction(
    this.name,
    this.callback, {
    this.requiredCapability,
    this.signature,
    this.documentation,
    this.isSync = false,
    this.isDecorator = false,
    this.usesContext = true,
    this.promotedFrom,
  });

  @override
  final String name;
  final QudsHostCallback callback;
  final String? requiredCapability;
  final String? signature;
  final String? documentation;
  final bool isSync;
  final bool isDecorator;
  final bool usesContext;
  final QudsUserFunction? promotedFrom;

  @override
  String toString() => '<native fn $name>';
}

/// Runtime accessor hook produced by a field/property decorator (QUDS-116).
class QudsFieldHook {
  const QudsFieldHook({
    this.getter,
    this.setter,
    this.onChange,
  });

  /// Optional getter wrapper: `(currentVal) -> transformedVal`.
  final QudsCallable? getter;

  /// Optional setter/validator transform: `(nextVal, [currentVal]) -> finalVal`.
  final QudsCallable? setter;

  /// Optional change observer: `(oldVal, newVal, [instance]) -> void`.
  final QudsCallable? onChange;
}

/// A namespace exposing symbols from an imported module or host object.
class QudsNamespace {
  QudsNamespace(
    this.name,
    Map<String, Object?> members, {
    this.onGetMember,
    this.onSetMember,
  }) : members = Map<String, Object?>.from(members);

  final String name;
  final Map<String, Object?> members;
  final Object? Function(String memberName)? onGetMember;
  final void Function(String memberName, Object? value, SourceSpan span)?
      onSetMember;

  bool get isMutable => onSetMember != null;

  bool hasMember(String member) =>
      member == 'loadLibrary' ||
      members.containsKey(member) ||
      onGetMember?.call(member) != null;

  Object? getMember(String member, SourceSpan span) {
    if (members.containsKey(member)) return members[member];
    final dynamicMember = onGetMember?.call(member);
    if (dynamicMember != null) return dynamicMember;
    if (member == 'loadLibrary') {
      return QudsNativeFunction(
        'loadLibrary',
        (pos, named, ctx) => null,
        isSync: true,
      );
    }
    final hints = qudsSuggestSimilar(member, members.keys);
    final suffix = hints.isEmpty
        ? ''
        : ' Did you mean ${hints.map((h) => '`$h`').join(' or ')}?';
    throw QudsRuntimeException(
      'Module `$name` has no exported member `$member`.$suffix',
      span,
      suggestions: hints,
    );
  }

  @override
  String toString() => '<module $name>';
}

/// Runtime representation of a Quds class, value class, sealed class, or enum.
class QudsClass extends QudsCallable {
  QudsClass({
    required this.name,
    required this.kind,
    required this.declaration,
    required this.definingEnv,
    this.superclass,
    this.mixins = const [],
    this.methods = const {},
    this.operators = const {},
    this.staticMethods = const {},
    this.staticFields = const {},
    this.constructors = const {},
    this.properties = const {},
    this.enumCases = const {},
    this.conversions = const [],
    Map<String, List<QudsCallable>>? methodDecorators,
    Map<String, List<QudsFieldHook>>? fieldHooks,
    this.classFactory,
  })  : methodDecorators = methodDecorators ?? <String, List<QudsCallable>>{},
        fieldHooks = fieldHooks ?? <String, List<QudsFieldHook>>{};

  @override
  final String name;
  final String kind;
  final ClassDeclaration declaration;
  final QudsEnvironment definingEnv;
  final QudsClass? superclass;
  final List<QudsClass> mixins;
  final Map<String, QudsUserFunction> methods;
  final Map<String, List<QudsUserFunction>> operators;
  final Map<String, QudsCallable> staticMethods;
  final Map<String, Object?> staticFields;
  final Map<String, ConstructorDeclaration> constructors;
  final Map<String, PropertyDeclaration> properties;
  final Map<String, QudsInstance> enumCases;
  final List<QudsUserFunction> conversions;
  final Map<String, List<QudsCallable>> methodDecorators;
  final Map<String, List<QudsFieldHook>> fieldHooks;
  QudsCallable? classFactory;
  QudsInstance? singletonInstance;

  bool get isValueClass => kind == 'value';
  bool get isEnum => kind == 'enum';
  bool get isSingleton => declaration.modifiers.contains('singleton');

  bool isSubtypeOf(String typeName) {
    if (name == typeName) return true;
    final base = _stripTypeArgs(typeName);
    if (name == base) return true;
    for (final iface in declaration.interfaces) {
      if (_stripTypeArgs(iface) == base) return true;
    }
    for (final mx in mixins) {
      if (mx.isSubtypeOf(base)) return true;
    }
    return superclass?.isSubtypeOf(base) ?? false;
  }

  QudsUserFunction? lookupMethod(String methodName) {
    final own = methods[methodName];
    if (own != null) return own;
    for (var i = mixins.length - 1; i >= 0; i--) {
      final m = mixins[i].lookupMethod(methodName);
      if (m != null) return m;
    }
    return superclass?.lookupMethod(methodName);
  }

  List<QudsCallable> lookupMethodDecorators(String methodName) {
    final own = methodDecorators[methodName];
    if (own != null && own.isNotEmpty) return own;
    for (var i = mixins.length - 1; i >= 0; i--) {
      final m = mixins[i].lookupMethodDecorators(methodName);
      if (m.isNotEmpty) return m;
    }
    return superclass?.lookupMethodDecorators(methodName) ?? const [];
  }

  List<QudsFieldHook> lookupFieldHooks(String fieldName) {
    final out = <QudsFieldHook>[];
    if (superclass != null) {
      out.addAll(superclass!.lookupFieldHooks(fieldName));
    }
    for (final mx in mixins) {
      out.addAll(mx.lookupFieldHooks(fieldName));
    }
    final own = fieldHooks[fieldName];
    if (own != null) out.addAll(own);
    return out;
  }

  bool get hasAnyFieldHooks =>
      fieldHooks.isNotEmpty ||
      (superclass?.hasAnyFieldHooks ?? false) ||
      mixins.any((m) => m.hasAnyFieldHooks);

  bool get hasAnyMethodDecorators =>
      methodDecorators.isNotEmpty ||
      (superclass?.hasAnyMethodDecorators ?? false) ||
      mixins.any((m) => m.hasAnyMethodDecorators);

  /// Collects all operator overloads for [op] across this class, mixins, and superclass.
  List<QudsUserFunction> lookupOperators(String op) {
    final out = <QudsUserFunction>[];
    final own = operators[op];
    if (own != null) out.addAll(own);
    for (var i = mixins.length - 1; i >= 0; i--) {
      out.addAll(mixins[i].lookupOperators(op));
    }
    if (superclass != null) {
      out.addAll(superclass!.lookupOperators(op));
    }
    return out;
  }

  Map<String, bool>? _fieldMutabilityCache;
  List<MapEntry<String, QudsUserFunction>>? _hierarchyMethodsCache;

  /// Cached mutability of field [fieldName] across this class, mixins, and superclasses.
  bool isFieldMutable(String fieldName) {
    final cache = _fieldMutabilityCache ??= _buildFieldMutabilityCache();
    return cache[fieldName] ?? true;
  }

  Map<String, bool> _buildFieldMutabilityCache() {
    final out = <String, bool>{};
    void collect(QudsClass? cls) {
      if (cls == null) return;
      for (final f in cls.declaration.fields) {
        out.putIfAbsent(f.name, () => f.mutable);
      }
      for (var i = cls.mixins.length - 1; i >= 0; i--) {
        collect(cls.mixins[i]);
      }
      collect(cls.superclass);
    }

    collect(this);
    return out;
  }

  /// Cached flattened method list in resolution priority order.
  List<MapEntry<String, QudsUserFunction>> get allHierarchyMethods {
    final cached = _hierarchyMethodsCache;
    if (cached != null) return cached;
    final seen = <String>{};
    final out = <MapEntry<String, QudsUserFunction>>[];
    QudsClass? cursor = this;
    while (cursor != null) {
      for (final m in cursor.methods.entries) {
        if (seen.add(m.key)) out.add(m);
      }
      for (final mix in cursor.mixins.reversed) {
        for (final m in mix.methods.entries) {
          if (seen.add(m.key)) out.add(m);
        }
      }
      cursor = cursor.superclass;
    }
    _hierarchyMethodsCache = out;
    return out;
  }

  PropertyDeclaration? lookupProperty(String propName) {
    final own = properties[propName];
    if (own != null) return own;
    for (var i = mixins.length - 1; i >= 0; i--) {
      final p = mixins[i].lookupProperty(propName);
      if (p != null) return p;
    }
    return superclass?.lookupProperty(propName);
  }

  @override
  String toString() => '<class $name>';
}

/// Runtime instance of a Quds class, value class, sealed case, or enum entry.
class QudsInstance {
  QudsInstance(this.qudsClass, Map<String, Object?> fields,
      {this.enumCaseName, this.enumIndex})
      : fields = Map<String, Object?>.from(fields);

  final QudsClass qudsClass;
  final Map<String, Object?> fields;
  final String? enumCaseName;
  final int? enumIndex;
  final Map<String, bool> _lazyComputed = {};
  final Map<String, QudsCallable> decoratedMethods = {};
  final Map<String, Map<String, Object?>> memoCaches = {};

  bool isLazyComputed(String name) => _lazyComputed[name] ?? false;
  void markLazyComputed(String name) => _lazyComputed[name] = true;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! QudsInstance) return false;
    if (qudsClass.isEnum) {
      return other.qudsClass.name == qudsClass.name &&
          other.enumCaseName == enumCaseName;
    }
    if (qudsClass.isValueClass && other.qudsClass.name == qudsClass.name) {
      if (fields.length != other.fields.length) return false;
      for (final entry in fields.entries) {
        if (!other.fields.containsKey(entry.key)) return false;
        if (!qudsEquals(entry.value, other.fields[entry.key])) return false;
      }
      return true;
    }
    return false;
  }

  @override
  int get hashCode {
    if (qudsClass.isEnum) return Object.hash(qudsClass.name, enumCaseName);
    if (qudsClass.isValueClass) {
      return Object.hash(
        qudsClass.name,
        Object.hashAllUnordered(
          fields.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
    }
    return identityHashCode(this);
  }

  @override
  String toString() {
    if (qudsClass.isEnum && enumCaseName != null) {
      return '${qudsClass.name}.$enumCaseName';
    }
    final rendered = fields.entries
        .where((e) => !e.key.startsWith('_'))
        .map((e) => '${e.key}: ${qudsFormatValue(e.value)}')
        .join(', ');
    return '${qudsClass.name}($rendered)';
  }
}

/// Snapshot of a single variable inside `QudsSession.workspace`.
class QudsWorkspaceEntry {
  const QudsWorkspaceEntry({
    required this.name,
    required this.value,
    required this.typeName,
    required this.mutable,
    required this.summary,
  });

  final String name;
  final Object? value;
  final String typeName;
  final bool mutable;
  final String summary;

  Map<String, Object?> toJson() => {
        'name': name,
        'typeName': typeName,
        'mutable': mutable,
        'summary': summary,
      };
}

/// Structured events emitted live by `QudsSession` during execution.
abstract class QudsRuntimeEvent {
  const QudsRuntimeEvent();
}

class QudsPrintEvent extends QudsRuntimeEvent {
  const QudsPrintEvent(this.text, {this.span});
  final String text;
  final SourceSpan? span;
}

class QudsOutputEvent extends QudsRuntimeEvent {
  const QudsOutputEvent(this.output, {this.span});
  final Object output;
  final SourceSpan? span;
}

class QudsErrorEvent extends QudsRuntimeEvent {
  const QudsErrorEvent(this.error);
  final Object error;
}

class QudsStepProgressEvent extends QudsRuntimeEvent {
  const QudsStepProgressEvent(this.stepsExecuted, this.span);
  final int stepsExecuted;
  final SourceSpan span;
}

/// Structural / Quds-compatible equality helper.
bool qudsEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!qudsEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!qudsEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is Set && b is Set) {
    if (a.length != b.length) return false;
    for (final item in a) {
      if (!b.any((other) => qudsEquals(item, other))) return false;
    }
    return true;
  }
  return a == b;
}

/// Formats a runtime value for Quds `print` and interpolation.
String qudsFormatValue(Object? value) {
  if (value == null) return 'null';
  if (value is String) return value;
  if (value is bool || value is num || value is BigInt) return '$value';
  if (value is List) {
    return '[${value.map(qudsFormatValue).join(', ')}]';
  }
  if (value is Set) {
    return '{${value.map(qudsFormatValue).join(', ')}}';
  }
  if (value is Map) {
    final entries = value.entries
        .map((e) => '${qudsFormatValue(e.key)}: ${qudsFormatValue(e.value)}')
        .join(', ');
    return '{$entries}';
  }
  return '$value';
}

/// Concise preview string for workspace tables and debugger panels.
String qudsSummarizeValue(Object? value, {int maxLength = 80}) {
  final text = value is String ? '"$value"' : qudsFormatValue(value);
  if (text.length <= maxLength) return text;
  return '${text.substring(0, maxLength - 3)}...';
}

/// Returns the user-facing Quds type name for a runtime value.
String qudsTypeName(Object? value) {
  if (value == null) return 'Null';
  if (value is int) return 'int';
  if (value is double) return 'double';
  if (value is bool) return 'bool';
  if (value is String) return 'String';
  if (value is BigInt) return 'BigInt';
  if (value is Duration) return 'Duration';
  if (value is DateTime) return 'DateTime';
  if (value is RegExp) return 'RegExp';
  if (value is QudsRange) return 'Range<int>';
  if (value is List) return 'List (${value.length})';
  if (value is Map) return 'Map (${value.length})';
  if (value is Set) return 'Set (${value.length})';
  if (value is QudsResult) return value.isOk ? 'Ok' : 'Error';
  if (value is QudsOptional) return 'Optional';
  if (value is QudsMissing) return 'Optional<Never>';
  if (value is QudsRecord) return 'Record';
  if (value is QudsInstance) return value.qudsClass.name;
  if (value is QudsClass) return 'Type<${value.name}>';
  if (value is QudsUnitValue) return value.unitType.name;
  if (value is QudsUnitType) return 'Unit<${value.name}>';
  if (value is QudsCallable) return 'Function';
  if (value is QudsNamespace) return 'Module<${value.name}>';
  if (value is QudsNamedType) return value.qudsTypeName;
  return value.runtimeType.toString();
}

/// Runtime descriptor for a Quds `unit` family (callable as `Unit(baseValue)`
/// and exposing scale factory constructors like `Distance.km(2.5)`).
class QudsUnitType extends QudsNativeFunction implements QudsMemberObject {
  QudsUnitType({
    required String name,
    required this.underlyingType,
    required this.baseScaleName,
    required this.factors,
  }) : super(
          name,
          (pos, named, ctx) {
            if (pos.length != 1 || pos.first is! num) {
              throw QudsRuntimeException(
                  '$name(value) expects one numeric argument.', ctx.span);
            }
            final raw = pos.first as num;
            final isInt = underlyingType == 'int';
            if (isInt && raw is! int) {
              throw QudsRuntimeException(
                  '$name wraps int, got ${raw.runtimeType}.', ctx.span);
            }
            return QudsUnitValue(
              QudsUnitType._ref(name, underlyingType, baseScaleName, factors),
              isInt ? raw as int : raw.toDouble(),
            );
          },
          isSync: true,
        );

  QudsUnitType._ref(
    String name,
    this.underlyingType,
    this.baseScaleName,
    this.factors,
  ) : super(name, (pos, named, ctx) => null, isSync: true);

  final String underlyingType;
  final String baseScaleName;
  final Map<String, num> factors;

  bool get isInt => underlyingType == 'int';

  @override
  String get qudsTypeName => 'Unit<$name>';

  QudsUnitValue wrapBase(num baseValue) =>
      QudsUnitValue(this, isInt ? baseValue.toInt() : baseValue.toDouble());

  QudsUnitValue fromScale(String scale, num amount, SourceSpan span) {
    final factor = factors[scale];
    if (factor == null) {
      throw QudsRuntimeException(
          'Unknown scale `$scale` on unit `$name`.', span);
    }
    if (isInt) {
      if (amount is! int) {
        throw QudsRuntimeException(
            'Unit `$name` wraps int and cannot accept `$amount`.', span);
      }
      return QudsUnitValue(this, amount * (factor as int));
    }
    return QudsUnitValue(this, amount.toDouble() * factor.toDouble());
  }

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    if (factors.containsKey(memberName)) {
      return QudsNativeFunction(
        '$name.$memberName',
        (pos, named, ctx) {
          if (pos.length != 1 || pos.first is! num) {
            throw QudsRuntimeException(
                '$name.$memberName(value) expects one numeric argument.',
                ctx.span);
          }
          return fromScale(memberName, pos.first as num, ctx.span);
        },
        isSync: true,
      );
    }
    throw QudsRuntimeException(
        'Unit `$name` has no scale `$memberName`.', span);
  }
}

/// Runtime value of a compile-time `unit` family (e.g. `2.5km` -> `2500.0`).
class QudsUnitValue implements QudsMemberObject {
  const QudsUnitValue(this.unitType, this.value);

  final QudsUnitType unitType;
  final num value;

  @override
  String get qudsTypeName => unitType.name;

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    if (memberName == 'value') return value;
    if (memberName == 'toString') {
      return QudsNativeFunction(
        'toString',
        (pos, named, ctx) => toString(),
        isSync: true,
      );
    }
    throw QudsRuntimeException(
        'Unit `${unitType.name}` has no member `$memberName`.', span);
  }

  @override
  bool operator ==(Object other) =>
      other is QudsUnitValue &&
      other.unitType.name == unitType.name &&
      other.value == value;

  @override
  int get hashCode => Object.hash(unitType.name, value);

  @override
  String toString() => '$value';
}

/// Runtime value of a compile-time 1-to-1 `bijection` declaration.
class QudsBijection implements QudsMemberObject {
  QudsBijection({
    required this.name,
    required this.leftType,
    required this.rightType,
    required this.forward,
    required this.backward,
    required this.lefts,
    required this.rights,
    this.toRightAccessor,
    this.toLeftAccessor,
  });

  final String name;
  final String leftType;
  final String rightType;
  final Map<Object?, Object?> forward;
  final Map<Object?, Object?> backward;
  final List<Object?> lefts;
  final List<Object?> rights;
  final String? toRightAccessor;
  final String? toLeftAccessor;

  @override
  String get qudsTypeName => name;

  bool _matchesSide(Object? value, String sideType) => switch (sideType) {
        'int' => value is int,
        'double' => value is double,
        'num' => value is num,
        'String' => value is String,
        'bool' => value is bool,
        _ => true,
      };

  Object? lookupDirect(Object? key, SourceSpan span) {
    if (leftType == rightType) {
      throw QudsRuntimeException(
        'Ambiguous bijection lookup on `$name` (both sides are `$leftType`); use `$name.forward[...]` or `$name.backward[...]`.',
        span,
      );
    }
    final isLeft = _matchesSide(key, leftType);
    final isRight = _matchesSide(key, rightType);
    if (isLeft && !isRight) return forward[key];
    if (isRight && !isLeft) return backward[key];
    throw QudsRuntimeException(
      'Bijection `$name` expects `$leftType` or `$rightType`, got `${key.runtimeType}`.',
      span,
    );
  }

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    switch (memberName) {
      case 'forward':
        return Map<Object?, Object?>.unmodifiable(forward);
      case 'backward':
        return Map<Object?, Object?>.unmodifiable(backward);
      case 'lefts':
        return List<Object?>.unmodifiable(lefts);
      case 'rights':
        return List<Object?>.unmodifiable(rights);
      case 'length':
        return forward.length;
      case 'containsLeft':
        return QudsNativeFunction(
          '$name.containsLeft',
          (pos, named, ctx) => pos.isNotEmpty && forward.containsKey(pos.first),
          isSync: true,
        );
      case 'containsRight':
        return QudsNativeFunction(
          '$name.containsRight',
          (pos, named, ctx) =>
              pos.isNotEmpty && backward.containsKey(pos.first),
          isSync: true,
        );
    }
    if (toRightAccessor != null && memberName == toRightAccessor) {
      return QudsNativeFunction(
        '$name.$memberName',
        (pos, named, ctx) => pos.isEmpty ? null : forward[pos.first],
        isSync: true,
      );
    }
    if (toLeftAccessor != null && memberName == toLeftAccessor) {
      return QudsNativeFunction(
        '$name.$memberName',
        (pos, named, ctx) => pos.isEmpty ? null : backward[pos.first],
        isSync: true,
      );
    }
    throw QudsRuntimeException(
        'Bijection `$name` has no member `$memberName`.', span);
  }
}

/// Runtime type object for a `flags` bitflag declaration.
class QudsFlagsType implements QudsMemberObject {
  QudsFlagsType({
    required this.name,
    required this.usesBigInt,
    required this.baseFlags,
    required this.members,
    required this.allMask,
  });

  final String name;
  final bool usesBigInt;
  final List<(String, BigInt)> baseFlags;
  final Map<String, BigInt> members;
  final BigInt allMask;

  @override
  String get qudsTypeName => 'Flags<$name>';

  QudsFlagsValue wrap(BigInt mask) => QudsFlagsValue(this, mask);

  QudsFlagsValue? tryFromBits(Object? raw) {
    final BigInt v;
    if (usesBigInt) {
      if (raw is! BigInt) return null;
      v = raw;
    } else {
      if (raw is! int) return null;
      v = BigInt.from(raw);
    }
    if (v.isNegative || (v & ~allMask) != BigInt.zero) return null;
    return QudsFlagsValue(this, v);
  }

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    final mask = members[memberName];
    if (mask != null) return QudsFlagsValue(this, mask);
    if (memberName == 'fromNames') {
      return QudsNativeFunction(
        '$name.fromNames',
        (pos, named, ctx) {
          if (pos.length != 1 || pos.first is! List) {
            throw QudsRuntimeException(
                '$name.fromNames(names) expects a List<String>.', ctx.span);
          }
          var acc = BigInt.zero;
          for (final item in pos.first as List) {
            if (item is! String || !members.containsKey(item)) {
              throw QudsThrownValue(
                ArgumentError('Unknown flag $item for $name'),
                ctx.span,
                const [],
              );
            }
            acc |= members[item]!;
          }
          return QudsFlagsValue(this, acc);
        },
        isSync: true,
      );
    }
    throw QudsRuntimeException(
        'Flags `$name` has no member `$memberName`.', span);
  }
}

/// Runtime value of a type-safe `flags` bitflag set.
class QudsFlagsValue implements QudsMemberObject {
  const QudsFlagsValue(this.flagsType, this.mask);

  final QudsFlagsType flagsType;
  final BigInt mask;

  Object get bits => flagsType.usesBigInt ? mask : mask.toInt();

  bool containsFlag(QudsFlagsValue other) => (mask & other.mask) == other.mask;

  List<String> get names => [
        for (final (fname, bit) in flagsType.baseFlags)
          if ((mask & bit) != BigInt.zero) fname,
      ];

  @override
  String get qudsTypeName => flagsType.name;

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    switch (memberName) {
      case 'bits':
        return bits;
      case 'isEmpty':
        return mask == BigInt.zero;
      case 'isNotEmpty':
        return mask != BigInt.zero;
      case 'names':
        return names;
      case 'contains':
        return QudsNativeFunction(
          '${flagsType.name}.contains',
          (pos, named, ctx) {
            if (pos.length != 1 ||
                pos.first is! QudsFlagsValue ||
                (pos.first as QudsFlagsValue).flagsType.name !=
                    flagsType.name) {
              throw QudsRuntimeException(
                  '${flagsType.name}.contains(...) expects ${flagsType.name}.',
                  ctx.span);
            }
            return containsFlag(pos.first as QudsFlagsValue);
          },
          isSync: true,
        );
      case 'toString':
        return QudsNativeFunction(
          'toString',
          (pos, named, ctx) => toString(),
          isSync: true,
        );
    }
    throw QudsRuntimeException(
        'Flags `${flagsType.name}` has no member `$memberName`.', span);
  }

  @override
  bool operator ==(Object other) =>
      other is QudsFlagsValue &&
      other.flagsType.name == flagsType.name &&
      other.mask == mask;

  @override
  int get hashCode => Object.hash(flagsType.name, mask);

  @override
  String toString() => '$bits';
}

/// Runtime descriptor for a literal union type (`type HttpMethod = "GET" | "POST"`).
class QudsLiteralUnion implements QudsMemberObject {
  QudsLiteralUnion({
    required this.name,
    required this.baseType,
    required this.values,
    required this.valueSet,
  });

  final String name;
  final String baseType;
  final List<Object> values;
  final Set<Object> valueSet;

  @override
  String get qudsTypeName => name;

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    if (memberName == 'values') return List<Object>.unmodifiable(values);
    throw QudsRuntimeException(
        'Literal union `$name` has no member `$memberName`.', span);
  }

  @override
  String toString() => 'type $name';
}

/// Runtime wrapper for a compile-time validated typed regex literal (`regex"..."`).
class QudsRegexValue implements QudsMemberObject {
  QudsRegexValue(this.info) : raw = info.toRegExp();

  final ParsedRegexInfo info;
  final RegExp raw;

  Object _extract(RegExpMatch m) {
    if (info.groups.isEmpty) return m.group(0)!;
    return QudsRecord(
      const [],
      {for (final g in info.groups) g.name: m.namedGroup(g.name)},
    );
  }

  @override
  String get qudsTypeName => info.qudsType;

  @override
  Object? resolveMember(String memberName, SourceSpan span) {
    switch (memberName) {
      case 'pattern':
        return raw.pattern;
      case 'raw':
        return raw;
      case 'matches':
        return QudsNativeFunction(
          'QudsRegex.matches',
          (pos, named, ctx) {
            if (pos.isEmpty || pos.first is! String) {
              throw QudsRuntimeException(
                  'matches() expects a String argument.', ctx.span);
            }
            return raw.hasMatch(pos.first as String);
          },
          isSync: true,
        );
      case 'exactMatch':
        return QudsNativeFunction(
          'QudsRegex.exactMatch',
          (pos, named, ctx) {
            if (pos.isEmpty || pos.first is! String) {
              throw QudsRuntimeException(
                  'exactMatch() expects a String argument.', ctx.span);
            }
            final input = pos.first as String;
            final m = raw.matchAsPrefix(input);
            return m != null && m.end == input.length;
          },
          isSync: true,
        );
      case 'parse':
        return QudsNativeFunction(
          'QudsRegex.parse',
          (pos, named, ctx) {
            if (pos.isEmpty || pos.first is! String) {
              throw QudsRuntimeException(
                  'parse() expects a String argument.', ctx.span);
            }
            final m = raw.firstMatch(pos.first as String);
            return m == null ? null : _extract(m);
          },
          isSync: true,
        );
      case 'parseAll':
        return QudsNativeFunction(
          'QudsRegex.parseAll',
          (pos, named, ctx) {
            if (pos.isEmpty || pos.first is! String) {
              throw QudsRuntimeException(
                  'parseAll() expects a String argument.', ctx.span);
            }
            return raw.allMatches(pos.first as String).map(_extract).toList();
          },
          isSync: true,
        );
      case 'replaceAll':
        return QudsNativeFunction(
          'QudsRegex.replaceAll',
          (pos, named, ctx) {
            if (pos.length < 2 || pos[0] is! String || pos[1] is! String) {
              throw QudsRuntimeException(
                  'replaceAll() expects (String, String).', ctx.span);
            }
            return (pos[0] as String).replaceAll(raw, pos[1] as String);
          },
          isSync: true,
        );
      case 'replaceFirst':
        return QudsNativeFunction(
          'QudsRegex.replaceFirst',
          (pos, named, ctx) {
            if (pos.length < 2 || pos[0] is! String || pos[1] is! String) {
              throw QudsRuntimeException(
                  'replaceFirst() expects (String, String).', ctx.span);
            }
            return (pos[0] as String).replaceFirst(raw, pos[1] as String);
          },
          isSync: true,
        );
      case 'split':
        return QudsNativeFunction(
          'QudsRegex.split',
          (pos, named, ctx) {
            if (pos.isEmpty || pos.first is! String) {
              throw QudsRuntimeException(
                  'split() expects a String argument.', ctx.span);
            }
            return (pos.first as String).split(raw);
          },
          isSync: true,
        );
      case 'toString':
        return QudsNativeFunction(
          'QudsRegex.toString',
          (pos, named, ctx) => toString(),
          isSync: true,
        );
    }
    throw QudsRuntimeException('QudsRegex has no member `$memberName`.', span);
  }

  @override
  String toString() => 'QudsRegex(${raw.pattern})';
}

/// Interface for runtime objects that expose a custom Quds type name.
abstract interface class QudsNamedType {
  String get qudsTypeName;
}

/// Interface for runtime objects that expose custom Quds members & methods
/// directly across the AST evaluator and Bytecode VMs.
abstract interface class QudsMemberObject implements QudsNamedType {
  Object? resolveMember(String name, SourceSpan span);
}

String _stripTypeArgs(String type) {
  var cleaned = type.trim();
  if (cleaned.startsWith('readonly ')) {
    cleaned = cleaned.substring('readonly '.length).trim();
  }
  if (cleaned.endsWith('?')) cleaned = cleaned.substring(0, cleaned.length - 1);
  final lt = cleaned.indexOf('<');
  return lt < 0 ? cleaned : cleaned.substring(0, lt).trim();
}
