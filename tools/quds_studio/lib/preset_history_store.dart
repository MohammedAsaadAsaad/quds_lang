/// Persistent tracker of opened examples and workspaces in Quds Studio.
///
/// Stores opened preset IDs and workspace template IDs atomically in the app's
/// support directory so the Tree Explorer can visually distinguish opened vs.
/// unopened examples across sessions and filter by exploration progress.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class PresetHistoryStore {
  PresetHistoryStore({this.inMemoryOnly = false});

  final bool inMemoryOnly;
  final Set<String> _openedPresetIds = <String>{};
  final Set<String> _openedWorkspaceIds = <String>{};
  bool _loaded = false;
  File? _backingFile;

  Set<String> get openedPresetIds => Set.unmodifiable(_openedPresetIds);
  Set<String> get openedWorkspaceIds => Set.unmodifiable(_openedWorkspaceIds);

  bool isPresetOpened(String id) => _openedPresetIds.contains(id);
  bool isWorkspaceOpened(String id) => _openedWorkspaceIds.contains(id);

  Future<File?> _resolveFile() async {
    if (inMemoryOnly) return null;
    if (_backingFile != null) return _backingFile;
    try {
      final dir = await getApplicationSupportDirectory();
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _backingFile = File(
          '${dir.path}${Platform.pathSeparator}quds_studio_opened_v1.json');
      return _backingFile;
    } catch (_) {
      // Fallback safely in headless widget tests without platform channels.
      return null;
    }
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final file = await _resolveFile();
    if (file == null || !file.existsSync()) return;
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        final presets = decoded['presets'];
        if (presets is List) {
          for (final item in presets) {
            if (item is String && item.isNotEmpty) {
              _openedPresetIds.add(item);
            }
          }
        }
        final workspaces = decoded['workspaces'];
        if (workspaces is List) {
          for (final item in workspaces) {
            if (item is String && item.isNotEmpty) {
              _openedWorkspaceIds.add(item);
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      final payload = jsonEncode({
        'version': 1,
        'presets': _openedPresetIds.toList()..sort(),
        'workspaces': _openedWorkspaceIds.toList()..sort(),
      });
      final tmp = File(
        '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      tmp.writeAsStringSync(payload);
      tmp.renameSync(file.path);
    } catch (_) {}
  }

  bool markPresetOpened(String id) {
    if (id.isEmpty) return false;
    final added = _openedPresetIds.add(id);
    if (added) {
      _persist();
    }
    return added;
  }

  bool markWorkspaceOpened(String id) {
    if (id.isEmpty) return false;
    final added = _openedWorkspaceIds.add(id);
    if (added) {
      _persist();
    }
    return added;
  }

  Future<void> clearAll() async {
    _openedPresetIds.clear();
    _openedWorkspaceIds.clear();
    await _persist();
  }
}
