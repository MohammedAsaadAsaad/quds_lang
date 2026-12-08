/// Main DartPad-style interactive workbench page for QudsPad.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

import 'qudspad_code_editor.dart';
import 'qudspad_examples.dart';
import 'qudspad_output_renderer.dart';
import 'qudspad_share_codec.dart';

const String _defaultDartConvertSample = '''
class User {
  final String name;
  final int age;
  const User({required this.name, required this.age});

  User copyWith({String? name, int? age}) =>
      User(name: name ?? this.name, age: age ?? this.age);

  Map<String, dynamic> toJson() => {'name': name, 'age': age};

  factory User.fromJson(Map<String, dynamic> json) =>
      User(name: json['name'], age: json['age']);

  @override
  bool operator ==(Object other) =>
      other is User && other.name == name && other.age == age;

  @override
  int get hashCode => Object.hash(name, age);
}

void main() {
  final u = User(name: 'Ali', age: 28);
  print(u.name);
}
''';

class QudsPadWorkbenchPage extends StatefulWidget {
  const QudsPadWorkbenchPage({
    super.key,
    this.initialSource,
    this.initialArabic = false,
    this.initialDark = true,
    this.embedMode = false,
  });

  final String? initialSource;
  final bool initialArabic;
  final bool initialDark;
  final bool embedMode;

  @override
  State<QudsPadWorkbenchPage> createState() => _QudsPadWorkbenchPageState();
}

class _QudsPadWorkbenchPageState extends State<QudsPadWorkbenchPage>
    with SingleTickerProviderStateMixin {
  late final QudsHighlightController _controller;
  late final TextEditingController _dartInputController;
  late final TabController _rightTabs;
  final QudsEditorEngine _editorEngine = QudsEditorEngine();

  bool _isDark = true;
  bool _isArabic = false;
  bool _isRunning = false;
  String _selectedExampleId = qudsPadExamples.first.id;

  QudsEditorAnalysis? _analysis;
  QudsDartPreviewResult? _dartPreview;
  late QudsDartToQudsResult _dartToQudsResult;
  List<QudsLineProfile> _profileHotLines = const [];
  int _profileTotalCalls = 0;
  List<String> _consoleLines = const [];
  List<QudsOutput> _richOutputs = const [];
  String? _runtimeError;
  int _lastElapsedMs = 0;
  final Map<String, Object?> _interactiveValues = {};
  Timer? _analyzeDebounce;
  String _bytecodeText = '';

  String _t(String ar, String en) => _isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _isDark = widget.initialDark;
    _isArabic = widget.initialArabic;
    final startCode = widget.initialSource ?? qudsPadExamples.first.source;
    _controller = QudsHighlightController(text: startCode, isDark: _isDark);
    _dartInputController =
        TextEditingController(text: _defaultDartConvertSample.trim());
    _dartToQudsResult = convertDartSnippetToQuds(_dartInputController.text);
    _rightTabs = TabController(length: 5, vsync: this);
    _analyzeNow(startCode);
    unawaited(_runCode());
  }

  @override
  void dispose() {
    _analyzeDebounce?.cancel();
    _controller.dispose();
    _dartInputController.dispose();
    _rightTabs.dispose();
    super.dispose();
  }

  void _analyzeNow(String source) {
    final analysis = _editorEngine.analyze(source, file: 'main.quds');
    final preview = previewQudsAsDart(source, fileName: 'main.quds');
    final bytecode = _buildBytecodeDisassembly(source);
    if (!mounted) return;
    setState(() {
      _analysis = analysis;
      _dartPreview = preview;
      _bytecodeText = bytecode;
    });
  }

  String _buildBytecodeDisassembly(String source) =>
      disassembleQudsBytecode(source, fileName: 'main.quds');

  void _onCodeChanged(String value) {
    _analyzeDebounce?.cancel();
    _analyzeDebounce = Timer(
      const Duration(milliseconds: 220),
      () => _analyzeNow(value),
    );
  }

  Future<void> _runCode({bool preserveInputs = false}) async {
    if (_isRunning) return;
    final source = _controller.text;
    _analyzeNow(source);
    if (!preserveInputs) {
      _interactiveValues.clear();
    }
    setState(() {
      _isRunning = true;
      _runtimeError = null;
      if (!preserveInputs) {
        _richOutputs = const [];
      }
    });

    final sw = Stopwatch()..start();
    try {
      final sharedInteractive = <String, QudsInteractiveInput>{};
      final profiler = QudsProfiler(enabled: true);
      final session = QudsSession(
        policy: QudsExecutionPolicy.scientific(),
        profiler: profiler,
        hostModules: [
          buildQudsVizModule(sharedInteractiveRegistry: sharedInteractive),
          buildQudsDecoratorsModule(),
          buildQudsPhysicsModule(),
          buildQudsEngine3DModule(sharedInteractiveRegistry: sharedInteractive),
          buildQudsDataModule(),
          buildQudsPenModule(sharedInteractiveRegistry: sharedInteractive),
          buildQudsUiModule(),
        ],
      );

      final runnable = _wrapAutoMainIfNeeded(source);
      final res = await session.run(
        runnable,
        file: 'main.quds',
        interactiveInputs: Map<String, Object?>.from(_interactiveValues),
      );
      sw.stop();
      if (!mounted) return;
      setState(() {
        _isRunning = false;
        _lastElapsedMs = sw.elapsedMilliseconds;
        _consoleLines = List<String>.from(res.printedLines);
        _richOutputs = List<QudsOutput>.from(res.outputs);
        _runtimeError = res.succeeded ? null : '${res.error}';
        _profileHotLines = profiler.hotspots(top: 25);
        _profileTotalCalls = profiler.totalCalls;
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _isRunning = false;
        _lastElapsedMs = sw.elapsedMilliseconds;
        _consoleLines = const [];
        _richOutputs = const [];
        _runtimeError = '$e';
      });
    }
  }

  /// Automatically calls `main()` (awaiting if `async`) when the snippet
  /// defines a top-level `main` function and doesn't already invoke it.
  String _wrapAutoMainIfNeeded(String source) {
    final hasAsyncMain = RegExp(
      r'^main\s*\(\s*\)\s+async\b',
      multiLine: true,
    ).hasMatch(source);
    final hasSyncMain = !hasAsyncMain &&
        RegExp(r'^main\s*\(\s*\)', multiLine: true).hasMatch(source);
    final callsMainTopLevel =
        RegExp(r'^(?:await\s+)?main\s*\(\s*\)\s*$', multiLine: true)
            .hasMatch(source);
    if (callsMainTopLevel) return source;
    if (hasAsyncMain) return '$source\nawait main()\n';
    if (hasSyncMain) return '$source\nmain()\n';
    return source;
  }

  void _selectExample(QudsPadExample example) {
    setState(() {
      _selectedExampleId = example.id;
      _controller.text = example.source;
      _interactiveValues.clear();
    });
    _analyzeNow(example.source);
    unawaited(_runCode());
  }

  void _formatCode() {
    final formatted = _editorEngine.format(_controller.text);
    setState(() {
      _controller.text = formatted;
    });
    _analyzeNow(formatted);
    _showSnack(_t('✓ تم تنسيق كود قدس', '✓ Formatted Quds code'));
  }

  Future<void> _shareCode() async {
    final url = buildQudsPadShareUrl(Uri.base, _controller.text);
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    _showSnack(
      _t(
        '✓ تم نسخ رابط المشاركة إلى الحافظة!',
        '✓ Shareable QudsPad link copied to clipboard!',
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = _isDark ? const Color(0xFF070C17) : const Color(0xFFF1F5F9);
    final surface = _isDark ? const Color(0xFF0E1729) : const Color(0xFFFFFFFF);
    final border = _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final fg = _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final muted = _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final diagnostics =
        _analysis?.diagnostics ?? const <QudsEditorDiagnostic>[];
    final errorLines = {
      for (final d in diagnostics)
        if (d.severity == QudsDiagnosticSeverity.error) d.line,
    };

    return Directionality(
      textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(
            children: [
              _buildTopBar(surface, border, fg, muted),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 820;
                    final editorPane = _buildEditorPane(
                      surface,
                      border,
                      fg,
                      muted,
                      diagnostics,
                      errorLines,
                    );
                    final outputPane = _buildOutputPane(
                      surface,
                      border,
                      fg,
                      muted,
                    );
                    if (wide) {
                      return Row(
                        children: [
                          Expanded(flex: 11, child: editorPane),
                          Container(width: 1, color: border),
                          Expanded(flex: 10, child: outputPane),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(flex: 6, child: editorPane),
                        Container(height: 1, color: border),
                        Expanded(flex: 5, child: outputPane),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(Color surface, Color border, Color fg, Color muted) {
    if (widget.embedMode) {
      return Container(
        key: const Key('qudspad_embed_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: surface,
          border: Border(bottom: BorderSide(color: border)),
        ),
        child: Row(
          children: [
            const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFF10B981)),
            const SizedBox(width: 6),
            Text(
              'QudsPad',
              style: TextStyle(
                color: fg,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              key: const Key('qudspad_run_btn'),
              onPressed: _isRunning ? null : () => _runCode(),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: const Color(0xFF04140E),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(0, 28),
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: Text(
                _t('تشغيل', 'Run'),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              key: const Key('qudspad_share_btn'),
              tooltip: _t('نسخ الرابط', 'Copy Link'),
              onPressed: _shareCode,
              icon: Icon(Icons.share_rounded, size: 16, color: muted),
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      );
    }
    final selected = qudsPadExamples.firstWhere(
      (e) => e.id == _selectedExampleId,
      orElse: () => qudsPadExamples.first,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF38BDF8)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Q',
                  style: TextStyle(
                    color: Color(0xFF04140E),
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'QudsPad',
                        style: TextStyle(
                          color: fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          'v0.2.0',
                          style: TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _t(
                      'ساحة تجربة تفاعلية للغة قدس في المتصفح',
                      'Interactive Quds Language Playground',
                    ),
                    style: TextStyle(color: muted, fontSize: 10.5),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PopupMenuButton<QudsPadExample>(
                key: const Key('qudspad_examples_menu'),
                tooltip: _t('أمثلة جاهزة', 'Examples'),
                color: surface,
                onSelected: _selectExample,
                itemBuilder: (_) => [
                  for (final ex in qudsPadExamples)
                    PopupMenuItem(
                      value: ex,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            ex.title(_isArabic),
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            ex.subtitle(_isArabic),
                            style: TextStyle(color: muted, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _isDark
                        ? const Color(0xFF162033)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: Color(0xFF38BDF8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        selected.title(_isArabic),
                        style: TextStyle(
                          color: fg,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
              FilledButton.icon(
                key: const Key('qudspad_run_btn'),
                onPressed: _isRunning ? null : () => _runCode(),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: const Color(0xFF04140E),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 34),
                ),
                icon: _isRunning
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF04140E),
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(
                  _t('تشغيل', 'Run'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('qudspad_format_btn'),
                onPressed: _formatCode,
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 34),
                ),
                icon: const Icon(Icons.format_align_left_rounded, size: 15),
                label: Text(
                  _t('تنسيق', 'Format'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('qudspad_share_btn'),
                onPressed: _shareCode,
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 34),
                ),
                icon: const Icon(Icons.share_rounded, size: 15),
                label: Text(
                  _t('مشاركة', 'Share'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              IconButton(
                key: const Key('qudspad_lang_btn'),
                tooltip: _t('English', 'العربية'),
                onPressed: () => setState(() => _isArabic = !_isArabic),
                icon: Text(
                  _isArabic ? 'EN' : 'ع',
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              IconButton(
                key: const Key('qudspad_theme_btn'),
                tooltip: _t('تبديل المظهر', 'Toggle Theme'),
                onPressed: () {
                  setState(() {
                    _isDark = !_isDark;
                    _controller.isDark = _isDark;
                  });
                },
                icon: Icon(
                  _isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  size: 18,
                  color: fg,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _indentSelection({required bool outdent}) {
    final sel = _controller.selection;
    final start = sel.isValid ? sel.start : _controller.text.length;
    final end = sel.isValid ? sel.end : _controller.text.length;
    final res = _editorEngine.handleTab(
      _controller.text,
      start,
      end,
      outdent: outdent,
    );
    _controller.value = TextEditingValue(
      text: res.text,
      selection: TextSelection(
        baseOffset: res.selectionStart,
        extentOffset: res.selectionEnd,
      ),
    );
    _onCodeChanged(res.text);
  }

  Widget _buildEditorPane(
    Color surface,
    Color border,
    Color fg,
    Color muted,
    List<QudsEditorDiagnostic> diagnostics,
    Set<int> errorLines,
  ) {
    final errorsCount = diagnostics
        .where((d) => d.severity == QudsDiagnosticSeverity.error)
        .length;

    return Column(
      children: [
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Row(
            children: [
              const Icon(Icons.code_rounded,
                  size: 15, color: Color(0xFF10B981)),
              const SizedBox(width: 6),
              Text(
                'main.quds',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Tooltip(
                message: _t('إنقاص الإزاحة (Shift+Tab)', 'Outdent (Shift+Tab)'),
                child: InkWell(
                  key: const Key('qudspad_outdent_btn'),
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => _indentSelection(outdent: true),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.format_indent_decrease_rounded,
                      size: 15,
                      color: muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Tooltip(
                message: _t('زيادة الإزاحة (Tab)', 'Indent (Tab)'),
                child: InkWell(
                  key: const Key('qudspad_indent_btn'),
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => _indentSelection(outdent: false),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.format_indent_increase_rounded,
                      size: 15,
                      color: muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Ctrl+Enter',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  color: muted,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: QudsPadCodeEditor(
            controller: _controller,
            isDark: _isDark,
            errorLines: errorLines,
            onRunShortcut: () => unawaited(_runCode()),
            onChanged: _onCodeChanged,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: border)),
          ),
          child: Row(
            children: [
              Icon(
                errorsCount == 0
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                size: 14,
                color: errorsCount == 0
                    ? const Color(0xFF10B981)
                    : const Color(0xFFF87171),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  errorsCount == 0
                      ? _t(
                          'لا توجد أخطاء نحوية · جاهز للتشغيل',
                          'No syntax errors · Ready to run',
                        )
                      : 'L${diagnostics.first.line}: ${diagnostics.first.message}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: errorsCount == 0 ? muted : const Color(0xFFF87171),
                    fontSize: 11.5,
                  ),
                ),
              ),
              Text(
                '$_lastElapsedMs ms',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  color: muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOutputPane(
    Color surface,
    Color border,
    Color fg,
    Color muted,
  ) {
    return Column(
      children: [
        Container(
          height: 36,
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: TabBar(
            controller: _rightTabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 10),
            indicatorColor: const Color(0xFF10B981),
            labelColor: fg,
            unselectedLabelColor: muted,
            labelStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            tabs: [
              Tab(
                key: const Key('qudspad_tab_console'),
                text: _t('النتيجة والمعاينة', 'Console & Preview'),
              ),
              Tab(
                key: const Key('qudspad_tab_dart'),
                text: _t('كود Dart المولّد', 'Generated Dart'),
              ),
              Tab(
                key: const Key('qudspad_tab_dart_to_quds'),
                text: _t('Dart ← قدس', 'Dart → Quds'),
              ),
              Tab(
                key: const Key('qudspad_tab_profile'),
                text: _t('تحليل الأداء', 'Profile'),
              ),
              Tab(
                key: const Key('qudspad_tab_bytecode'),
                text: _t('البايت كود (VM)', 'Bytecode (VM)'),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _rightTabs,
            children: [
              _buildConsoleAndPreviewTab(fg, muted, border),
              _buildCodePreviewTab(
                _dartPreview?.dartCode ?? '',
                fg,
                muted,
                border,
                copyLabel: _t('نسخ Dart', 'Copy Dart'),
                showConcisenessStats: true,
              ),
              _buildDartToQudsTab(fg, muted, border),
              _buildProfileTab(fg, muted, border),
              _buildCodePreviewTab(
                _bytecodeText,
                fg,
                muted,
                border,
                copyLabel: _t('نسخ', 'Copy'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDartToQudsTab(Color fg, Color muted, Color border) {
    final panelBg = _isDark ? const Color(0xFF070D19) : const Color(0xFFFAFAFC);
    final cardBg = _isDark ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF);
    final res = _dartToQudsResult;

    return Container(
      color: panelBg,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.compare_arrows_rounded,
                    size: 16,
                    color: Color(0xFF38BDF8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _t('الصق كود Dart لتحويله إلى قدس 1.4',
                        'Paste Dart → Quds 1.4'),
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    key: const Key('qudspad_d2q_badge'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '${res.dartLines} Dart → ${res.qudsLines} Quds (-${res.savedPercent}%)',
                      style: const TextStyle(
                        color: Color(0xFF10B981),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('qudspad_d2q_load_btn'),
                    onPressed: res.qudsCode.trim().isEmpty
                        ? null
                        : () {
                            setState(() {
                              _controller.text = res.qudsCode;
                              _rightTabs.animateTo(0);
                            });
                            _analyzeNow(res.qudsCode);
                            unawaited(_runCode());
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: const Color(0xFF04140E),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 28),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 15),
                    label: Text(
                      _t('تشغيل في المحرر', 'Load & Run'),
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: TextField(
                      key: const Key('qudspad_d2q_input'),
                      controller: _dartInputController,
                      maxLines: null,
                      expands: true,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: fg,
                        height: 1.4,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: _t('الصق كود Dart هنا...',
                            'Paste Dart / Flutter code here...'),
                        hintStyle: TextStyle(color: muted, fontSize: 12),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _dartToQudsResult = convertDartSnippetToQuds(value);
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.45),
                      ),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        key: const Key('qudspad_d2q_output'),
                        res.qudsCode,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: fg,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab(Color fg, Color muted, Color border) {
    final panelBg = _isDark ? const Color(0xFF070D19) : const Color(0xFFFAFAFC);
    final cardBg = _isDark ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF);
    final srcLines = _controller.text.split('\n');
    final maxHits = _profileHotLines.isEmpty
        ? 1
        : _profileHotLines
            .map((e) => e.hits)
            .reduce((a, b) => a > b ? a : b)
            .clamp(1, 1 << 30);

    return Container(
      color: panelBg,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department_rounded,
                  size: 16, color: Color(0xFFF59E0B)),
              const SizedBox(width: 6),
              Text(
                _t('أكثر الأسطر استهلاكاً للأداء', 'Hot .quds Lines'),
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${_lastElapsedMs}ms • $_profileTotalCalls calls',
                style: TextStyle(color: muted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _profileHotLines.isEmpty
                ? Center(
                    child: Text(
                      _t('شغّل الكود لعرض تحليل الأداء.',
                          'Run code to inspect per-line hotspots.'),
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  )
                : ListView.separated(
                    itemCount: _profileHotLines.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 5),
                    itemBuilder: (_, idx) {
                      final entry = _profileHotLines[idx];
                      final ratio = (entry.hits / maxHits).clamp(0.05, 1.0);
                      final snippet =
                          (entry.line >= 1 && entry.line <= srcLines.length)
                              ? srcLines[entry.line - 1].trim()
                              : '';
                      final ms =
                          (entry.totalMicros / 1000.0).toStringAsFixed(2);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'L${entry.line}',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    snippet,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: fg,
                                      fontFamily: 'monospace',
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${entry.hits}x • ${ms}ms',
                                  style: TextStyle(
                                    color: muted,
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 4,
                                backgroundColor: border.withValues(alpha: 0.45),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  ratio > 0.65
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFFF59E0B),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsoleAndPreviewTab(Color fg, Color muted, Color border) {
    final consoleBg =
        _isDark ? const Color(0xFF070D19) : const Color(0xFFFAFAFC);

    return Container(
      color: consoleBg,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_runtimeError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                ),
              ),
              child: SelectableText(
                _runtimeError!,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'JetBrains Mono',
                  color: Color(0xFFFCA5A5),
                  fontSize: 12,
                ),
              ),
            ),
          if (_richOutputs.isNotEmpty) ...[
            QudsPadOutputRenderer(
              outputs: _richOutputs,
              isDark: _isDark,
              onInputChanged: (id, value) {
                _interactiveValues[id] = value;
                unawaited(_runCode(preserveInputs: true));
              },
            ),
            const SizedBox(height: 14),
          ],
          Container(
            key: const Key('qudspad_console_box'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _isDark ? const Color(0xFF0B1220) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.terminal_rounded,
                      size: 15,
                      color: Color(0xFF10B981),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _t('مخرجات الكونسول', 'Console Output'),
                      style: TextStyle(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (_consoleLines.isNotEmpty)
                      InkWell(
                        onTap: () => setState(() => _consoleLines = const []),
                        child: Text(
                          _t('مسح', 'Clear'),
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_consoleLines.isEmpty)
                  Text(
                    _isRunning
                        ? _t('جارٍ التنفيذ…', 'Running…')
                        : _t(
                            'اضغط تشغيل لعرض المخرجات هنا.',
                            'Press Run to see console output here.',
                          ),
                    style: TextStyle(color: muted, fontSize: 12),
                  )
                else
                  SelectableText(
                    _consoleLines.join('\n'),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      color: _isDark
                          ? const Color(0xFF86EFAC)
                          : const Color(0xFF065F46),
                      fontSize: 13,
                      height: 1.55,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _countCodeLines(String source, {required bool isDart}) {
    var count = 0;
    for (final raw in source.split('\n')) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      if (isDart ? t.startsWith('//') : t.startsWith('#')) continue;
      count++;
    }
    return count;
  }

  Widget _buildCodePreviewTab(
    String code,
    Color fg,
    Color muted,
    Color border, {
    required String copyLabel,
    bool showConcisenessStats = false,
  }) {
    final bg = _isDark ? const Color(0xFF070D19) : const Color(0xFFFAFAFC);
    final qudsLines = showConcisenessStats
        ? _countCodeLines(_controller.text, isDart: false)
        : 0;
    final dartLines =
        showConcisenessStats ? _countCodeLines(code, isDart: true) : 0;
    final savedPct = (dartLines > 0 && dartLines > qudsLines)
        ? ((1 - (qudsLines / dartLines)) * 100).round()
        : 0;

    return Container(
      color: bg,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (showConcisenessStats && dartLines > 0)
                Container(
                  key: const Key('qudspad_conciseness_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    savedPct > 0
                        ? _t(
                            'قدس: $qudsLines سطراً  ←  دارت: $dartLines سطراً  (أقصر بـ $savedPct%)',
                            'Quds: $qudsLines lines  →  Dart: $dartLines lines  (-$savedPct% shorter)',
                          )
                        : _t(
                            'قدس: $qudsLines سطراً  ·  دارت: $dartLines سطراً',
                            'Quds: $qudsLines lines  ·  Dart: $dartLines lines',
                          ),
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                const SizedBox.shrink(),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (mounted) _showSnack(_t('✓ تم النسخ', '✓ Copied'));
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: border),
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: Text(copyLabel, style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _isDark ? const Color(0xFF0B1220) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  code,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    color: _isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF1E293B),
                    fontSize: 12.5,
                    height: 1.55,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
