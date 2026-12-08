part of '../quds.dart';

Future<void> _profile(List<String> arguments) async {
  String? inputPath;
  var format = 'text';
  String? outputPath;
  String? flamegraphPath;
  var top = 15;
  var runs = 1;

  for (var i = 1; i < arguments.length; i++) {
    final arg = arguments[i];
    if (arg == '--help' || arg == '-h') {
      _help(['help', 'profile']);
      return;
    } else if (arg.startsWith('--format=')) {
      format = arg.substring('--format='.length).trim().toLowerCase();
    } else if (arg == '--format' && i + 1 < arguments.length) {
      format = arguments[++i].trim().toLowerCase();
    } else if (arg == '--json') {
      format = 'json';
    } else if (arg == '--folded') {
      format = 'folded';
    } else if (arg == '--html') {
      format = 'html';
    } else if (arg.startsWith('--output=')) {
      outputPath = arg.substring('--output='.length);
    } else if ((arg == '--output' || arg == '-o') && i + 1 < arguments.length) {
      outputPath = arguments[++i];
    } else if (arg.startsWith('--flamegraph=')) {
      flamegraphPath = arg.substring('--flamegraph='.length);
    } else if (arg == '--flamegraph' && i + 1 < arguments.length) {
      flamegraphPath = arguments[++i];
    } else if (arg.startsWith('--top=')) {
      top = int.tryParse(arg.substring('--top='.length)) ?? top;
    } else if (arg.startsWith('--runs=')) {
      runs = int.tryParse(arg.substring('--runs='.length)) ?? runs;
    } else if (!arg.startsWith('-') && inputPath == null) {
      inputPath = arg;
    } else {
      stderr.writeln('Unknown option for quds profile: $arg');
      exitCode = 64;
      return;
    }
  }

  if (inputPath == null) {
    stderr.writeln(
      'Usage: quds profile <file.quds> [--format=text|json|folded|html] [--flamegraph=<out.html>] [-o <file>] [--runs=N] [--top=N]',
    );
    exitCode = 64;
    return;
  }

  final file = File(inputPath);
  if (!file.existsSync()) {
    stderr.writeln('File not found: $inputPath');
    exitCode = 66;
    return;
  }

  try {
    final source = file.readAsStringSync();
    final report = await QudsProfileReport.profileSource(
      source,
      file: inputPath,
      runs: runs,
      rssBeforeBytes: ProcessInfo.currentRss,
      readRssBytes: () => ProcessInfo.currentRss,
    );

    if (flamegraphPath != null && flamegraphPath.isNotEmpty) {
      final out = File(flamegraphPath);
      out.parent.createSync(recursive: true);
      out.writeAsStringSync(report.toFlamegraphHtml(top: top));
    }

    final rendered = switch (format) {
      'json' => const JsonEncoder.withIndent('  ').convert(
          report.toJson(top: top),
        ),
      'folded' => report.toFoldedStacks(),
      'html' || 'flamegraph' => report.toFlamegraphHtml(top: top),
      'text' => report.formatTerminalReport(top: top),
      _ => throw FormatException('Unsupported profile format: $format'),
    };

    if (outputPath != null && outputPath.isNotEmpty) {
      final out = File(outputPath);
      out.parent.createSync(recursive: true);
      out.writeAsStringSync(rendered);
      if (format == 'text') {
        stdout.writeln('Wrote profile report to ${out.path}');
      }
    } else {
      stdout.writeln(rendered);
    }
    if (flamegraphPath != null &&
        flamegraphPath.isNotEmpty &&
        format == 'text') {
      stdout.writeln('Flamegraph HTML written to $flamegraphPath');
    }
  } catch (err) {
    stderr.writeln('quds profile failed: $err');
    exitCode = 1;
  }
}
