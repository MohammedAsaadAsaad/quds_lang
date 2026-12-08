/// Pure-Dart, zero-`dart:io` Dart/Flutter -> Quds 1.4 snippet converter.
///
/// Designed to run both on the Dart VM and compiled to JavaScript (Dart2JS)
/// inside QudsPad so users can paste Dart/Flutter code and immediately see the
/// equivalent Quds 1.4 code along with live line-reduction statistics.
class QudsDartToQudsResult {
  const QudsDartToQudsResult({
    required this.qudsCode,
    required this.dartLines,
    required this.qudsLines,
    required this.notes,
  });

  final String qudsCode;
  final int dartLines;
  final int qudsLines;
  final List<String> notes;

  int get savedLines => dartLines > qudsLines ? dartLines - qudsLines : 0;

  int get savedPercent =>
      dartLines <= 0 ? 0 : ((savedLines * 100) / dartLines).round();
}

/// Converts a Dart / Flutter snippet to idiomatic Quds 1.4 code without
/// depending on `dart:io` or `package:analyzer`.
QudsDartToQudsResult convertDartSnippetToQuds(String dartSource) {
  final dartLines =
      dartSource.split('\n').where((l) => l.trim().isNotEmpty).length;
  final notes = <String>[];
  var src = dartSource.replaceAll('\r\n', '\n').trim();
  if (src.isEmpty) {
    return const QudsDartToQudsResult(
      qudsCode: '',
      dartLines: 0,
      qudsLines: 0,
      notes: [],
    );
  }

  // Pass 1: Collapse boilerplate Dart data classes into `@Json` / `value class`.
  src = _collapseDataClasses(src, notes);

  // Pass 2: Convert remaining Dart syntax to clean indentation-based Quds 1.4.
  final quds = _convertStatementsToQuds(src, notes).trimRight();
  final qudsLines = quds.split('\n').where((l) => l.trim().isNotEmpty).length;
  return QudsDartToQudsResult(
    qudsCode: quds.isEmpty ? '' : '$quds\n',
    dartLines: dartLines,
    qudsLines: qudsLines,
    notes: notes,
  );
}

String _collapseDataClasses(String src, List<String> notes) {
  final out = StringBuffer();
  final classHeader = RegExp(
    r'class\s+([A-Za-z_]\w*)(?:<[^>]+>)?\s*\{',
  );
  var cursor = 0;
  while (cursor < src.length) {
    final m = classHeader.firstMatch(src.substring(cursor));
    if (m == null) {
      out.write(src.substring(cursor));
      break;
    }
    final matchStart = cursor + m.start;
    final bodyStart = cursor + m.end - 1;
    final bodyEnd = _findMatchingBrace(src, bodyStart);
    if (bodyEnd < 0) {
      out.write(src.substring(cursor));
      break;
    }
    out.write(src.substring(cursor, matchStart));
    final className = m.group(1)!;
    final classBody = src.substring(bodyStart + 1, bodyEnd);
    final collapsed = _tryCollapseDataClass(className, classBody, notes);
    if (collapsed != null) {
      out.write(collapsed);
    } else {
      out.write(src.substring(matchStart, bodyEnd + 1));
    }
    cursor = bodyEnd + 1;
  }
  return out.toString();
}

String? _tryCollapseDataClass(
    String className, String body, List<String> notes) {
  // Detect `final Type name;` fields.
  final fieldRe = RegExp(
    r'^\s*final\s+([A-Za-z_][\w<>, ?]*)\s+([A-Za-z_]\w*)\s*;',
    multiLine: true,
  );
  final fields = <(String, String)>[];
  for (final f in fieldRe.allMatches(body)) {
    fields.add((f.group(2)!, f.group(1)!.trim()));
  }
  if (fields.isEmpty) return null;

  final hasCopyWith = RegExp('\\bcopyWith\\s*\\(').hasMatch(body);
  final hasEquals = RegExp(r'operator\s*==\s*\(').hasMatch(body);
  final hasHashCode = RegExp(r'get\s+hashCode\b').hasMatch(body);
  final hasToJson = RegExp(r'\btoJson\s*\(').hasMatch(body);
  final hasFromJson =
      RegExp('factory\\s+${RegExp.escape(className)}\\.fromJson\\s*\\(')
          .hasMatch(body);

  final boilerplateScore =
      (hasCopyWith ? 1 : 0) + (hasEquals ? 1 : 0) + (hasHashCode ? 1 : 0);
  if (boilerplateScore < 2 && !(hasToJson && hasFromJson)) return null;

  final hasJson = hasToJson && hasFromJson;
  final buf = StringBuffer();
  if (hasJson) buf.writeln('@Json');
  buf.writeln('value class $className:');
  for (final (name, type) in fields) {
    buf.writeln('  $name: $type');
  }
  notes.add(
    'Collapsed `$className` boilerplate into `${hasJson ? '@Json ' : ''}value class $className`',
  );
  return buf.toString().trimRight();
}

int _findMatchingBrace(String text, int openIndex) {
  var depth = 0;
  var inSingle = false;
  var inDouble = false;
  var escape = false;
  for (var i = openIndex; i < text.length; i++) {
    final ch = text[i];
    if (escape) {
      escape = false;
      continue;
    }
    if ((inSingle || inDouble) && ch == r'\') {
      escape = true;
      continue;
    }
    if (!inDouble && ch == "'") {
      inSingle = !inSingle;
      continue;
    }
    if (!inSingle && ch == '"') {
      inDouble = !inDouble;
      continue;
    }
    if (inSingle || inDouble) continue;
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

String _convertStatementsToQuds(String src, List<String> notes) {
  final lines = src.split('\n');
  final out = <String>[];
  var indent = 0;
  var insideQudsBlock = false;
  var inlineCallLambdaDepth = 0;

  for (var raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
      continue;
    }

    // Pass already-collapsed `@Json` / `value class` blocks through verbatim.
    if (trimmed == '@Json' || trimmed.startsWith('value class ')) {
      insideQudsBlock = true;
      out.add(trimmed);
      continue;
    }
    if (insideQudsBlock) {
      if (raw.startsWith('  ') &&
          !trimmed.endsWith(';') &&
          !trimmed.contains('{') &&
          !trimmed.contains('}')) {
        out.add(raw);
        continue;
      }
      insideQudsBlock = false;
    }

    // Handle closing `});` from inline multiline call lambdas like `setState(() { ... });`
    if (trimmed == '});' || trimmed == '}),') {
      if (indent > 0) indent--;
      final suffix = trimmed.endsWith(',') ? ',' : '';
      out.add('${'  ' * indent})$suffix');
      if (inlineCallLambdaDepth > 0) inlineCallLambdaDepth--;
      continue;
    }

    // Handle standalone closing braces `}` or `} else {` or `} else if (...) {`
    if (trimmed.startsWith('}')) {
      if (indent > 0) indent--;
      final rest = trimmed.substring(1).trim();
      if (rest.isEmpty || rest == ';') continue;
      if (rest.startsWith('else if')) {
        final cond = _extractParenCond(rest.substring('else if'.length));
        out.add('${'  ' * indent}else if ${_cleanExpr(cond)}:');
        indent++;
        continue;
      }
      if (rest.startsWith('else')) {
        out.add('${'  ' * indent}else:');
        indent++;
        continue;
      }
      if (rest.startsWith('catch')) {
        out.add('${'  ' * indent}catch e:');
        indent++;
        continue;
      }
      if (rest.startsWith('finally')) {
        out.add('${'  ' * indent}finally:');
        indent++;
        continue;
      }
      continue;
    }

    // Line comments `//` -> `#`
    if (trimmed.startsWith('//')) {
      final body = trimmed.substring(2).trimLeft();
      out.add('${'  ' * indent}# $body');
      continue;
    }

    // Import directives: `import '...';` -> `use "..."`
    final impMatch = RegExp(
            r'''^import\s+['"]([^'"]+)['"](?:\s+as\s+([A-Za-z_]\w*))?\s*;$''')
        .firstMatch(trimmed);
    if (impMatch != null) {
      final uri = impMatch.group(1)!;
      final alias = impMatch.group(2);
      out.add(alias == null ? 'use "$uri"' : 'use "$uri" as $alias');
      continue;
    }

    // Inline call with multiline lambda: `setState(() {` or `onPressed: () async {`
    final callLambda = RegExp(
      r'^([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)?)\s*\(\s*\(([^)]*)\)\s*(async\s*)?\{\s*$',
    ).firstMatch(trimmed);
    if (callLambda != null) {
      final callee = callLambda.group(1)!;
      final params = _convertParams(callLambda.group(2)!);
      final isAsync = callLambda.group(3)?.trim() == 'async';
      final prefix = isAsync ? 'async ' : '';
      out.add('${'  ' * indent}$callee($prefix($params) -> :');
      indent++;
      inlineCallLambdaDepth++;
      notes.add('Converted `$callee(() { ... })` to Quds 1.4 inline lambda');
      continue;
    }

    // Named Flutter callback: `onPressed: () async {`
    final namedLambda = RegExp(
      r'^([A-Za-z_]\w*)\s*:\s*\(([^)]*)\)\s*(async\s*)?\{\s*$',
    ).firstMatch(trimmed);
    if (namedLambda != null) {
      final argName = namedLambda.group(1)!;
      final params = _convertParams(namedLambda.group(2)!);
      final isAsync = namedLambda.group(3)?.trim() == 'async';
      final prefix = isAsync ? 'async ' : '';
      out.add('${'  ' * indent}$argName: $prefix($params) -> :');
      indent++;
      continue;
    }

    // Function declaration: `ReturnType name(params) [async] {` or `=> expr;`
    final fnBlock = RegExp(
      r'^(?:Future<([^>]+)>|([A-Za-z_][\w<>, ?]*))\s+([A-Za-z_]\w*)\s*\(([^)]*)\)\s*(async\s*)?\{\s*$',
    ).firstMatch(trimmed);
    if (fnBlock != null &&
        !const {'if', 'for', 'while', 'switch', 'catch', 'return'}
            .contains(fnBlock.group(3))) {
      final ret = fnBlock.group(1) != null
          ? 'Future<${fnBlock.group(1)!}>'
          : fnBlock.group(2)!.trim();
      final name = fnBlock.group(3)!;
      final params = _convertParams(fnBlock.group(4)!);
      final isAsync = fnBlock.group(5)?.trim() == 'async';
      final asyncPrefix = isAsync ? 'async ' : '';
      final retSuffix = ret == 'void' ? '' : ' -> $ret';
      out.add('${'  ' * indent}$asyncPrefix$name($params)$retSuffix:');
      indent++;
      continue;
    }

    final fnArrow = RegExp(
      r'^(?:Future<([^>]+)>|([A-Za-z_][\w<>, ?]*))\s+([A-Za-z_]\w*)\s*\(([^)]*)\)\s*(async\s*)?=>\s*(.+?);?\s*$',
    ).firstMatch(trimmed);
    if (fnArrow != null) {
      final ret = fnArrow.group(1) != null
          ? 'Future<${fnArrow.group(1)!}>'
          : fnArrow.group(2)!.trim();
      final name = fnArrow.group(3)!;
      final params = _convertParams(fnArrow.group(4)!);
      final isAsync = fnArrow.group(5)?.trim() == 'async';
      final expr = _cleanExpr(fnArrow.group(6)!);
      final asyncPrefix = isAsync ? 'async ' : '';
      final retSuffix = ret == 'void' ? '' : ' -> $ret';
      out.add('${'  ' * indent}$asyncPrefix$name($params)$retSuffix = $expr');
      continue;
    }

    // Control flow: `if (...) {`, `while (...) {`, `for (final x in xs) {`, `switch (x) {`
    if (trimmed.startsWith('if ') || trimmed.startsWith('if(')) {
      final cond = _extractParenCond(trimmed.substring(2));
      out.add('${'  ' * indent}if ${_cleanExpr(cond)}:');
      if (trimmed.endsWith('{')) indent++;
      continue;
    }
    if (trimmed.startsWith('while ') || trimmed.startsWith('while(')) {
      final cond = _extractParenCond(trimmed.substring(5));
      out.add('${'  ' * indent}while ${_cleanExpr(cond)}:');
      if (trimmed.endsWith('{')) indent++;
      continue;
    }
    final forIn = RegExp(
      r'^for\s*\(\s*(?:final|var|[A-Za-z_][\w<>, ?]*)\s+([A-Za-z_]\w*)\s+in\s+(.+)\)\s*\{\s*$',
    ).firstMatch(trimmed);
    if (forIn != null) {
      out.add(
          '${'  ' * indent}for ${forIn.group(1)} in ${_cleanExpr(forIn.group(2)!)}:');
      indent++;
      continue;
    }
    final switchHdr =
        RegExp(r'^switch\s*\((.+)\)\s*\{\s*$').firstMatch(trimmed);
    if (switchHdr != null) {
      out.add('${'  ' * indent}match ${_cleanExpr(switchHdr.group(1)!)}:');
      indent++;
      continue;
    }

    // Variable declarations: `final x = ...;` / `const x = ...;` / `var x = ...;` / `Type x = ...;`
    final finalDecl = RegExp(
      r'^final\s+(?:([A-Za-z_][\w<>, ?]*)\s+)?([A-Za-z_]\w*)\s*=\s*(.+?);?\s*$',
    ).firstMatch(trimmed);
    if (finalDecl != null) {
      final type = finalDecl.group(1);
      final name = finalDecl.group(2)!;
      final value = _cleanExpr(finalDecl.group(3)!);
      final typed = type == null ? name : '$name: $type';
      out.add('${'  ' * indent}$typed = $value');
      continue;
    }
    final varDecl = RegExp(
      r'^var\s+([A-Za-z_]\w*)\s*=\s*(.+?);?\s*$',
    ).firstMatch(trimmed);
    if (varDecl != null) {
      out.add(
          '${'  ' * indent}var ${varDecl.group(1)} = ${_cleanExpr(varDecl.group(2)!)}');
      continue;
    }
    final constDecl = RegExp(
      r'^const\s+(?:([A-Za-z_][\w<>, ?]*)\s+)?([A-Za-z_]\w*)\s*=\s*(.+?);?\s*$',
    ).firstMatch(trimmed);
    if (constDecl != null) {
      final name = constDecl.group(2)!;
      final value = _cleanExpr(constDecl.group(3)!);
      out.add('${'  ' * indent}const $name = $value');
      continue;
    }

    // Regular statement: strip trailing semicolon and clean expressions.
    var stmt = trimmed;
    if (stmt.endsWith(';')) stmt = stmt.substring(0, stmt.length - 1);
    if (stmt.endsWith('{')) {
      stmt = '${stmt.substring(0, stmt.length - 1).trimRight()}:';
      out.add('${'  ' * indent}${_cleanExpr(stmt)}');
      indent++;
      continue;
    }
    out.add('${'  ' * indent}${_cleanExpr(stmt)}');
  }
  return out.join('\n');
}

String _extractParenCond(String raw) {
  final t = raw.trim();
  if (!t.startsWith('(')) return t.replaceAll(RegExp(r'\{\s*$'), '').trim();
  var depth = 0;
  for (var i = 0; i < t.length; i++) {
    if (t[i] == '(') depth++;
    if (t[i] == ')') {
      depth--;
      if (depth == 0) return t.substring(1, i).trim();
    }
  }
  return t;
}

String _convertParams(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final cleaned = trimmed.replaceAll('{', '').replaceAll('}', '');
  final parts =
      cleaned.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty);
  final out = <String>[];
  for (var p in parts) {
    p = p.replaceFirst(RegExp(r'^required\s+'), '');
    final eqIdx = p.indexOf('=');
    String? defVal;
    if (eqIdx >= 0) {
      defVal = _cleanExpr(p.substring(eqIdx + 1).trim());
      p = p.substring(0, eqIdx).trim();
    }
    final tokens = p.split(RegExp(r'\s+'));
    if (tokens.length >= 2) {
      final name = tokens.last;
      final type = tokens.sublist(0, tokens.length - 1).join(' ');
      out.add(defVal == null ? '$name: $type' : '$name: $type = $defVal');
    } else {
      out.add(defVal == null ? p : '$p = $defVal');
    }
  }
  return out.join(', ');
}

String _cleanExpr(String expr) {
  var s = expr.trim();
  // Convert single-quoted string literals without double quotes to double quotes.
  s = s.replaceAllMapped(RegExp(r"'([^'\\\n]*)'"), (m) {
    final inner = m.group(1)!;
    if (inner.contains('"')) return m.group(0)!;
    return '"$inner"';
  });
  // Dart logical operators -> Quds keywords
  s = s.replaceAll(' && ', ' and ');
  s = s.replaceAll(' || ', ' or ');
  // Dart tryParse -> Quds `to?`
  s = s.replaceAllMapped(
    RegExp(r'\bint\.tryParse\(([^)]+)\)'),
    (m) => '(${m.group(1)!.trim()} to? int)',
  );
  s = s.replaceAllMapped(
    RegExp(r'\bdouble\.tryParse\(([^)]+)\)'),
    (m) => '(${m.group(1)!.trim()} to? double)',
  );
  // Dart single-expr lambda `(x) => body` -> `(x) -> body`
  s = s.replaceAll(' => ', ' -> ');
  return s;
}
