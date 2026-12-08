/// Pure-Dart Debug Adapter Protocol (DAP) server backed directly by
/// [QudsDebugController] and [QudsSession].
///
/// Supports breakpoints (unconditional, conditional, hit-count, logpoints),
/// `launch`, `configurationDone`, `threads`, `stackTrace`, `scopes`,
/// `variables`, `continue`, `next` (stepOver), `stepIn`, `stepOut`, `pause`,
/// `evaluate`, and `disconnect`/`terminate`. Zero `dart:io` dependencies.
library;

import 'dart:async';

import 'debugger.dart';
import 'policy.dart';
import 'session.dart';
import 'values.dart';

/// Callback emitting an outbound DAP message (response or event).
typedef QudsDapEmitter = void Function(Map<String, dynamic> message);

/// Callback loading source text for a `.quds` file path during `launch`.
typedef QudsDapFileReader = String? Function(String path);

/// Stateful DAP session wrapping a live [QudsSession] and [QudsDebugController].
class QudsDapSession {
  QudsDapSession({
    required this.send,
    this.readFile,
    QudsExecutionPolicy? policy,
  }) : _policy = policy ?? QudsExecutionPolicy.scientific();

  final QudsDapEmitter send;
  final QudsDapFileReader? readFile;
  final QudsExecutionPolicy _policy;

  final QudsDebugController controller = QudsDebugController();
  late final QudsSession _session = QudsSession(
    policy: _policy,
    debugger: controller,
  );

  int _seq = 1;
  bool _launched = false;
  String? _programPath;
  String? _programSource;
  Completer<void>? _configDone;
  StreamSubscription<QudsDebugPauseEvent>? _pauseSub;
  Future<void>? _runFuture;

  /// Handles one inbound DAP JSON request message and emits responses/events
  /// via [send].
  Future<void> handleMessage(Map<String, dynamic> message) async {
    if (message['type'] != 'request') return;
    final command = message['command'] as String? ?? '';
    final reqSeq = (message['seq'] as num?)?.toInt() ?? 0;
    final args = (message['arguments'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};

    switch (command) {
      case 'initialize':
        _respond(reqSeq, command, body: {
          'supportsConfigurationDoneRequest': true,
          'supportsConditionalBreakpoints': true,
          'supportsHitConditionalBreakpoints': true,
          'supportsLogPoints': true,
          'supportsEvaluateForHovers': true,
          'supportsTerminateRequest': true,
        });
        _emitEvent('initialized');
        return;

      case 'setBreakpoints':
        final sourceMap =
            (args['source'] as Map?)?.cast<String, dynamic>() ?? const {};
        final file = (sourceMap['path'] as String?) ??
            (sourceMap['name'] as String?) ??
            '<session>';
        final rawBps = (args['breakpoints'] as List?) ?? const [];
        final parsed = <QudsBreakpoint>[];
        final verified = <Map<String, dynamic>>[];
        for (final item in rawBps) {
          if (item is! Map) continue;
          final line = (item['line'] as num?)?.toInt();
          if (line == null || line < 1) continue;
          final cond = item['condition'] as String?;
          final hitRaw = item['hitCondition'] as String?;
          final hitCount = hitRaw == null ? null : int.tryParse(hitRaw.trim());
          final logMsg = item['logMessage'] as String?;
          parsed.add(QudsBreakpoint(
            file: file,
            line: line,
            condition: (cond == null || cond.trim().isEmpty) ? null : cond,
            hitCount: hitCount,
            logMessage:
                (logMsg == null || logMsg.trim().isEmpty) ? null : logMsg,
          ));
          verified.add({
            'verified': true,
            'line': line,
            'source': {'path': file},
          });
        }
        controller.setBreakpoints(file, parsed);
        _respond(reqSeq, command, body: {'breakpoints': verified});
        return;

      case 'launch':
        final program = args['program'] as String?;
        final inlineSource = args['source'] as String?;
        final stopOnEntry = args['stopOnEntry'] == true;
        final resolvedSource = inlineSource ??
            (program != null && readFile != null ? readFile!(program) : null);
        if (resolvedSource == null) {
          _respond(
            reqSeq,
            command,
            success: false,
            message: 'Unable to load Quds program: ${program ?? '<none>'}',
          );
          return;
        }
        _programPath = program ?? '<session>';
        _programSource = resolvedSource;
        controller.stopOnEntry = stopOnEntry;
        _configDone = Completer<void>();
        _launched = true;
        _respond(reqSeq, command);
        return;

      case 'configurationDone':
        _respond(reqSeq, command);
        if (_launched && _runFuture == null) {
          if (_configDone != null && !_configDone!.isCompleted) {
            _configDone!.complete();
          }
          _startProgram();
        }
        return;

      case 'threads':
        _respond(reqSeq, command, body: {
          'threads': [
            {'id': 1, 'name': 'Quds Main'},
          ],
        });
        return;

      case 'stackTrace':
        final pause = controller.currentPause;
        if (pause == null) {
          _respond(reqSeq, command, body: {
            'stackFrames': const <Map<String, dynamic>>[],
            'totalFrames': 0,
          });
          return;
        }
        final frames = <Map<String, dynamic>>[];
        if (pause.stackFrames.isEmpty) {
          frames.add({
            'id': 0,
            'name': '<main>',
            'source': {'path': pause.span.file},
            'line': pause.span.line,
            'column': pause.span.column,
          });
        } else {
          for (var i = 0; i < pause.stackFrames.length; i++) {
            final f = pause.stackFrames[i];
            final span = i == 0 ? pause.span : f.span;
            frames.add({
              'id': i,
              'name': f.functionName,
              'source': {'path': span.file},
              'line': span.line,
              'column': span.column,
            });
          }
        }
        _respond(reqSeq, command, body: {
          'stackFrames': frames,
          'totalFrames': frames.length,
        });
        return;

      case 'scopes':
        final frameId = (args['frameId'] as num?)?.toInt() ?? 0;
        _respond(reqSeq, command, body: {
          'scopes': [
            {
              'name': 'Locals',
              'variablesReference': frameId * 2 + 1,
              'expensive': false,
            },
            {
              'name': 'Globals',
              'variablesReference': frameId * 2 + 2,
              'expensive': false,
            },
          ],
        });
        return;

      case 'variables':
        final ref = (args['variablesReference'] as num?)?.toInt() ?? 0;
        final pause = controller.currentPause;
        if (pause == null || ref <= 0) {
          _respond(reqSeq, command,
              body: {'variables': const <Map<String, dynamic>>[]});
          return;
        }
        final isLocals = ref.isOdd;
        final map = isLocals ? pause.locals : pause.globals;
        final vars = <Map<String, dynamic>>[
          for (final entry in map.entries)
            {
              'name': entry.key,
              'value': qudsFormatValue(entry.value),
              'type': qudsTypeName(entry.value),
              'variablesReference': 0,
            },
        ];
        _respond(reqSeq, command, body: {'variables': vars});
        return;

      case 'evaluate':
        final expr = (args['expression'] as String?)?.trim() ?? '';
        final frameId = (args['frameId'] as num?)?.toInt() ?? 0;
        final pause = controller.currentPause;
        if (pause == null || expr.isEmpty) {
          _respond(
            reqSeq,
            command,
            success: false,
            message: 'Program is not paused.',
          );
          return;
        }
        try {
          final val = await pause.evaluate(expr, frameIndex: frameId);
          _respond(reqSeq, command, body: {
            'result': qudsFormatValue(val),
            'type': qudsTypeName(val),
            'variablesReference': 0,
          });
        } catch (e) {
          _respond(reqSeq, command, success: false, message: '$e');
        }
        return;

      case 'continue':
        _respond(reqSeq, command, body: {'allThreadsContinued': true});
        controller.continueRun();
        return;

      case 'next':
        _respond(reqSeq, command);
        controller.stepOver();
        return;

      case 'stepIn':
        _respond(reqSeq, command);
        controller.stepInto();
        return;

      case 'stepOut':
        _respond(reqSeq, command);
        controller.stepOut();
        return;

      case 'pause':
        controller.pause();
        _respond(reqSeq, command);
        return;

      case 'disconnect':
      case 'terminate':
        controller.stop();
        _respond(reqSeq, command);
        await dispose();
        return;

      default:
        _respond(
          reqSeq,
          command,
          success: false,
          message: 'Unsupported DAP command: $command',
        );
    }
  }

  void _startProgram() {
    final file = _programPath ?? '<session>';
    final source = _programSource ?? '';
    _pauseSub?.cancel();
    _pauseSub = controller.onPaused.listen((pause) {
      _emitEvent('stopped', body: {
        'reason': switch (pause.reason) {
          QudsPauseReason.entry => 'entry',
          QudsPauseReason.breakpoint => 'breakpoint',
          QudsPauseReason.step => 'step',
          QudsPauseReason.pause => 'pause',
          QudsPauseReason.exception => 'exception',
        },
        'threadId': 1,
        'allThreadsStopped': true,
      });
    });

    _runFuture = () async {
      final res = await _session.run(source, file: file);
      for (final line in res.printedLines) {
        _emitEvent('output', body: {
          'category': 'stdout',
          'output': '$line\n',
        });
      }
      if (!res.succeeded && res.error != null) {
        _emitEvent('output', body: {
          'category': 'stderr',
          'output': '${res.error}\n',
        });
      }
      _emitEvent('exited', body: {'exitCode': res.succeeded ? 0 : 1});
      _emitEvent('terminated');
    }();
  }

  /// Waits for the launched program to finish (if running).
  Future<void> get done => _runFuture ?? Future<void>.value();

  Future<void> dispose() async {
    await _pauseSub?.cancel();
    _pauseSub = null;
  }

  void _respond(
    int requestSeq,
    String command, {
    bool success = true,
    String? message,
    Map<String, dynamic>? body,
  }) {
    send({
      'seq': _seq++,
      'type': 'response',
      'request_seq': requestSeq,
      'success': success,
      'command': command,
      if (message != null) 'message': message,
      if (body != null) 'body': body,
    });
  }

  void _emitEvent(String event, {Map<String, dynamic>? body}) {
    send({
      'seq': _seq++,
      'type': 'event',
      'event': event,
      if (body != null) 'body': body,
    });
  }
}
