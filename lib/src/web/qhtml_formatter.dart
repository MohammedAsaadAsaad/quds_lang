/// Official formatter for `.qhtml` hybrid HTML + Quds templates.
///
/// Formats:
/// - Optional top `---` ... `---` Quds frontmatter using [formatQuds]
/// - Inline `<?quds ... ?>` Quds blocks using [formatQuds]
/// - HTML element nesting and `{% if/for/while %}` template blocks
/// - Preserves `<script>`, `<style>`, `<pre>`, `<textarea>`, `<!-- -->`, and `{# #}`
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import '../format.dart';

const _voidHtmlTags = <String>{
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

const _rawHtmlTags = <String>{'script', 'style', 'pre', 'textarea'};

/// Formats a `.qhtml` template cleanly, formatting embedded Quds frontmatter
/// and `<?quds ... ?>` blocks with [formatQuds] while normalizing HTML and
/// template block indentation.
String formatQhtml(
  String source, {
  int indent = 2,
  int width = 80,
  bool singleLineIf = true,
}) {
  final step = indent < 1 ? 2 : indent;
  final indentUnit = ' ' * step;
  var normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final hasBom = normalized.startsWith('\uFEFF');
  if (hasBom) normalized = normalized.substring(1);

  final out = StringBuffer();
  var body = normalized;

  // 1. Optional frontmatter: --- ... ---
  final trimmedStart = normalized.trimLeft();
  if (trimmedStart.startsWith('---\n') || trimmedStart == '---') {
    final startIdx = normalized.indexOf('---');
    final closeIdx = _findFrontmatterClose(normalized, startIdx + 3);
    if (closeIdx >= 0) {
      final rawFrontmatter =
          normalized.substring(startIdx + 3, closeIdx).trim();
      final formattedFm = rawFrontmatter.isEmpty
          ? ''
          : _safeFormatQuds(
              rawFrontmatter,
              indent: step,
              width: width,
              singleLineIf: singleLineIf,
            ).trim();
      out.writeln('---');
      if (formattedFm.isNotEmpty) {
        out.writeln(formattedFm);
      }
      out.writeln('---');
      final afterClose = closeIdx + 4;
      final nextNl = normalized.indexOf('\n', afterClose);
      body = nextNl >= 0 ? normalized.substring(nextNl + 1) : '';
    }
  }

  // 2. Format body lines while preserving raw blocks (<script>, <style>, <pre>,
  // <textarea>, HTML comments, and <?quds ... ?> blocks).
  final lines = body.split('\n');
  while (lines.isNotEmpty && lines.last.trim().isEmpty) {
    lines.removeLast();
  }

  var level = 0;
  var i = 0;
  String? rawTag;

  while (i < lines.length) {
    final rawLine = lines[i];
    final trimmed = rawLine.trim();

    // Preserve raw tag contents (<style>, <script>, <pre>, <textarea>) verbatim
    // except for indenting the closing tag.
    if (rawTag != null) {
      final closeRe = RegExp('</$rawTag\\s*>', caseSensitive: false);
      if (closeRe.hasMatch(trimmed)) {
        final closeStart = trimmed.toLowerCase().startsWith('</$rawTag');
        if (closeStart) {
          if (level > 0) level--;
          out.writeln('${indentUnit * level}$trimmed');
        } else {
          out.writeln(rawLine.trimRight());
          if (level > 0) level--;
        }
        rawTag = null;
      } else {
        out.writeln(rawLine.trimRight());
      }
      i++;
      continue;
    }

    if (trimmed.isEmpty) {
      out.writeln();
      i++;
      continue;
    }

    // Multi-line or single-line <?quds ... ?> block
    if (trimmed.startsWith('<?quds') &&
        (trimmed.length == 6 ||
            trimmed[6] == ' ' ||
            trimmed[6] == '\t' ||
            trimmed[6] == '?')) {
      final closeOnSame = trimmed.indexOf('?>', 6);
      if (closeOnSame >= 0) {
        final inner = trimmed.substring(6, closeOnSame).trim();
        final tail = trimmed.substring(closeOnSame + 2).trim();
        final formattedInner = inner.isEmpty
            ? ''
            : _safeFormatQuds(
                inner,
                indent: step,
                width: width,
                singleLineIf: singleLineIf,
              ).trim();
        final piece =
            formattedInner.isEmpty ? '<?quds ?>' : '<?quds $formattedInner ?>';
        out.writeln(
          tail.isEmpty
              ? '${indentUnit * level}$piece'
              : '${indentUnit * level}$piece $tail',
        );
        i++;
        continue;
      }

      // Collect until closing `?>`
      final blockLines = <String>[];
      final firstRest = trimmed.substring(6).trim();
      if (firstRest.isNotEmpty) blockLines.add(firstRest);
      var j = i + 1;
      var foundClose = false;
      var afterClose = '';
      while (j < lines.length) {
        final l = lines[j];
        final closePos = l.indexOf('?>');
        if (closePos >= 0) {
          final before = l.substring(0, closePos);
          if (before.trim().isNotEmpty) blockLines.add(before);
          afterClose = l.substring(closePos + 2).trim();
          foundClose = true;
          break;
        }
        blockLines.add(l);
        j++;
      }

      if (!foundClose) {
        out.writeln('${indentUnit * level}$trimmed');
        i++;
        continue;
      }

      out.writeln('${indentUnit * level}<?quds');
      final dedented = _dedentLines(blockLines);
      if (dedented.trim().isNotEmpty) {
        final formattedCode = _safeFormatQuds(
          dedented,
          indent: step,
          width: width,
          singleLineIf: singleLineIf,
        ).trimRight();
        final codePrefix = indentUnit * (level + 1);
        for (final cl in formattedCode.split('\n')) {
          out.writeln(cl.trim().isEmpty ? '' : '$codePrefix$cl');
        }
      }
      out.writeln(
        afterClose.isEmpty
            ? '${indentUnit * level}?>'
            : '${indentUnit * level}?> $afterClose',
      );
      i = j + 1;
      continue;
    }

    // Determine dedent before printing this line.
    final leadingClose = _startsWithClosingTagOrDirective(trimmed);
    if (leadingClose && level > 0) {
      level--;
    }

    out.writeln('${indentUnit * level}$trimmed');

    // Check if this line opens a raw block (<style>, <script>, <pre>, <textarea>)
    // without closing it on the same line.
    final openedRaw = _openedRawTag(trimmed);
    if (openedRaw != null) {
      level++;
      rawTag = openedRaw;
      i++;
      continue;
    }

    // Adjust indent level for subsequent lines.
    final delta = _netIndentDelta(trimmed, alreadyDedented: leadingClose);
    level += delta;
    if (level < 0) level = 0;
    i++;
  }

  final text = out.toString();
  final finalResult = text.endsWith('\n') ? text : '$text\n';
  return hasBom ? '\uFEFF$finalResult' : finalResult;
}

String _safeFormatQuds(
  String code, {
  required int indent,
  required int width,
  required bool singleLineIf,
}) {
  try {
    return formatQuds(
      code,
      indent: indent,
      width: width,
      singleLineIf: singleLineIf,
    );
  } on Object {
    return code;
  }
}

String _dedentLines(List<String> lines) {
  var minLead = 1 << 30;
  for (final l in lines) {
    if (l.trim().isEmpty) continue;
    final lead = l.length - l.trimLeft().length;
    if (lead < minLead) minLead = lead;
  }
  if (minLead == 1 << 30) minLead = 0;
  return [
    for (final l in lines)
      if (l.trim().isEmpty)
        ''
      else if (l.length >= minLead)
        l.substring(minLead)
      else
        l.trimLeft(),
  ].join('\n');
}

bool _startsWithClosingTagOrDirective(String trimmed) {
  if (trimmed.startsWith('</')) return true;
  final dir = RegExp(
          r'^\{%\s*(else\s+if\b|elif\b|else\b|endif\b|endfor\b|endwhile\b|end\b)')
      .firstMatch(trimmed);
  return dir != null;
}

String? _openedRawTag(String trimmed) {
  for (final tag in _rawHtmlTags) {
    final openRe = RegExp('<$tag\\b[^>]*>', caseSensitive: false);
    final closeRe = RegExp('</$tag\\s*>', caseSensitive: false);
    if (openRe.hasMatch(trimmed) && !closeRe.hasMatch(trimmed)) {
      return tag;
    }
  }
  return null;
}

int _netIndentDelta(String trimmed, {required bool alreadyDedented}) {
  // Comments, doctype, and single-line template comments don't change indent.
  if (trimmed.startsWith('<!') ||
      trimmed.startsWith('<!--') ||
      trimmed.startsWith('{#')) {
    return 0;
  }

  var delta = 0;

  // Template control directives on this line
  for (final m in RegExp(r'\{%\s*(.*?)\s*%\}').allMatches(trimmed)) {
    final tag = m.group(1)!.trim();
    if (tag.startsWith('if ') ||
        tag.startsWith('for ') ||
        tag.startsWith('while ')) {
      delta++;
    } else if (tag.startsWith('else if ') ||
        tag.startsWith('elif ') ||
        tag == 'else') {
      // Mid-block branch: already dedented if at line start, re-indent body.
      delta++;
      if (!alreadyDedented) delta--;
    } else if (tag == 'endif' ||
        tag == 'endfor' ||
        tag == 'endwhile' ||
        tag == 'end') {
      if (!alreadyDedented) delta--;
    }
  }

  // Strip template expressions / directives / strings before counting HTML tags.
  final cleaned = trimmed
      .replaceAll(RegExp(r'\{\{\{.*?\}\}\}'), '')
      .replaceAll(RegExp(r'\{\{.*?\}\}'), '')
      .replaceAll(RegExp(r'\{%.*?%\}'), '')
      .replaceAll(RegExp(r'\{#.*?#\}'), '')
      .replaceAll(RegExp(r'<\?(?:quds|=|!=).*?\?>'), '')
      .replaceAll(RegExp(r'<!--.*?-->'), '');

  final tagPattern = RegExp(r'<(/?)([A-Za-z][A-Za-z0-9:-]*)\b([^>]*)>');
  var isFirstTag = true;
  for (final m in tagPattern.allMatches(cleaned)) {
    final isClose = m.group(1) == '/';
    final name = m.group(2)!.toLowerCase();
    final attrs = m.group(3) ?? '';
    final selfClosing = attrs.trimRight().endsWith('/');
    if (isClose) {
      if (!(isFirstTag && alreadyDedented)) {
        delta--;
      }
    } else if (!selfClosing && !_voidHtmlTags.contains(name)) {
      delta++;
    }
    isFirstTag = false;
  }

  return delta;
}

int _findFrontmatterClose(String source, int start) {
  var idx = source.indexOf('\n---', start);
  while (idx >= 0) {
    final after = idx + 4;
    if (after >= source.length ||
        source[after] == '\n' ||
        source[after] == ' ' ||
        source[after] == '\t') {
      return idx;
    }
    idx = source.indexOf('\n---', after);
  }
  return -1;
}
