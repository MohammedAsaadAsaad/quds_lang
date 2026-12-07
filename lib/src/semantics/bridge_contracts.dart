part of '../semantics.dart';

/// Stable provider ABI for the supported top-level computed-default slice.
bool supportsProviderDefaults(FunctionDeclaration function) =>
    function.visibility != 'private' &&
    !function.name.startsWith('_') &&
    !function.span.file.startsWith('quds:') &&
    (function.returnType != null || function.expressionBody != null) &&
    function.generator.isEmpty &&
    function.parameters.any((p) => p.needsAdapter) &&
    _providerDefaultsAreSynchronous(function) &&
    !function.parameters.any((p) => p.variadic || p.type.contains(' & ')) &&
    portableParameterLayout(function.parameters);

bool portableParameterLayout(List<Parameter> parameters) {
  var optional = false;
  var positionalOptional = false;
  var named = false;
  for (final parameter in parameters) {
    positionalOptional |= parameter.kind == ParameterKind.optionalPositional;
    named |= parameter.isNamed;
    if (parameter.defaultValue != null) {
      optional = true;
    } else if (optional && parameter.kind != ParameterKind.requiredNamed) {
      return false;
    }
  }
  return !(positionalOptional && named);
}

/// A stored value whose groups cannot be one Dart function. Calls pass
/// `(List<Object?>, List<bool>)` in signature order and the provider applies
/// defaults. A named default followed by a required positional parameter stays
/// a reordered Dart signature.
bool packetValueLayout(List<Parameter> parameters) {
  final positionalOptional = parameters
      .any((parameter) => parameter.kind == ParameterKind.optionalPositional);
  final named = parameters.any((parameter) => parameter.isNamed);
  if (positionalOptional && named) return true;
  if (!parameters.any((parameter) => parameter.variadic)) return false;
  return parameters.any((parameter) =>
      parameter.defaultValue != null ||
      parameter.kind == ParameterKind.optionalPositional ||
      parameter.isNamed);
}

/// Positional and variadic slots, then named slots. Matches [_callableSignature].
List<Parameter> packetSlots(List<Parameter> parameters) {
  final positional = <Parameter>[];
  final named = <Parameter>[];
  for (final parameter in parameters) {
    final namedSlot = parameter.kind == ParameterKind.requiredNamed ||
        (parameter.defaultValue != null &&
            parameter.kind != ParameterKind.optionalPositional &&
            !parameter.variadic);
    if (namedSlot) {
      named.add(parameter);
    } else {
      positional.add(parameter);
    }
  }
  return [...positional, ...named];
}

bool packetSignature(List<FunctionParameterShape> parameters) {
  final positionalOptional = parameters.any((parameter) =>
      parameter.optional && !parameter.named && !parameter.variadic);
  final named = parameters.any((parameter) => parameter.named);
  if (positionalOptional && named) return true;
  if (!parameters.any((parameter) => parameter.variadic)) return false;
  return parameters.any((parameter) => parameter.optional || parameter.named);
}

bool _providerDefaultsAreSynchronous(FunctionDeclaration function) {
  var synchronous = true;
  for (final parameter in function.parameters) {
    final value = parameter.defaultValue;
    if (value == null) continue;
    walkAst(value, (node) {
      if (node is AwaitExpression) synchronous = false;
    });
  }
  return synchronous;
}

String providerDefaultBridgeName(FunctionDeclaration function) =>
    r'$QudsDefault' +
    sha256Hex(utf8.encode(jsonEncode([
      function.name,
      function.returnType,
      function.isAsync,
      for (final p in function.typeParameters) [p.name, p.bound],
      for (final p in function.parameters)
        [p.name, p.type, p.defaultValue != null, p.kind.name],
    ]))).substring(0, 20);

/// Direct unions have a checked payload ABI at top-level library boundaries.
bool directUnionType(String type) =>
    type.contains(' | ') &&
    functionTypeParts(type) == null &&
    !type.contains('<') &&
    !type.contains('(') &&
    !type.startsWith('readonly ');

/// Returns true if [type] contains only union shapes that can be soundly
/// marshaled across library boundaries via checked structural wire adapters.
bool supportsUnionBoundaryType(String type,
    {Set<String> typeParams = const {}}) {
  final t = type.trim();
  if (t.isEmpty) return true;
  if (!t.contains(' | ')) return !t.contains(' & ');
  if (t.startsWith('readonly ') || t.contains(' & ')) return false;
  if (directUnionType(t)) {
    if (typeParams.isEmpty) return true;
    for (final arm in t.split(' | ')) {
      final base = nonNullableType(arm.trim());
      if (typeParams.contains(base)) return false;
    }
    return true;
  }
  if (t.endsWith('?')) {
    return supportsUnionBoundaryType(t.substring(0, t.length - 1),
        typeParams: typeParams);
  }
  final fn = functionTypeParts(t);
  if (fn != null) {
    final (paramsText, ret) = fn;
    if (paramsText.contains('[') || paramsText.contains('{')) return false;
    final params = paramsText.trim().isEmpty
        ? const <String>[]
        : splitTypeList(paramsText);
    for (final rawParam in params) {
      final colon = rawParam.indexOf(':');
      final pType =
          colon >= 0 ? rawParam.substring(colon + 1).trim() : rawParam.trim();
      if (!supportsUnionBoundaryType(pType, typeParams: typeParams)) {
        return false;
      }
    }
    return ret.trim() == 'void' ||
        supportsUnionBoundaryType(ret, typeParams: typeParams);
  }
  final open = t.indexOf('<');
  if (open > 0 && t.endsWith('>')) {
    final head = t.substring(0, open).trim();
    final args = splitTypeList(t.substring(open + 1, t.length - 1));
    if (const {'List', 'Set', 'Iterable', 'Future', 'Optional'}
            .contains(head) &&
        args.length == 1) {
      return supportsUnionBoundaryType(args.single, typeParams: typeParams);
    }
    if (const {'Map', 'Result'}.contains(head) && args.length == 2) {
      return supportsUnionBoundaryType(args[0], typeParams: typeParams) &&
          supportsUnionBoundaryType(args[1], typeParams: typeParams);
    }
  }
  return false;
}

String _expandUnionAliases(String type, Map<String, String> aliases) {
  if (aliases.isEmpty) return type;
  var current = type.trim();
  for (var i = 0; i < aliases.length; i++) {
    var next = current;
    final readonly = next.startsWith('readonly ');
    if (readonly) next = next.substring(9).trim();
    final nullable = next.endsWith('?');
    if (nullable) next = next.substring(0, next.length - 1).trim();
    if (aliases.containsKey(next)) {
      var target = aliases[next]!;
      if (nullable && !target.endsWith('?')) target = '$target?';
      if (readonly && !target.startsWith('readonly ')) {
        target = 'readonly $target';
      }
      current = target;
      continue;
    }
    final replaced = next.replaceAllMapped(
      RegExp(r'\b([A-Za-z_]\w*)\b'),
      (m) => aliases[m.group(1)!] ?? m.group(0)!,
    );
    if (replaced != next) {
      var target = replaced;
      if (nullable) target = '$target?';
      if (readonly) target = 'readonly $target';
      current = target;
      continue;
    }
    break;
  }
  return current;
}

String _effectiveUnionReturnType(
    FunctionDeclaration function, Map<String, String> aliases) {
  final raw = _expandUnionAliases(function.returnType ?? '', aliases);
  if (function.isAsync && raw.startsWith('Future<') && raw.endsWith('>')) {
    return _expandUnionAliases(raw.substring(7, raw.length - 1), aliases);
  }
  return raw;
}

bool supportsUnionBoundary(FunctionDeclaration function,
    {Map<String, String> aliases = const {},
    Set<String> classTypeParams = const {}}) {
  if (function.visibility == 'private' ||
      function.name.startsWith('_') ||
      function.isOperator ||
      function.generator.isNotEmpty ||
      function.parameters.any((p) => p.variadic) ||
      packetValueLayout(function.parameters) ||
      !_providerDefaultsAreSynchronous(function)) {
    return false;
  }
  if (function.typeParameters.any((p) =>
      p.bound != null &&
      (p.bound!.contains(' | ') || p.bound!.contains(' & ')))) {
    return false;
  }
  final typeParams = <String>{
    ...classTypeParams,
    for (final p in function.typeParameters) p.name,
  };
  final sigTypes = [
    _effectiveUnionReturnType(function, aliases),
    for (final p in function.parameters) _expandUnionAliases(p.type, aliases),
  ];
  return sigTypes.any((type) => type.contains(' | ')) &&
      sigTypes.every(
          (type) => supportsUnionBoundaryType(type, typeParams: typeParams));
}

String providerUnionBridgeName(FunctionDeclaration function) =>
    providerDefaultBridgeName(function)
        .replaceFirst(r'$QudsDefault', r'$QudsUnionCall');

/// Unions/intersections need their own portable boundary conformance.
bool supportsInterfaceDefaults(
        ClassDeclaration owner, FunctionDeclaration method) =>
    !method.isStatic &&
    !method.isOperator &&
    supportsProviderDefaults(method) &&
    [
      if (method.returnType != null) method.returnType!,
      ...method.parameters.map((p) => p.type),
      for (final p in method.typeParameters)
        if (p.bound != null) p.bound!
    ].every((type) => !type.contains(' & ') && !type.contains(' | '));

final _bridgeIdentRe = RegExp(
  r'(?<![\w.])([@$A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)?)\b(?!\s*:)(\?)?',
);

String substituteBridgeType(String type, Map<String, String> substitution) {
  if (substitution.isEmpty || type.isEmpty) return type;
  return _substituteBridgeTypeFiltered(type, substitution);
}

String _substituteBridgeTypeFiltered(
  String type,
  Map<String, String> substitution, {
  Set<String> excluded = const {},
  Map<String, String> overrides = const {},
}) {
  if (substitution.isEmpty && overrides.isEmpty) return type;
  if (type.isEmpty) return type;
  return type.replaceAllMapped(_bridgeIdentRe, (match) {
    final token = match.group(1)!;
    final nullable = match.group(2) != null;
    String? lookup(String key) {
      final ov = overrides[key];
      if (ov != null) return ov;
      if (excluded.contains(key)) return null;
      return substitution[key];
    }

    final direct = lookup(token);
    if (direct != null) {
      return nullable ? nullableType(direct) : direct;
    }
    final dot = token.indexOf('.');
    if (dot > 0) {
      final head = token.substring(0, dot);
      final headRepl = lookup(head);
      if (headRepl != null) {
        final tail = token.substring(dot);
        return nullable ? '$headRepl$tail?' : '$headRepl$tail';
      }
    }
    return match.group(0)!;
  });
}

class InterfaceForwardingPlan {
  const InterfaceForwardingPlan(this.owner, this.method, this.ownerArguments,
      this.parameterTypes, this.returnType, this.typeParameters);
  final ClassDeclaration owner;
  final FunctionDeclaration method;
  final List<String> ownerArguments;
  final List<String> parameterTypes;
  final String returnType;
  final List<TypeParameter> typeParameters;
}

String providerInterfaceDefaultsName(
        ClassDeclaration owner, FunctionDeclaration method) =>
    providerMethodDefaultBridgeName(owner, method)
        .replaceFirst(r'$QudsMethodDefault', r'$QudsInterfaceDefaults');

String providerMethodDefaultBridgeName(
        ClassDeclaration owner, FunctionDeclaration function) =>
    r'$QudsMethodDefault' +
    sha256Hex(utf8.encode(jsonEncode([
      owner.name,
      for (final p in owner.typeParameters) [p.name, p.bound],
      providerDefaultBridgeName(function),
    ]))).substring(0, 20);

String providerGapBridgeName(FunctionDeclaration function) =>
    providerDefaultBridgeName(function)
        .replaceFirst(r'$QudsDefault', r'$QudsGap');

String providerPacketBridgeName(FunctionDeclaration function) =>
    providerDefaultBridgeName(function)
        .replaceFirst(r'$QudsDefault', r'$QudsPacket');

String providerMethodPacketBridgeName(
        ClassDeclaration owner, FunctionDeclaration function) =>
    providerMethodDefaultBridgeName(owner, function)
        .replaceFirst(r'$QudsMethodDefault', r'$QudsMethodPacket');

String providerMethodGapBridgeName(
        ClassDeclaration owner, FunctionDeclaration function) =>
    providerMethodDefaultBridgeName(owner, function)
        .replaceFirst(r'$QudsMethodDefault', r'$QudsMethodGap');

String providerConstructorBridgeName(
        ClassDeclaration type, ConstructorDeclaration constructor) =>
    r'$QudsCtor' +
    sha256Hex(utf8.encode(jsonEncode([
      type.name,
      constructor.name,
      for (final parameter in constructor.parameters)
        [
          parameter.name,
          parameter.type,
          parameter.defaultValue != null,
          parameter.kind.name
        ],
    ]))).substring(0, 20);

String providerConstructorSlotsName(
        ClassDeclaration type, ConstructorDeclaration constructor) =>
    providerConstructorBridgeName(type, constructor)
        .replaceFirst(r'$QudsCtor', r'$QudsCtorSlots');

String providerSynthesizedConstructorBridgeName(ClassDeclaration type) =>
    r'$QudsCtor' +
    sha256Hex(utf8.encode(jsonEncode([
      type.name,
      'synthesized',
      type.superclass,
      for (final field in type.fields)
        if (!field.isStatic && !field.isEvent) [field.name, field.type],
    ]))).substring(0, 20);

/// An earlier optional positional slot can be omitted while a later slot is
/// supplied. One Dart positional closure cannot represent that gap.
bool positionalGapPossible(List<Parameter> parameters) {
  for (var i = 0; i < parameters.length; i++) {
    if (parameters[i].kind != ParameterKind.optionalPositional) continue;
    if (parameters.skip(i + 1).any((parameter) => !parameter.variadic)) {
      return true;
    }
  }
  return false;
}
