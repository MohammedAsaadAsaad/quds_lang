/// Full Project Package Manager (Add / Update / Upgrade / Remove + pub.dev Search)
/// for `Quds Web Control`.
///
/// Works seamlessly against both Remote Panel servers (via Ed25519-signed API)
/// and Local Synced Workspaces (direct filesystem + `dart pub`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';

/// Unified controller interface so the Package Manager UI works identically
/// for remote servers and local workspaces.
abstract class ProjectPackageDelegate {
  bool get canMutate;
  Future<QudsProjectPackagesSnapshot> load();
  Future<QudsProjectPackagesSnapshot> addPackage(String name, String? version);
  Future<QudsProjectPackagesSnapshot> updatePackage(
      String name, String? version);
  Future<QudsProjectPackagesSnapshot> removePackage(String name);
}

class RemoteProjectPackageDelegate implements ProjectPackageDelegate {
  RemoteProjectPackageDelegate({
    required this.node,
    required this.server,
    required this.apiClient,
  });

  final QudsControlNode node;
  final QudsManagedServer server;
  final QudsPanelApiClient apiClient;

  @override
  bool get canMutate => node.canAtLeast(QudsPanelRole.admin);

  @override
  Future<QudsProjectPackagesSnapshot> load() =>
      apiClient.fetchProjectPackages(node, server.targetId);

  @override
  Future<QudsProjectPackagesSnapshot> addPackage(
          String name, String? version) =>
      apiClient.addProjectPackage(
        node,
        server.targetId,
        name: name,
        version: version,
      );

  @override
  Future<QudsProjectPackagesSnapshot> updatePackage(
          String name, String? version) =>
      apiClient.updateProjectPackage(
        node,
        server.targetId,
        name: name,
        version: version,
      );

  @override
  Future<QudsProjectPackagesSnapshot> removePackage(String name) =>
      apiClient.removeProjectPackage(node, server.targetId, name: name);
}

class LocalProjectPackageDelegate implements ProjectPackageDelegate {
  LocalProjectPackageDelegate({
    required this.localDir,
    this.onMutated,
  });

  final String localDir;
  final VoidCallback? onMutated;

  @override
  bool get canMutate => true;

  @override
  Future<QudsProjectPackagesSnapshot> load() async {
    return QudsProjectPackagesSnapshot.fromJson(
      QudsPanelFileService.listProjectPackages(localDir),
    );
  }

  Future<(bool, String)> _tryRunLocalDartPub(List<String> args) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return (
        true,
        'Updated pubspec.yaml locally (run dart pub get on server on push).'
      );
    }
    try {
      final res = await Process.run('dart', args, workingDirectory: localDir)
          .timeout(const Duration(seconds: 45));
      return (res.exitCode == 0, '${res.stdout}\n${res.stderr}'.trim());
    } catch (e) {
      return (false, 'dart CLI unavailable locally: $e');
    }
  }

  @override
  Future<QudsProjectPackagesSnapshot> addPackage(
      String name, String? version) async {
    QudsPanelFileService.addOrUpdatePubPackage(
      localDir,
      name: name,
      version: version,
    );
    final pub = await _tryRunLocalDartPub(['pub', 'get']);
    onMutated?.call();
    final map = QudsPanelFileService.listProjectPackages(localDir);
    return QudsProjectPackagesSnapshot.fromJson({
      ...map,
      'pubOk': pub.$1,
      'pubOutput': pub.$2,
    });
  }

  @override
  Future<QudsProjectPackagesSnapshot> updatePackage(
      String name, String? version) async {
    if (name.trim().isNotEmpty &&
        version != null &&
        version.trim().isNotEmpty) {
      QudsPanelFileService.addOrUpdatePubPackage(
        localDir,
        name: name,
        version: version,
      );
    }
    final cmd = name.trim().isNotEmpty
        ? ['pub', 'upgrade', name.trim()]
        : ['pub', 'upgrade'];
    final pub = await _tryRunLocalDartPub(cmd);
    onMutated?.call();
    final map = QudsPanelFileService.listProjectPackages(localDir);
    return QudsProjectPackagesSnapshot.fromJson({
      ...map,
      'pubOk': pub.$1,
      'pubOutput': pub.$2,
    });
  }

  @override
  Future<QudsProjectPackagesSnapshot> removePackage(String name) async {
    QudsPanelFileService.removePubPackage(localDir, name: name);
    final pub = await _tryRunLocalDartPub(['pub', 'get']);
    onMutated?.call();
    final map = QudsPanelFileService.listProjectPackages(localDir);
    return QudsProjectPackagesSnapshot.fromJson({
      ...map,
      'pubOk': pub.$1,
      'pubOutput': pub.$2,
    });
  }
}

/// Opens the Project Package Manager modal sheet.
Future<void> showProjectPackageManagerSheet({
  required BuildContext context,
  required ProjectPackageDelegate delegate,
  required bool isArabic,
  required String projectTitle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: QudsColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: ProjectPackageManagerSheet(
        delegate: delegate,
        isArabic: isArabic,
        projectTitle: projectTitle,
      ),
    ),
  );
}

class ProjectPackageManagerSheet extends StatefulWidget {
  const ProjectPackageManagerSheet({
    super.key,
    required this.delegate,
    required this.isArabic,
    required this.projectTitle,
  });

  final ProjectPackageDelegate delegate;
  final bool isArabic;
  final String projectTitle;

  @override
  State<ProjectPackageManagerSheet> createState() =>
      _ProjectPackageManagerSheetState();
}

class _ProjectPackageManagerSheetState
    extends State<ProjectPackageManagerSheet> {
  final _nameCtrl = TextEditingController();
  final _verCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  QudsProjectPackagesSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  bool _searchingPub = false;
  String? _error;
  String _lastOutput = '';
  List<String> _searchResults = const [];

  static const _quickPresets = <(String, String)>[
    ('sqlite3', '^2.4.0'),
    ('crypto', '^3.0.3'),
    ('http', '^1.2.2'),
    ('postgres', '^3.4.0'),
    ('mailer', '^6.1.2'),
    ('uuid', '^4.5.1'),
    ('yaml', '^3.1.2'),
  ];

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _verCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap = await widget.delegate.load();
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _searchPubDev(String query) async {
    final q = query.trim();
    if (q.length < 2) {
      setState(() => _searchResults = const []);
      return;
    }
    setState(() => _searchingPub = true);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = Uri.https('pub.dev', '/api/search', {'q': q});
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 5));
      final res = await req.close().timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final text = await utf8.decoder.bind(res).join();
        final data = jsonDecode(text) as Map<String, Object?>;
        final pkgs = (data['packages'] as List?) ?? const [];
        final names = [
          for (final p in pkgs.take(10))
            if (p is Map && p['package'] != null) '${p['package']}',
        ];
        if (mounted) setState(() => _searchResults = names);
      }
    } catch (_) {
      // Graceful offline fallback
    } finally {
      client.close(force: true);
      if (mounted) setState(() => _searchingPub = false);
    }
  }

  Future<void> _runMutation(
    Future<QudsProjectPackagesSnapshot> Function() fn,
    String okMsg,
  ) async {
    if (_busy || !widget.delegate.canMutate) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final snap = await fn();
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _lastOutput = snap.pubOutput;
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              snap.pubOk ? const Color(0xFF047857) : const Color(0xFFB45309),
          content: Text(snap.pubOk
              ? okMsg
              : '$okMsg (${t('تنبيه pub get', 'pub warning')})'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  Future<void> _openEditVersionDialog(QudsProjectPackageInfo pkg) async {
    final ctrl = TextEditingController(text: pkg.constraint);
    final nextVer = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: QudsColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: QudsColors.border),
        ),
        title: Text(
          t('تحديث الحزمة ${pkg.name}', 'Update ${pkg.name}'),
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: qudsMonoStyle(size: 13),
          decoration: InputDecoration(
            labelText: t('قيد الإصدار (فارغ = أحدث نسخة)',
                'Version Constraint (blank = latest)'),
            hintText: '^3.0.6',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(t('تحديث الآن', 'Update')),
          ),
        ],
      ),
    );
    if (nextVer == null) return;
    await _runMutation(
      () => widget.delegate.updatePackage(
        pkg.name,
        nextVer.isEmpty ? null : nextVer,
      ),
      t('تم تحديث الحزمة ${pkg.name}', 'Updated ${pkg.name}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    return SafeArea(
      child: Column(
        children: [
          // Drag handle + title
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: QudsColors.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.inventory_2_rounded,
                        color: QudsColors.emerald, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('إدارة حزم المشروع', 'Project Package Manager'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            widget.projectTitle,
                            textDirection: TextDirection.ltr,
                            style: qudsMonoStyle(
                                size: 11.5, color: QudsColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (widget.delegate.canMutate)
                      TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runMutation(
                                  () => widget.delegate.updatePackage('', null),
                                  t('تمت ترقية جميع الحزم',
                                      'Upgraded all packages'),
                                ),
                        icon: const Icon(Icons.upgrade_rounded, size: 17),
                        label: Text(t('تحديث الكل', 'Upgrade All')),
                      ),
                    IconButton(
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: QudsColors.divider),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: QudsColors.coral.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: QudsColors.coral.withValues(alpha: 0.4)),
                          ),
                          child: Text(_error!,
                              style: const TextStyle(
                                  fontSize: 12.5, color: QudsColors.coral)),
                        ),

                      // Active Framework / Plugins / Native Badges
                      if (snap != null &&
                          (snap.framework != null ||
                              snap.plugins.isNotEmpty ||
                              snap.nativeLibraries.isNotEmpty)) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (snap.framework != null)
                              QudsStatusPill(
                                label: 'Framework: ${snap.framework}',
                                color: QudsColors.sky,
                              ),
                            for (final p in snap.plugins)
                              QudsStatusPill(
                                label: 'Plugin: ${p.split('/').last}',
                                color: QudsColors.emerald,
                              ),
                            for (final n in snap.nativeLibraries)
                              QudsStatusPill(
                                label: 'Native FFI: $n',
                                color: QudsColors.amber,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Add New Package Section
                      if (widget.delegate.canMutate) ...[
                        Text(
                          t('إضافة حزمة جديدة (pub.dev)',
                              'Add New Package (pub.dev)'),
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _searchCtrl,
                          style: qudsMonoStyle(size: 12.5),
                          decoration: InputDecoration(
                            hintText: t('ابحث في pub.dev (مثل sqlite3 أو http)',
                                'Search pub.dev (e.g. sqlite3, http)...'),
                            prefixIcon:
                                const Icon(Icons.search_rounded, size: 18),
                            suffixIcon: _searchingPub
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    ),
                                  )
                                : null,
                          ),
                          onSubmitted: _searchPubDev,
                        ),
                        if (_searchResults.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final pkgName in _searchResults)
                                ActionChip(
                                  label: Text(pkgName,
                                      style: qudsMonoStyle(size: 11.5)),
                                  onPressed: () {
                                    _nameCtrl.text = pkgName;
                                    _verCtrl.text = '';
                                  },
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final preset in _quickPresets)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '+ ${preset.$1}',
                                  textDirection: TextDirection.ltr,
                                  style: qudsMonoStyle(
                                      size: 11, color: QudsColors.emerald),
                                ),
                                onPressed: () {
                                  _nameCtrl.text = preset.$1;
                                  _verCtrl.text = preset.$2;
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _nameCtrl,
                                style: qudsMonoStyle(size: 12.5),
                                decoration: InputDecoration(
                                  labelText: t('اسم الحزمة', 'Package Name'),
                                  hintText: 'crypto',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _verCtrl,
                                style: qudsMonoStyle(size: 12.5),
                                decoration: InputDecoration(
                                  labelText: t('الإصدار', 'Version'),
                                  hintText: '^3.0.3',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () {
                                      final n = _nameCtrl.text.trim();
                                      if (n.isEmpty) return;
                                      final v = _verCtrl.text.trim();
                                      _runMutation(
                                        () => widget.delegate.addPackage(
                                            n, v.isEmpty ? null : v),
                                        t('تمت إضافة الحزمة $n', 'Added $n'),
                                      ).then((_) {
                                        _nameCtrl.clear();
                                        _verCtrl.clear();
                                      });
                                    },
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: Text(t('إضافة', 'Add')),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                      ],

                      // Installed Dependencies List
                      Text(
                        t('الحزم المثبّتة (${snap?.dependencies.length ?? 0})',
                            'Installed Packages (${snap?.dependencies.length ?? 0})'),
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      if (snap == null || snap.dependencies.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: QudsColors.bg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: QudsColors.border),
                          ),
                          child: Text(
                            t('لا توجد حزم خارجية مضافة في pubspec.yaml بعد.',
                                'No external packages in pubspec.yaml yet.'),
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: QudsColors.textSecondary),
                          ),
                        )
                      else
                        QudsListGroup(
                          children: [
                            for (final dep in snap.dependencies)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    Icon(
                                      dep.isCore
                                          ? Icons.verified_rounded
                                          : Icons.extension_rounded,
                                      size: 18,
                                      color: dep.isCore
                                          ? QudsColors.sky
                                          : QudsColors.emerald,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            dep.name,
                                            textDirection: TextDirection.ltr,
                                            style: qudsMonoStyle(
                                              size: 13,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            dep.resolvedVersion != null
                                                ? '${dep.constraint}  •  locked ${dep.resolvedVersion}'
                                                : dep.constraint,
                                            textDirection: TextDirection.ltr,
                                            style: qudsMonoStyle(
                                              size: 11,
                                              color: QudsColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (widget.delegate.canMutate &&
                                        !dep.isCore)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: t('تحديث', 'Update'),
                                            onPressed: _busy
                                                ? null
                                                : () =>
                                                    _openEditVersionDialog(dep),
                                            icon: const Icon(
                                                Icons.system_update_alt_rounded,
                                                size: 18,
                                                color: QudsColors.sky),
                                          ),
                                          IconButton(
                                            tooltip: t('إزالة', 'Remove'),
                                            onPressed: _busy
                                                ? null
                                                : () => _runMutation(
                                                      () => widget.delegate
                                                          .removePackage(
                                                              dep.name),
                                                      t('تمت إزالة ${dep.name}',
                                                          'Removed ${dep.name}'),
                                                    ),
                                            icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18,
                                                color: QudsColors.coral),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),

                      if (_lastOutput.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          t('مخرجات pub:', 'pub output:'),
                          style: const TextStyle(
                              fontSize: 12, color: QudsColors.textSecondary),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF05080F),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: QudsColors.border),
                          ),
                          child: SelectableText(
                            _lastOutput,
                            textDirection: TextDirection.ltr,
                            style: qudsMonoStyle(
                                size: 11, color: QudsColors.textSecondary),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
