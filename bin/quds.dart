import 'package:quds/src/toolchain_update.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:yaml_edit/yaml_edit.dart';

import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:quds/quds.dart';
import 'package:quds/web_server.dart';
import 'package:quds/src/flutter_project.dart';
import 'package:quds/src/flutter_live.dart';
import 'package:quds/src/flutter_debug_live.dart';
import 'package:quds/src/libraries.dart'
    show libraryTarget, resolveLibraryPath, packageUsesFlutter, packageFileInfo;
import 'package:quds/src/walk.dart';
import 'package:quds/src/sdk.dart';
import 'package:quds/src/cli_ui.dart';
import 'package:quds/src/compile_bundle_writer.dart';
import 'package:quds/src/coverage_lcov.dart';
import 'package:quds/src/doc_html_site.dart';
import 'package:quds/src/linter.dart';
import 'package:quds/src/linter_fixer.dart';
import 'package:quds/src/package_lockfile.dart';
import 'package:quds/src/parallel_package_builder.dart';
import 'package:quds/src/profile_report.dart';
import 'package:quds/src/rich_diagnostic_formatter.dart';
import 'package:quds/src/security_auditor.dart';
import 'package:quds/src/toolchain.dart';

part 'cli/cli_help_doctor_install.dart';
part 'cli/build_and_compile_command.dart';
part 'cli/run_analyze_test_command.dart';
part 'cli/create_flutter_pub_command.dart';
part 'cli/doc_migrate_lsp_debug_command.dart';
part 'cli/web_and_craft_command.dart';
part 'cli/qbc_push_and_app_command.dart';
part 'cli/profile_command.dart';

Future<void> main(List<String> rawArguments) async {
  final parsed = extractGlobalCliFlags(rawArguments);
  CliUi.current = CliUi.detect(verbose: parsed.verbose, quiet: parsed.quiet);
  final arguments = parsed.arguments;
  if (arguments.isEmpty) {
    _usage();
    return;
  }
  final first = arguments.first;
  if (first == '--version' || first == '-v' || first == 'version') {
    await _version(arguments);
    return;
  }
  if (first.endsWith('.quds') && !first.startsWith('-')) {
    await _run(['run', ...arguments]);
    return;
  }
  const qudsHelpCommands = {
    'build',
    'compile',
    'analyze',
    'lint',
    'test',
    'format',
    'fix',
    'create',
    'doc',
    'migrate',
    'benchmark',
    'profile',
    'doctor',
    'install',
    'update',
    'lsp',
    'debug',
  };
  if (qudsHelpCommands.contains(first) &&
      first != 'compile' &&
      _hasHelpFlag(arguments.skip(1))) {
    _help(['help', first]);
    return;
  }
  switch (first) {
    case 'build':
      if (arguments.length > 1 &&
          const {
            'apk',
            'appbundle',
            'web',
            'linux',
            'windows',
            'macos',
            'ios',
            'ipa',
            'bundle'
          }.contains(arguments[1])) {
        await _run(['run', ...arguments.skip(2)], buildTarget: arguments[1]);
      } else {
        await _build(arguments);
      }
      await _maybeNotifyCachedUpdate();
    case 'compile':
      await _compile(arguments);
    case 'run':
      if (arguments.length >= 2 &&
          arguments[1].toLowerCase().endsWith('.qapp')) {
        await _appCommand(['run', ...arguments.skip(1)]);
      } else {
        await _run(arguments);
      }
      await _maybeNotifyCachedUpdate();
    case 'analyze':
      await _analyze(arguments);
      await _maybeNotifyCachedUpdate();
    case 'lint':
      _lint(arguments);
    case 'audit':
      _audit(arguments);
    case 'lock':
      _lock(arguments);
    case 'test':
      await _test(arguments);
      await _maybeNotifyCachedUpdate();
    case 'format':
      await _format(arguments);
    case 'fix':
      _fix(arguments);
    case 'create':
      await _create(arguments);
      await _maybeNotifyCachedUpdate();
    case 'doc-preview':
      await _docPreviewService();
    case 'flutter':
      await _flutterCommand(arguments.skip(1).toList());
    case 'dart':
      await _dartCommand(arguments.skip(1).toList());
    case 'devtools':
      await _devtools(arguments.skip(1).toList());
    case 'info':
      await _info(arguments.skip(1).toList());
    case 'pub':
      await _pubCommand(arguments.skip(1).toList());
    case 'add':
    case 'remove':
    case 'get':
    case 'upgrade':
    case 'outdated':
    case 'deps':
    case 'publish':
      await _pub(first, arguments);
    case 'doc':
      await _doc(arguments);
    case 'migrate':
      await _migrate(arguments);
    case 'benchmark':
      await _benchmark(arguments);
    case 'profile':
      await _profile(arguments);
    case 'help':
    case '--help':
    case '-h':
      _help(arguments);
    case 'doctor':
      await _doctor(arguments);
    case 'install':
      await _install(arguments);
    case 'update':
      await _update(arguments);
    case 'lsp':
      final session = LspSession()..background = true;
      _serve(session);
    case 'debug':
      await _debug(arguments);
    case 'eval':
      await _eval(arguments.skip(1).toList());
    case 'repl':
      await _repl(arguments.skip(1).toList());
    case 'serve':
      await _webServe(arguments.skip(1).toList());
    case 'ps':
      await _webPs();
    case 'stop':
      await _webStop(arguments.skip(1).toList());
    case 'web':
      await _webCommand(arguments.skip(1).toList());
    case 'craft':
      await _craftCommand(arguments.skip(1).toList());
    case 'keygen':
      await _keygenCommand(arguments.skip(1).toList());
    case 'compile-qbc':
      await _compileQbcCommand(arguments.skip(1).toList());
    case 'verify-qbc':
      await _verifyQbcCommand(arguments.skip(1).toList());
    case 'run-qbc':
      await _runQbcCommand(arguments.skip(1).toList());
    case 'push':
      await _pushCommand(arguments.skip(1).toList());
    case 'worker':
      await _workerCommand(arguments.skip(1).toList());
    case 'plugin':
      await _pluginCommand(arguments.skip(1).toList());
    case 'app':
      await _appCommand(arguments.skip(1).toList());
    default:
      _usage();
  }
}
