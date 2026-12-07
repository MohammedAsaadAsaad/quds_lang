import 'dart:io';

import 'package:quds/src/cli_aot_builder.dart';

Future<void> main(List<String> args) async {
  final root = Directory.current;
  final buildBoth = args.contains('--all');
  String? explicitOutput;
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--output' && i + 1 < args.length) {
      explicitOutput = args[++i];
    } else if (arg.startsWith('--output=')) {
      explicitOutput = arg.substring('--output='.length);
    }
  }
  final targets =
      buildBoth ? ['bin/quds.dart', 'bin/qweb.dart'] : ['bin/quds.dart'];

  for (final entry in targets) {
    String? outputPath;
    if (explicitOutput != null && explicitOutput.trim().isNotEmpty) {
      if (!buildBoth || entry == 'bin/quds.dart') {
        outputPath = explicitOutput;
      } else {
        final ext = Platform.isWindows ? '.exe' : '';
        outputPath =
            '${File(explicitOutput).parent.path}${Platform.pathSeparator}qweb$ext';
      }
    }
    stdout.writeln('Building native AOT binary for $entry...');
    final res = await buildQudsCliAot(
      repoRoot: root,
      entryScript: entry,
      outputPath: outputPath,
    );
    stdout.writeln(
      'Built ${res.binaryPath} (${res.formattedSize}) in ${res.elapsed.inMilliseconds}ms',
    );
  }
}
