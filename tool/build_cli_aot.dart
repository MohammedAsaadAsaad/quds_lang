import 'dart:io';

import 'package:quds/src/cli_aot_builder.dart';

Future<void> main(List<String> args) async {
  final root = Directory.current;
  final buildBoth = args.contains('--all');
  final targets =
      buildBoth ? ['bin/quds.dart', 'bin/qweb.dart'] : ['bin/quds.dart'];

  for (final entry in targets) {
    stdout.writeln('Building native AOT binary for $entry...');
    final res = await buildQudsCliAot(repoRoot: root, entryScript: entry);
    stdout.writeln(
      'Built ${res.binaryPath} (${res.formattedSize}) in ${res.elapsed.inMilliseconds}ms',
    );
  }
}
