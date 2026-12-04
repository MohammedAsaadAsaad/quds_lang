/// Local persistent vault for Quds Control paired nodes and Ed25519 keys.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/panel_node.dart';

/// Persists paired [QudsControlNode] profiles securely with owner-only file
/// permissions (`0600` on Unix) and atomic file replacement.
class QudsNodeVault {
  QudsNodeVault({
    this.customDir,
    this.inMemoryOnly = false,
  });

  final String? customDir;
  final bool inMemoryOnly;
  List<QudsControlNode> _memoryNodes = [];

  Future<File?> _vaultFile() async {
    if (inMemoryOnly) return null;
    String dirPath;
    if (customDir != null) {
      dirPath = customDir!;
    } else {
      try {
        dirPath = (await getApplicationSupportDirectory()).path;
      } catch (_) {
        final home = Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.systemTemp.path;
        dirPath = '$home${Platform.pathSeparator}.quds_control';
      }
    }
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _chmodUnix(dir.path, '700');
    return File('${dir.path}${Platform.pathSeparator}quds_control_nodes.json');
  }

  static void _chmodUnix(String path, String mode) {
    if (Platform.isWindows || Platform.isAndroid || Platform.isIOS) return;
    try {
      Process.runSync('chmod', [mode, path]);
    } catch (_) {}
  }

  Future<List<QudsControlNode>> loadNodes() async {
    if (inMemoryOnly) {
      return List<QudsControlNode>.from(_memoryNodes);
    }
    final file = await _vaultFile();
    if (file == null || !file.existsSync()) return const [];
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            QudsControlNode.fromJson(item.cast<String, Object?>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveNodes(List<QudsControlNode> nodes) async {
    if (inMemoryOnly) {
      _memoryNodes = List<QudsControlNode>.from(nodes);
      return;
    }
    final file = await _vaultFile();
    if (file == null) return;
    final tmp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    tmp.writeAsStringSync(
      const JsonEncoder.withIndent('  ')
          .convert([for (final n in nodes) n.toJson()]),
    );
    _chmodUnix(tmp.path, '600');
    tmp.renameSync(file.path);
  }
}
