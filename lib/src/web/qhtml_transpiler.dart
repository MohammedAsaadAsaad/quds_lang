/// Transpiler for `.qhtml` templates into clean, indentation-valid Quds source.
///
/// Supports:
/// - Optional top Frontmatter block delimited by `---` ... `---`
/// - Auto-injection of `web`, `req`, and `res` (zero boilerplate!)
/// - `{{ expr }}`   -> XSS-safe HTML-escaped output (`web.writeEscaped(...)`)
/// - `{{{ expr }}}` -> Trusted raw HTML/SVG output (`web.write(...)`)
/// - `<?quds ... ?>` -> Inline PHP-style Quds code blocks (`echo`, `print`, `raw`, `echoEscaped`, `esc`, `web.write`)
/// - `<?= expr ?>`  -> Shorthand HTML-escaped expression output (`web.writeEscaped(...)`)
/// - `<?!= expr ?>` -> Shorthand raw HTML expression output (`web.write(...)`)
/// - `{% if cond %}` / `{% else if cond %}` / `{% else %}` / `{% endif %}`
/// - `{% for item in iterable %}` / `{% endfor %}`
/// - `{% while cond %}` / `{% endwhile %}`
/// - `{% include "path" %}` or `{% include "path", data %}`
/// - `{% layout "path" %}`
/// - `{% slot %}`
/// - `{# comment #}`
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import '../source.dart';

/// Transpiled Quds program produced from a `.qhtml` template.
class QudsTranspiledTemplate {
  const QudsTranspiledTemplate({
    required this.qudsSource,
    required this.filePath,
  });

  final String qudsSource;
  final String filePath;
}

class QudsQhtmlTranspiler {
  const QudsQhtmlTranspiler._();

  static QudsTranspiledTemplate transpile(
    String rawSource, {
    String filePath = '<template.qhtml>',
  }) {
    var source = rawSource.replaceAll('\r\n', '\n');
    if (source.startsWith('\uFEFF')) {
      source = source.substring(1);
    }

    var frontmatter = '';
    var body = source;
    var bodyStartLine = 1;

    // Detect optional frontmatter at the very top:
    // ---
    // <quds code>
    // ---
    final trimmedStart = source.trimLeft();
    if (trimmedStart.startsWith('---\n') || trimmedStart == '---') {
      final startIdx = source.indexOf('---');
      final afterOpen = startIdx + 3;
      final closeIdx = _findFrontmatterClose(source, afterOpen);
      if (closeIdx < 0) {
        throw CompilerException(
          'E801',
          'Unterminated `---` frontmatter block in template.',
          SourceSpan(1, 1, 3, file: filePath),
        );
      }
      frontmatter = source.substring(afterOpen, closeIdx).trim();
      final afterClose = closeIdx + 4; // skip '\n---'
      final nextNl = source.indexOf('\n', afterClose);
      if (nextNl >= 0) {
        body = source.substring(nextNl + 1);
        bodyStartLine = _countNewlines(source.substring(0, nextNl + 1)) + 1;
      } else {
        body = '';
        bodyStartLine = _countNewlines(source) + 1;
      }
    }

    final out = StringBuffer();

    // Auto-import quds:web as __qweb so templates work with zero boilerplate,
    // while still respecting explicit `use quds:web as web` in frontmatter!
    final importsWebAsWeb =
        RegExp(r'^\s*use\s+quds:web\s+as\s+web\b', multiLine: true)
            .hasMatch(frontmatter);
    final importsWeb =
        RegExp(r'^\s*use\s+quds:web\b', multiLine: true).hasMatch(frontmatter);

    out.writeln('use quds:web as __qweb');
    if (!importsWebAsWeb) {
      out.writeln('web = __qweb');
    }
    if (!importsWeb || !RegExp(r'\breq\s*=').hasMatch(frontmatter)) {
      out.writeln('req = __qweb.req');
    }
    if (!importsWeb || !RegExp(r'\bres\s*=').hasMatch(frontmatter)) {
      out.writeln('res = __qweb.res');
    }
    if (!RegExp(r'\becho\s*[=(]').hasMatch(frontmatter)) {
      out.writeln('echo = __qweb.write');
    }
    if (!RegExp(r'\bechoEscaped\s*[=(]').hasMatch(frontmatter)) {
      out.writeln('echoEscaped = __qweb.writeEscaped');
    }
    if (!RegExp(r'\braw\s*[=(]').hasMatch(frontmatter)) {
      out.writeln('raw = __qweb.write');
    }
    if (!RegExp(r'\besc\s*[=(]').hasMatch(frontmatter)) {
      out.writeln('esc = __qweb.escape');
    }

    if (frontmatter.isNotEmpty) {
      out.writeln(frontmatter);
    }

    // Parse markup body into statements while tracking indentation blocks.
    final blockStack = <String>[];
    var indent = 0;
    var i = 0;
    var line = bodyStartLine;
    final literalBuf = StringBuffer();

    void flushLiteral() {
      if (literalBuf.isEmpty) return;
      final text = literalBuf.toString();
      literalBuf.clear();
      out.writeln(
          '${'    ' * indent}__qweb.write(${_qudsStringLiteral(text)})');
    }

    while (i < body.length) {
      // 0a. PHP-style raw expression <?!= expr ?>
      if (body.startsWith('<?!=', i)) {
        flushLiteral();
        final end = _findPhpBlockClose(body, i + 4);
        if (end < 0) {
          throw CompilerException(
            'E809',
            'Unterminated `<?!=` raw expression (missing `?>`).',
            SourceSpan(line, 1, 4, file: filePath),
          );
        }
        final expr = body.substring(i + 4, end).trim();
        if (expr.isNotEmpty) {
          out.writeln('${'    ' * indent}__qweb.write($expr)');
        }
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        continue;
      }

      // 0b. PHP-style escaped expression <?= expr ?>
      if (body.startsWith('<?=', i)) {
        flushLiteral();
        final end = _findPhpBlockClose(body, i + 3);
        if (end < 0) {
          throw CompilerException(
            'E809',
            'Unterminated `<?=` expression (missing `?>`).',
            SourceSpan(line, 1, 3, file: filePath),
          );
        }
        final expr = body.substring(i + 3, end).trim();
        if (expr.isNotEmpty) {
          out.writeln('${'    ' * indent}__qweb.writeEscaped($expr)');
        }
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        continue;
      }

      // 0c. PHP-style embedded Quds code block <?quds ... ?>
      if (body.startsWith('<?quds', i) && _isPhpTagBoundary(body, i + 6)) {
        flushLiteral();
        final end = _findPhpBlockClose(body, i + 6);
        if (end < 0) {
          throw CompilerException(
            'E809',
            'Unterminated `<?quds` code block (missing `?>`).',
            SourceSpan(line, 1, 6, file: filePath),
          );
        }
        final rawCode = body.substring(i + 6, end);
        final emittedLines = _preparePhpQudsBlock(rawCode, indent);
        for (final codeLine in emittedLines) {
          out.writeln(codeLine);
        }
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        if (i < body.length && body[i] == '\n') {
          i++;
          line++;
        }
        continue;
      }

      // 1. Comment {# ... #}
      if (body.startsWith('{#', i)) {
        flushLiteral();
        final end = body.indexOf('#}', i + 2);
        if (end < 0) {
          throw CompilerException(
            'E802',
            'Unterminated template comment `{#`.',
            SourceSpan(line, 1, 2, file: filePath),
          );
        }
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        continue;
      }

      // 2. Raw unescaped expression {{{ ... }}}
      if (body.startsWith('{{{', i)) {
        flushLiteral();
        final end = body.indexOf('}}}', i + 3);
        if (end < 0) {
          throw CompilerException(
            'E803',
            'Unterminated raw template expression `{{{`.',
            SourceSpan(line, 1, 3, file: filePath),
          );
        }
        final expr = body.substring(i + 3, end).trim();
        if (expr.isNotEmpty) {
          out.writeln('${'    ' * indent}__qweb.write($expr)');
        }
        line += _countNewlines(body.substring(i, end + 3));
        i = end + 3;
        continue;
      }

      // 3. Escaped expression {{ ... }}
      if (body.startsWith('{{', i)) {
        flushLiteral();
        final end = body.indexOf('}}', i + 2);
        if (end < 0) {
          throw CompilerException(
            'E804',
            'Unterminated template expression `{{`.',
            SourceSpan(line, 1, 2, file: filePath),
          );
        }
        final expr = body.substring(i + 2, end).trim();
        if (expr.isNotEmpty) {
          out.writeln('${'    ' * indent}__qweb.writeEscaped($expr)');
        }
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        continue;
      }

      // 4. Control tag {% ... %}
      if (body.startsWith('{%', i)) {
        flushLiteral();
        final end = body.indexOf('%}', i + 2);
        if (end < 0) {
          throw CompilerException(
            'E805',
            'Unterminated template directive `{%`.',
            SourceSpan(line, 1, 2, file: filePath),
          );
        }
        final tag = body.substring(i + 2, end).trim();
        final tagLine = line;
        line += _countNewlines(body.substring(i, end + 2));
        i = end + 2;
        // Trim a single trailing newline directly after a control tag for cleaner HTML.
        if (i < body.length && body[i] == '\n') {
          i++;
          line++;
        }

        if (tag.startsWith('if ')) {
          final cond = tag.substring(3).trim();
          out.writeln('${'    ' * indent}if $cond:');
          blockStack.add('if');
          indent++;
        } else if (tag.startsWith('else if ') || tag.startsWith('elif ')) {
          if (blockStack.isEmpty || blockStack.last != 'if') {
            throw CompilerException(
              'E806',
              '`else if` outside of an `if` block in template.',
              SourceSpan(tagLine, 1, 7, file: filePath),
            );
          }
          indent--;
          final cond = tag.startsWith('else if ')
              ? tag.substring(8).trim()
              : tag.substring(5).trim();
          out.writeln('${'    ' * indent}else if $cond:');
          indent++;
        } else if (tag == 'else') {
          if (blockStack.isEmpty || blockStack.last != 'if') {
            throw CompilerException(
              'E806',
              '`else` outside of an `if` block in template.',
              SourceSpan(tagLine, 1, 4, file: filePath),
            );
          }
          indent--;
          out.writeln('${'    ' * indent}else:');
          indent++;
        } else if (tag == 'endif') {
          if (blockStack.isEmpty || blockStack.last != 'if') {
            throw CompilerException(
              'E807',
              'Unexpected `{% endif %}` with no matching `{% if %}`.',
              SourceSpan(tagLine, 1, 5, file: filePath),
            );
          }
          blockStack.removeLast();
          indent--;
        } else if (tag.startsWith('for ')) {
          final header = tag.substring(4).trim();
          out.writeln('${'    ' * indent}for $header:');
          blockStack.add('for');
          indent++;
        } else if (tag == 'endfor') {
          if (blockStack.isEmpty || blockStack.last != 'for') {
            throw CompilerException(
              'E807',
              'Unexpected `{% endfor %}` with no matching `{% for %}`.',
              SourceSpan(tagLine, 1, 6, file: filePath),
            );
          }
          blockStack.removeLast();
          indent--;
        } else if (tag.startsWith('while ')) {
          final cond = tag.substring(6).trim();
          out.writeln('${'    ' * indent}while $cond:');
          blockStack.add('while');
          indent++;
        } else if (tag == 'endwhile') {
          if (blockStack.isEmpty || blockStack.last != 'while') {
            throw CompilerException(
              'E807',
              'Unexpected `{% endwhile %}` with no matching `{% while %}`.',
              SourceSpan(tagLine, 1, 8, file: filePath),
            );
          }
          blockStack.removeLast();
          indent--;
        } else if (tag == 'end') {
          if (blockStack.isEmpty) {
            throw CompilerException(
              'E807',
              'Unexpected `{% end %}` with no open block.',
              SourceSpan(tagLine, 1, 3, file: filePath),
            );
          }
          blockStack.removeLast();
          indent--;
        } else if (tag == 'slot') {
          out.writeln('${'    ' * indent}__qweb.write(__qweb.slot())');
        } else if (tag.startsWith('include ')) {
          final args = tag.substring(8).trim();
          out.writeln('${'    ' * indent}__qweb.write(__qweb.include($args))');
        } else if (tag.startsWith('layout ')) {
          final args = tag.substring(7).trim();
          out.writeln('${'    ' * indent}__qweb.layout($args)');
        } else {
          // Allow arbitrary single-line Quds statement inside {% ... %}
          out.writeln('${'    ' * indent}$tag');
        }
        continue;
      }

      final ch = body[i];
      if (ch == '\n') line++;
      literalBuf.write(ch);
      i++;
    }

    flushLiteral();

    if (blockStack.isNotEmpty) {
      throw CompilerException(
        'E808',
        'Unclosed template block `${blockStack.last}` (missing `{% end${blockStack.last} %}`).',
        SourceSpan(line, 1, 1, file: filePath),
      );
    }

    return QudsTranspiledTemplate(
      qudsSource: out.toString(),
      filePath: filePath,
    );
  }

  static bool _isPhpTagBoundary(String source, int index) {
    if (index >= source.length) return true;
    final ch = source[index];
    return ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '?';
  }

  /// Finds the closing `?>` for a `<?quds ... ?>` / `<?= ... ?>` block while
  /// ignoring `?>` inside quoted strings or `#` line comments.
  static int _findPhpBlockClose(String source, int start) {
    var i = start;
    String? quote;
    var triple = false;
    var inLineComment = false;
    while (i < source.length) {
      final ch = source[i];
      if (inLineComment) {
        if (ch == '\n') inLineComment = false;
        i++;
        continue;
      }
      if (quote != null) {
        if (ch == '\\' && i + 1 < source.length) {
          i += 2;
          continue;
        }
        if (triple) {
          final delim = quote * 3;
          if (source.startsWith(delim, i)) {
            quote = null;
            triple = false;
            i += 3;
            continue;
          }
        } else if (ch == quote) {
          quote = null;
        }
        i++;
        continue;
      }
      if (ch == '#') {
        inLineComment = true;
        i++;
        continue;
      }
      if (ch == '"' || ch == "'") {
        if (source.startsWith(ch * 3, i)) {
          quote = ch;
          triple = true;
          i += 3;
          continue;
        }
        quote = ch;
        triple = false;
        i++;
        continue;
      }
      if (ch == '?' && i + 1 < source.length && source[i + 1] == '>') {
        return i;
      }
      i++;
    }
    return -1;
  }

  /// Dedents an inline `<?quds ... ?>` block, rewrites ergonomic HTML output
  /// statements (`print ...` and paren-free `echo ...`) to `__qweb.write(...)`,
  /// and re-indents to match the enclosing template block level.
  static List<String> _preparePhpQudsBlock(String rawCode, int baseIndent) {
    final normalized = rawCode.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    while (lines.isNotEmpty && lines.first.trim().isEmpty) {
      lines.removeAt(0);
    }
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    if (lines.isEmpty) return const [];

    var minLeading = 1 << 30;
    for (final l in lines) {
      if (l.trim().isEmpty) continue;
      final leading = l.length - l.trimLeft().length;
      if (leading < minLeading) minLeading = leading;
    }
    if (minLeading == 1 << 30) minLeading = 0;

    final prefix = '    ' * baseIndent;
    final result = <String>[];
    for (final raw in lines) {
      if (raw.trim().isEmpty) continue;
      final dedented =
          raw.length >= minLeading ? raw.substring(minLeading) : raw.trimLeft();
      final rewritten = _rewriteInlineOutputStatement(dedented);
      result.add('$prefix$rewritten');
    }
    return result;
  }

  static String _rewriteInlineOutputStatement(String line) {
    final leadingLen = line.length - line.trimLeft().length;
    final lead = line.substring(0, leadingLen);
    final trimmed = line.substring(leadingLen);

    // `print(...)` or `print <expr>` inside <?quds ... ?> writes to HTML response.
    if (trimmed.startsWith('print(')) {
      return '${lead}__qweb.write${trimmed.substring(5)}';
    }
    if (trimmed.startsWith('print ') && trimmed.length > 6) {
      final arg = trimmed.substring(6).trim();
      if (arg.isNotEmpty) {
        return '${lead}__qweb.write($arg)';
      }
    }

    // Paren-free PHP-style `echo <expr>` -> `__qweb.write(<expr>)`.
    if (trimmed.startsWith('echo ') && trimmed.length > 5) {
      final arg = trimmed.substring(5).trim();
      if (arg.isNotEmpty && !arg.startsWith('=')) {
        return '${lead}__qweb.write($arg)';
      }
    }

    return line;
  }

  static int _findFrontmatterClose(String source, int start) {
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

  static int _countNewlines(String s) {
    var count = 0;
    for (var i = 0; i < s.length; i++) {
      if (s.codeUnitAt(i) == 10) count++;
    }
    return count;
  }

  /// Encodes [text] as a safe Quds double-quoted string literal (escaping
  /// backslashes, quotes, `$` interpolation markers, newlines, and tabs).
  static String _qudsStringLiteral(String text) {
    final buf = StringBuffer('"');
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      switch (ch) {
        case '\\':
          buf.write(r'\\');
        case '"':
          buf.write(r'\"');
        case r'$':
          buf.write(r'\$');
        case '{':
          buf.write(r'\{');
        case '\n':
          buf.write(r'\n');
        case '\r':
          buf.write(r'\r');
        case '\t':
          buf.write(r'\t');
        default:
          buf.write(ch);
      }
    }
    buf.write('"');
    return buf.toString();
  }
}
