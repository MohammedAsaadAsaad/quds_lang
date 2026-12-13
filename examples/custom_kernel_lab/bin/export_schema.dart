import 'dart:io';

import '../kernel/signal_kernel.dart';

/// Generates `examples/custom_kernel_lab/quds_kernel.json` directly from
/// [createSignalLabKernel] so Quds IDE / `QudsEditorEngine` stay in sync.
void main() {
  final kernel = createSignalLabKernel();
  final schema = kernel.toSchema();
  final outFile = File('examples/custom_kernel_lab/quds_kernel.json');
  outFile.writeAsStringSync('${schema.toJsonString()}\n');
  stdout.writeln(
    'Generated ${outFile.path} '
    '(${schema.modules.length} modules, ${schema.widgets.length} widgets).',
  );
  kernel.dispose();
}
