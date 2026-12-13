/// Embedded pure-Dart Quds Code Editor & Language Engine.
///
/// Provides syntax/semantic highlighting, official formatting (`formatQuds`),
/// live syntax + policy-aware diagnostics with quick fixes, context-aware
/// autocomplete (including live `QudsSession` workspace, `quds:*` SDKs,
/// `::sections`, `quds:viz`, and `QudsHostModule`s), hover documentation,
/// signature help, document outline, folding, and indentation-aware editing.
///
/// Contains zero `dart:io` or Flutter dependencies — works cleanly on Flutter
/// Desktop, Mobile, Web, and Dart CLI without affecting `quds lsp` or desktop
/// editor extensions.
library quds.editor_engine;

export 'src/editor_engine/code_intelligence.dart'
    show
        QudsCallHierarchy,
        QudsCallSite,
        QudsCodeLens,
        QudsFileHeatProfile,
        QudsFileProblems,
        QudsFixAllResult,
        QudsInlineGhostValue,
        QudsLineCoverageReport,
        QudsLineHeatEntry,
        QudsOrganizeImportsResult,
        QudsSymbolLocation,
        QudsSymbolOccurrence,
        QudsTerminalLinkMatch,
        QudsTestBlockRunResult,
        QudsWorkspaceProblemReport,
        analyzeWorkspaceProblems,
        applyAllSafeQuickFixes,
        buildCallHierarchyInWorkspace,
        computeReadWriteOccurrences,
        evaluateInlineGhostValues,
        extractQudsCodeLenses,
        extractTerminalFileLinks,
        findDefinitionInWorkspace,
        findReferencesInWorkspace,
        generateClassBoilerplate,
        generateUnitTestForFunction,
        organizeQudsImports,
        profileQudsFileHotLines,
        quickOpenWorkspaceFiles,
        runQudsTestsWithCoverage,
        searchWorkspaceSymbols;
export 'src/editor_engine/dart_to_quds_converter.dart'
    show QudsDartToQudsResult, convertDartSnippetToQuds;
export 'src/editor_engine/editor_engine.dart' show QudsEditorEngine;
export 'src/editor_engine/highlighter.dart' show highlightQudsSource;
export 'src/editor_engine/live_static_analyzer.dart'
    show QudsAutoImportCandidate;
export 'src/editor_engine/ast_refactoring.dart'
    show
        QudsRefactorResult,
        extractFunctionRefactoring,
        extractVariableRefactoring,
        inlineVariableRefactoring;
export 'src/editor_engine/color_literals.dart'
    show
        QudsColorFormat,
        QudsColorLiteralMatch,
        extractColorLiterals,
        formatColorLiteral;
export 'src/editor_engine/diff_hunks.dart'
    show QudsDiffHunk, QudsDiffHunkKind, computeLineDiffHunks, revertSingleHunk;
export 'src/editor_engine/parameter_hints.dart'
    show QudsParamHint, computeParameterNameHints;
export 'src/editor_engine/safe_file_rename.dart'
    show
        QudsFileImportUpdate,
        QudsSafeRenamePlan,
        applySafeRenamePlan,
        planSafeRenameFile;
export 'src/editor_engine/smart_selection.dart'
    show QudsSelectionRange, computeSmartSelectionChain;
export 'src/editor_engine/sticky_scroll.dart'
    show
        QudsStickyScope,
        computeStickyScrollScopes,
        extractStickyScrollScopes,
        filterStickyScrollScopes;
export 'src/editor_engine/watch_evaluator.dart'
    show QudsWatchEvalRow, evaluateWatchExpressionsInScope;
export 'src/editor_engine/workspace_todo_scanner.dart'
    show QudsWorkspaceTodoEntry, scanWorkspaceTodoItems;
export 'src/editor_engine/models.dart'
    show
        QudsCompletionItem,
        QudsCompletionKind,
        QudsDiagnosticSeverity,
        QudsDocumentSymbol,
        QudsEditResult,
        QudsEditorAnalysis,
        QudsEditorDiagnostic,
        QudsEditorThemePalette,
        QudsFoldRange,
        QudsHighlightSpan,
        QudsHoverInfo,
        QudsQuickFix,
        QudsSignatureHelp,
        QudsTextEdit,
        QudsTokenCategory;
export 'src/editor_engine/multi_language_completer.dart'
    show
        QudsDocumentLanguage,
        completeMultiLanguageDocument,
        extractCompletionPrefix,
        qudsCompletionKindFromCode,
        shouldAutoTriggerCompletion;
export 'src/editor_engine/sdk_catalog.dart' show QudsSdkCatalog, QudsSdkSymbol;
export 'src/editor_engine/web_dart_preview.dart'
    show QudsDartPreviewResult, disassembleQudsBytecode, previewQudsAsDart;
export 'src/interpreter/kernel.dart'
    show
        QudsKernelModuleSchema,
        QudsKernelSchema,
        QudsWidgetDescriptor,
        QudsWidgetPropSpec;
