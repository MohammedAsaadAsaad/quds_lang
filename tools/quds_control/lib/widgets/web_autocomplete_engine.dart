/// Thin adapter bridging `Quds Web Control`'s [WebEditorLanguage] and
/// [WebCompletionSuggestion] to the shared pure-Dart multi-language
/// autocomplete engine in `package:quds/editor_engine.dart`.
library;

import 'package:quds/editor_engine.dart';

import 'smart_code_editor.dart';

QudsDocumentLanguage _toDocumentLanguage(WebEditorLanguage language) =>
    switch (language) {
      WebEditorLanguage.quds => QudsDocumentLanguage.quds,
      WebEditorLanguage.qhtml => QudsDocumentLanguage.qhtml,
      WebEditorLanguage.html => QudsDocumentLanguage.html,
      WebEditorLanguage.css => QudsDocumentLanguage.css,
      WebEditorLanguage.javascript => QudsDocumentLanguage.javascript,
      WebEditorLanguage.json => QudsDocumentLanguage.json,
      WebEditorLanguage.yaml => QudsDocumentLanguage.yaml,
      WebEditorLanguage.sql => QudsDocumentLanguage.sql,
      WebEditorLanguage.dart => QudsDocumentLanguage.dart,
      WebEditorLanguage.env => QudsDocumentLanguage.env,
      WebEditorLanguage.markdown => QudsDocumentLanguage.markdown,
      WebEditorLanguage.text => QudsDocumentLanguage.text,
    };

String _toWebKindTag(QudsCompletionKind kind) => switch (kind) {
      QudsCompletionKind.tag => 'tag',
      QudsCompletionKind.attribute => 'attr',
      QudsCompletionKind.value => 'val',
      QudsCompletionKind.function || QudsCompletionKind.method => 'fn',
      QudsCompletionKind.keyword => 'kw',
      QudsCompletionKind.module => 'mod',
      QudsCompletionKind.property || QudsCompletionKind.field => 'key',
      QudsCompletionKind.variable || QudsCompletionKind.constant => 'var',
      QudsCompletionKind.classType => 'classType',
      QudsCompletionKind.section => 'section',
      QudsCompletionKind.snippet => 'snippet',
    };

/// Computes rich, context-aware autocomplete suggestions at UTF-16 [offset].
List<WebCompletionSuggestion> computeMultiLanguageCompletions(
  String source,
  int offset,
  WebEditorLanguage language, {
  String filePath = '<file>',
}) {
  final items = completeMultiLanguageDocument(
    source,
    offset,
    _toDocumentLanguage(language),
    filePath: filePath,
  );
  return [
    for (final c in items)
      WebCompletionSuggestion(
        label: c.label,
        insertText: c.insertText,
        detail: c.detail ?? c.kind.name,
        kind: _toWebKindTag(c.kind),
        replaceLength: c.replaceLength,
        cursorOffset: c.cursorOffset,
      ),
  ];
}
