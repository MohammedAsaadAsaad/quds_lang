/// Compile-time regex validation and named-group shape extractor for `regex"..."` literals.
library;

/// One named capture group discovered inside a `regex"..."` literal.
class RegexNamedGroup {
  const RegexNamedGroup(this.name, {required this.nullable});

  /// Capture group identifier (e.g. `year`, `month`).
  final String name;

  /// True when the group may fail to participate in a match (e.g. optional or in alternation).
  final bool nullable;
}

/// Static analysis result for a compile-time validated `regex"..."` literal.
class ParsedRegexInfo {
  const ParsedRegexInfo({
    required this.pattern,
    required this.flags,
    required this.caseSensitive,
    required this.multiLine,
    required this.dotAll,
    required this.unicode,
    required this.groups,
  });

  final String pattern;
  final String flags;
  final bool caseSensitive;
  final bool multiLine;
  final bool dotAll;
  final bool unicode;
  final List<RegexNamedGroup> groups;

  /// The Quds static type returned by `.parse(input)` (without the trailing `?`).
  String get matchType {
    if (groups.isEmpty) return 'String';
    final fields = groups
        .map((g) => '${g.nullable ? 'String?' : 'String'} ${g.name}')
        .join(', ');
    return '({$fields})';
  }

  /// The Quds static type of the `regex"..."` expression itself.
  String get qudsType => 'QudsRegex<$matchType>';

  /// Builds the underlying Dart [RegExp].
  RegExp toRegExp() => RegExp(
        pattern,
        multiLine: multiLine,
        caseSensitive: caseSensitive,
        unicode: unicode,
        dotAll: dotAll,
      );
}

class _GroupFrame {
  _GroupFrame({required this.groupStartIndex});

  final int groupStartIndex;
  int? selfGroupIndex;
  bool hasAlternation = false;
}

/// Validates [pattern] and [flags] at compile time and extracts typed named groups.
/// Throws [FormatException] when the pattern, flags, or group names are invalid.
ParsedRegexInfo analyzeRegexLiteral(String pattern, String flags) {
  final seenFlags = <String>{};
  for (var i = 0; i < flags.length; i++) {
    final f = flags[i];
    if (f != 'i' && f != 'm' && f != 's' && f != 'u') {
      throw FormatException(
        'Unknown regex flag "$f" (supported flags: i, m, s, u)',
      );
    }
    if (!seenFlags.add(f)) {
      throw FormatException('Duplicate regex flag "$f"');
    }
  }
  final caseSensitive = !seenFlags.contains('i');
  final multiLine = seenFlags.contains('m');
  final dotAll = seenFlags.contains('s');
  final unicode = seenFlags.contains('u');

  // Compile-time syntax verification using Dart's RegExp engine.
  RegExp(
    pattern,
    multiLine: multiLine,
    caseSensitive: caseSensitive,
    unicode: unicode,
    dotAll: dotAll,
  );

  // Extract named capture groups `(?<name>...)` and nullability.
  final names = <String>[];
  final nullable = <bool>[];
  final seenNames = <String>{};
  final stack = <_GroupFrame>[_GroupFrame(groupStartIndex: 0)];
  final identPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  var inClass = false;
  var i = 0;
  while (i < pattern.length) {
    final ch = pattern[i];
    if (ch == '\\') {
      i += 2;
      continue;
    }
    if (inClass) {
      if (ch == ']') inClass = false;
      i++;
      continue;
    }
    if (ch == '[') {
      inClass = true;
      i++;
      // Leading `^` or `]` inside character class does not close it.
      if (i < pattern.length && pattern[i] == '^') i++;
      if (i < pattern.length && pattern[i] == ']') i++;
      continue;
    }
    if (ch == '|') {
      stack.last.hasAlternation = true;
      i++;
      continue;
    }
    if (ch == '(') {
      final startIdx = names.length;
      final frame = _GroupFrame(groupStartIndex: startIdx);
      stack.add(frame);
      if (i + 3 < pattern.length &&
          pattern[i + 1] == '?' &&
          pattern[i + 2] == '<' &&
          pattern[i + 3] != '=' &&
          pattern[i + 3] != '!') {
        final close = pattern.indexOf('>', i + 3);
        if (close > i + 3) {
          final groupName = pattern.substring(i + 3, close);
          if (!identPattern.hasMatch(groupName)) {
            throw FormatException(
              'Invalid regex named group "$groupName"',
            );
          }
          if (!seenNames.add(groupName)) {
            throw FormatException(
              'Duplicate regex named group "$groupName"',
            );
          }
          frame.selfGroupIndex = names.length;
          names.add(groupName);
          nullable.add(false);
          i = close + 1;
          continue;
        }
      }
      i++;
      continue;
    }
    if (ch == ')') {
      final frame = stack.length > 1 ? stack.removeLast() : stack.last;
      if (frame.hasAlternation) {
        final childStart = frame.selfGroupIndex != null
            ? frame.selfGroupIndex! + 1
            : frame.groupStartIndex;
        for (var g = childStart; g < nullable.length; g++) {
          nullable[g] = true;
        }
      }
      i++;
      if (_hasZeroMinQuantifier(pattern, i)) {
        for (var g = frame.groupStartIndex; g < nullable.length; g++) {
          nullable[g] = true;
        }
      }
      continue;
    }
    i++;
  }
  if (stack.first.hasAlternation) {
    for (var g = 0; g < nullable.length; g++) {
      nullable[g] = true;
    }
  }

  return ParsedRegexInfo(
    pattern: pattern,
    flags: flags,
    caseSensitive: caseSensitive,
    multiLine: multiLine,
    dotAll: dotAll,
    unicode: unicode,
    groups: [
      for (var k = 0; k < names.length; k++)
        RegexNamedGroup(names[k], nullable: nullable[k]),
    ],
  );
}

bool _hasZeroMinQuantifier(String pattern, int pos) {
  if (pos >= pattern.length) return false;
  final ch = pattern[pos];
  if (ch == '?' || ch == '*') return true;
  if (ch == '{') {
    final end = pattern.indexOf('}', pos + 1);
    if (end > pos + 1) {
      final body = pattern.substring(pos + 1, end);
      final minPart = body.split(',').first.trim();
      if (int.tryParse(minPart) == 0) return true;
    }
  }
  return false;
}
