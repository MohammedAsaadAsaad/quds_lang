/// Hierarchical Collapsible Tree Explorer & Sleek Context Bar for Quds Studio
/// (1,000+ Register-VM presets across 26 categories + 31 full Workspaces)
/// with persistent opened vs. unopened tracking.
library;

import 'package:flutter/material.dart';

import 'presets.dart';
import 'project_templates.dart';

enum StudioFilterKind {
  all,
  animatedOnly,
  pen,
  apps,
  games,
  simulations,
  engineering,
  finance,
  benchmarks,
  physics,
  chemistry,
  mathematics,
  waves,
  geometry,
  astronomy,
  biology,
  machineLearning,
  cybersecurity,
  signalProcessing,
  arabicIslamic,
  earthClimate,
  musicVisuals,
  roboticsControl,
  networkingWeb,
  math3d,
  algorithms,
  language,
  tools,
}

extension StudioFilterExt on StudioFilterKind {
  String label(bool isArabic) => switch (this) {
        StudioFilterKind.all => isArabic ? 'الكل' : 'All',
        StudioFilterKind.animatedOnly => isArabic ? '⚡ حركة حية' : '⚡ Motion',
        StudioFilterKind.pen => StudioCategory.pen.shortLabel(isArabic),
        StudioFilterKind.apps => StudioCategory.apps.shortLabel(isArabic),
        StudioFilterKind.games => StudioCategory.games.shortLabel(isArabic),
        StudioFilterKind.simulations =>
          StudioCategory.simulations.shortLabel(isArabic),
        StudioFilterKind.engineering =>
          StudioCategory.engineering.shortLabel(isArabic),
        StudioFilterKind.finance => StudioCategory.finance.shortLabel(isArabic),
        StudioFilterKind.benchmarks =>
          StudioCategory.benchmarks.shortLabel(isArabic),
        StudioFilterKind.physics => StudioCategory.physics.shortLabel(isArabic),
        StudioFilterKind.chemistry =>
          StudioCategory.chemistry.shortLabel(isArabic),
        StudioFilterKind.mathematics =>
          StudioCategory.mathematics.shortLabel(isArabic),
        StudioFilterKind.waves => StudioCategory.waves.shortLabel(isArabic),
        StudioFilterKind.geometry =>
          StudioCategory.geometry.shortLabel(isArabic),
        StudioFilterKind.astronomy =>
          StudioCategory.astronomy.shortLabel(isArabic),
        StudioFilterKind.biology => StudioCategory.biology.shortLabel(isArabic),
        StudioFilterKind.machineLearning =>
          StudioCategory.machineLearning.shortLabel(isArabic),
        StudioFilterKind.cybersecurity =>
          StudioCategory.cybersecurity.shortLabel(isArabic),
        StudioFilterKind.signalProcessing =>
          StudioCategory.signalProcessing.shortLabel(isArabic),
        StudioFilterKind.arabicIslamic =>
          StudioCategory.arabicIslamic.shortLabel(isArabic),
        StudioFilterKind.earthClimate =>
          StudioCategory.earthClimate.shortLabel(isArabic),
        StudioFilterKind.musicVisuals =>
          StudioCategory.musicVisuals.shortLabel(isArabic),
        StudioFilterKind.roboticsControl =>
          StudioCategory.roboticsControl.shortLabel(isArabic),
        StudioFilterKind.networkingWeb =>
          StudioCategory.networkingWeb.shortLabel(isArabic),
        StudioFilterKind.math3d => StudioCategory.math3d.shortLabel(isArabic),
        StudioFilterKind.algorithms =>
          StudioCategory.algorithms.shortLabel(isArabic),
        StudioFilterKind.language =>
          StudioCategory.language.shortLabel(isArabic),
        StudioFilterKind.tools => StudioCategory.tools.shortLabel(isArabic),
      };

  StudioCategory? get category => switch (this) {
        StudioFilterKind.pen => StudioCategory.pen,
        StudioFilterKind.apps => StudioCategory.apps,
        StudioFilterKind.games => StudioCategory.games,
        StudioFilterKind.simulations => StudioCategory.simulations,
        StudioFilterKind.engineering => StudioCategory.engineering,
        StudioFilterKind.finance => StudioCategory.finance,
        StudioFilterKind.benchmarks => StudioCategory.benchmarks,
        StudioFilterKind.physics => StudioCategory.physics,
        StudioFilterKind.chemistry => StudioCategory.chemistry,
        StudioFilterKind.mathematics => StudioCategory.mathematics,
        StudioFilterKind.waves => StudioCategory.waves,
        StudioFilterKind.geometry => StudioCategory.geometry,
        StudioFilterKind.astronomy => StudioCategory.astronomy,
        StudioFilterKind.biology => StudioCategory.biology,
        StudioFilterKind.machineLearning => StudioCategory.machineLearning,
        StudioFilterKind.cybersecurity => StudioCategory.cybersecurity,
        StudioFilterKind.signalProcessing => StudioCategory.signalProcessing,
        StudioFilterKind.arabicIslamic => StudioCategory.arabicIslamic,
        StudioFilterKind.earthClimate => StudioCategory.earthClimate,
        StudioFilterKind.musicVisuals => StudioCategory.musicVisuals,
        StudioFilterKind.roboticsControl => StudioCategory.roboticsControl,
        StudioFilterKind.networkingWeb => StudioCategory.networkingWeb,
        StudioFilterKind.math3d => StudioCategory.math3d,
        StudioFilterKind.algorithms => StudioCategory.algorithms,
        StudioFilterKind.language => StudioCategory.language,
        StudioFilterKind.tools => StudioCategory.tools,
        _ => null,
      };

  bool matches(StudioPreset p) => switch (this) {
        StudioFilterKind.all => true,
        StudioFilterKind.animatedOnly => p.isAnimated,
        StudioFilterKind.pen => p.category == StudioCategory.pen,
        StudioFilterKind.apps => p.category == StudioCategory.apps,
        StudioFilterKind.games => p.category == StudioCategory.games,
        StudioFilterKind.simulations =>
          p.category == StudioCategory.simulations,
        StudioFilterKind.engineering =>
          p.category == StudioCategory.engineering,
        StudioFilterKind.finance => p.category == StudioCategory.finance,
        StudioFilterKind.benchmarks => p.category == StudioCategory.benchmarks,
        StudioFilterKind.physics => p.category == StudioCategory.physics,
        StudioFilterKind.chemistry => p.category == StudioCategory.chemistry,
        StudioFilterKind.mathematics =>
          p.category == StudioCategory.mathematics,
        StudioFilterKind.waves => p.category == StudioCategory.waves,
        StudioFilterKind.geometry => p.category == StudioCategory.geometry,
        StudioFilterKind.astronomy => p.category == StudioCategory.astronomy,
        StudioFilterKind.biology => p.category == StudioCategory.biology,
        StudioFilterKind.machineLearning =>
          p.category == StudioCategory.machineLearning,
        StudioFilterKind.cybersecurity =>
          p.category == StudioCategory.cybersecurity,
        StudioFilterKind.signalProcessing =>
          p.category == StudioCategory.signalProcessing,
        StudioFilterKind.arabicIslamic =>
          p.category == StudioCategory.arabicIslamic,
        StudioFilterKind.earthClimate =>
          p.category == StudioCategory.earthClimate,
        StudioFilterKind.musicVisuals =>
          p.category == StudioCategory.musicVisuals,
        StudioFilterKind.roboticsControl =>
          p.category == StudioCategory.roboticsControl,
        StudioFilterKind.networkingWeb =>
          p.category == StudioCategory.networkingWeb,
        StudioFilterKind.math3d => p.category == StudioCategory.math3d,
        StudioFilterKind.algorithms => p.category == StudioCategory.algorithms,
        StudioFilterKind.language => p.category == StudioCategory.language,
        StudioFilterKind.tools => p.category == StudioCategory.tools,
      };
}

StudioFilterKind filterForCategory(StudioCategory c) => switch (c) {
      StudioCategory.pen => StudioFilterKind.pen,
      StudioCategory.apps => StudioFilterKind.apps,
      StudioCategory.games => StudioFilterKind.games,
      StudioCategory.simulations => StudioFilterKind.simulations,
      StudioCategory.engineering => StudioFilterKind.engineering,
      StudioCategory.finance => StudioFilterKind.finance,
      StudioCategory.benchmarks => StudioFilterKind.benchmarks,
      StudioCategory.physics => StudioFilterKind.physics,
      StudioCategory.chemistry => StudioFilterKind.chemistry,
      StudioCategory.mathematics => StudioFilterKind.mathematics,
      StudioCategory.waves => StudioFilterKind.waves,
      StudioCategory.geometry => StudioFilterKind.geometry,
      StudioCategory.astronomy => StudioFilterKind.astronomy,
      StudioCategory.biology => StudioFilterKind.biology,
      StudioCategory.machineLearning => StudioFilterKind.machineLearning,
      StudioCategory.cybersecurity => StudioFilterKind.cybersecurity,
      StudioCategory.signalProcessing => StudioFilterKind.signalProcessing,
      StudioCategory.arabicIslamic => StudioFilterKind.arabicIslamic,
      StudioCategory.earthClimate => StudioFilterKind.earthClimate,
      StudioCategory.musicVisuals => StudioFilterKind.musicVisuals,
      StudioCategory.roboticsControl => StudioFilterKind.roboticsControl,
      StudioCategory.networkingWeb => StudioFilterKind.networkingWeb,
      StudioCategory.math3d => StudioFilterKind.math3d,
      StudioCategory.algorithms => StudioFilterKind.algorithms,
      StudioCategory.language => StudioFilterKind.language,
      StudioCategory.tools => StudioFilterKind.tools,
    };

List<StudioPreset> filterStudioPresets(StudioFilterKind filter) => [
      for (final p in studioPresets)
        if (filter.matches(p)) p,
    ];

enum _OpenedFilterMode {
  all,
  unopenedOnly,
  openedOnly,
}

/// Clean, uncluttered top Explorer Bar replacing the crowded horizontal strip:
/// - 1-tap Tree Explorer launcher (`btn_preset_gallery`) with live opened count
/// - 1-tap Full Workspaces launcher (`btn_open_workspaces_tree`)
/// - Current active item breadcrumb (preset or multi-folder Workspace)
class QudsPresetQuickBar extends StatelessWidget {
  const QudsPresetQuickBar({
    super.key,
    required this.activeFilter,
    required this.activePreset,
    required this.workspaceMode,
    required this.activeWorkspaceName,
    required this.isArabic,
    required this.isDark,
    required this.onOpenGallery,
    required this.onOpenWorkspaces,
    this.onOpenGamesHub,
    this.onOpenCalcPro,
    this.openedPresetIds = const <String>{},
    this.openedWorkspaceIds = const <String>{},
  });

  final StudioFilterKind activeFilter;
  final StudioPreset activePreset;
  final bool workspaceMode;
  final String activeWorkspaceName;
  final bool isArabic;
  final bool isDark;
  final VoidCallback onOpenGallery;
  final VoidCallback onOpenWorkspaces;
  final VoidCallback? onOpenGamesHub;
  final VoidCallback? onOpenCalcPro;
  final Set<String> openedPresetIds;
  final Set<String> openedWorkspaceIds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = isDark ? const Color(0xFF0B1120) : const Color(0xFFF1F5F9);
    final totalItems = studioPresets.length + studioProjectTemplates.length;
    final openedTotal = openedPresetIds.length + openedWorkspaceIds.length;
    final gamesCount = studioGameTemplates.length;

    final activeTitle = workspaceMode
        ? activeWorkspaceName
        : (isArabic ? activePreset.titleAr : activePreset.titleEn);
    final activeCategoryLabel = workspaceMode
        ? (isArabic ? '📦 مشروع متكامل' : '📦 Workspace')
        : activePreset.category.shortLabel(isArabic);
    final activeColor = workspaceMode
        ? const Color(0xFF10B981)
        : _categoryColor(activePreset.category);

    final treeLabel = isArabic
        ? 'الأمثلة ($openedTotal/$totalItems)'
        : 'Examples ($openedTotal/$totalItems)';

    Widget buildActionButtons() {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Hierarchical Examples & Projects Tree Explorer Launcher
          FilledButton.tonalIcon(
            key: const Key('btn_preset_gallery'),
            onPressed: onOpenGallery,
            icon: const Icon(Icons.account_tree_rounded,
                size: 14, color: Color(0xFF38BDF8)),
            label: Text(
              treeLabel,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor:
                  const Color(0xFF2563EB).withValues(alpha: 0.16),
              foregroundColor:
                  isDark ? Colors.white : const Color(0xFF0F172A),
              visualDensity: VisualDensity.compact,
              padding:
                  const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              side: BorderSide(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.5),
              ),
            ),
          ),
          const SizedBox(width: 6),

          // 2. Direct 1-tap Full Multi-Folder Workspaces Launcher
          OutlinedButton.icon(
            key: const Key('btn_open_workspaces_tree'),
            onPressed: onOpenWorkspaces,
            icon: const Icon(Icons.workspaces_rounded,
                size: 14, color: Color(0xFF10B981)),
            label: Text(
              isArabic
                  ? 'المشاريع (${studioProjectTemplates.length})'
                  : 'Projects (${studioProjectTemplates.length})',
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              side: BorderSide(
                color: const Color(0xFF10B981).withValues(alpha: 0.45),
              ),
            ),
          ),

          // 3. Dedicated Categorized Games Hub (50 Games)
          if (onOpenGamesHub != null) ...[
            const SizedBox(width: 6),
            FilledButton.tonalIcon(
              key: const Key('btn_open_games_hub'),
              onPressed: onOpenGamesHub,
              icon: const Icon(Icons.sports_esports_rounded,
                  size: 14, color: Color(0xFFEC4899)),
              label: Text(
                isArabic ? 'الألعاب ($gamesCount)' : 'Games ($gamesCount)',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor:
                    const Color(0xFFEC4899).withValues(alpha: 0.14),
                foregroundColor:
                    isDark ? Colors.white : const Color(0xFF0F172A),
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                side: BorderSide(
                  color: const Color(0xFFEC4899).withValues(alpha: 0.48),
                ),
              ),
            ),
          ],

          // 4. Direct 1-tap Animated Standard + Scientific Calculator
          if (onOpenCalcPro != null) ...[
            const SizedBox(width: 6),
            OutlinedButton.icon(
              key: const Key('btn_open_calc_pro'),
              onPressed: onOpenCalcPro,
              icon: const Icon(Icons.calculate_rounded,
                  size: 14, color: Color(0xFFF59E0B)),
              label: Text(
                isArabic ? 'الحاسبة' : 'Calc Pro',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                side: BorderSide(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.48),
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Container(
      key: const Key('preset_quick_bar'),
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: surface,
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.2),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 760;
          if (narrow) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: buildActionButtons(),
            );
          }
          return Row(
            children: [
              buildActionButtons(),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: onOpenGallery,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: activeColor.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            activeCategoryLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: activeColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            activeTitle,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(Icons.unfold_more_rounded,
                            size: 15, color: theme.hintColor),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Result returned when picking an item from the Examples & Workspaces Tree.
class QudsGallerySelection {
  const QudsGallerySelection.preset({
    required StudioPreset this.preset,
    required this.filter,
    this.launchFullscreen = false,
  }) : workspaceTemplate = null;

  const QudsGallerySelection.workspace({
    required StudioProjectTemplate this.workspaceTemplate,
    this.launchFullscreen = false,
  })  : preset = null,
        filter = StudioFilterKind.all;

  final StudioPreset? preset;
  final StudioProjectTemplate? workspaceTemplate;
  final StudioFilterKind filter;
  final bool launchFullscreen;
}

/// Opens the Hierarchical Collapsible Tree Explorer for all 1,000+ Quds presets
/// (grouped by Domain -> Category -> Example) AND all full multi-folder
/// Workspace projects organized into 5 clean domain sections (Websites,
/// Scientific Labs, Pro Apps, 50-Game Hub by Genre, Medical & Engineering).
Future<QudsGallerySelection?> showQudsPresetGalleryDialog(
  BuildContext context, {
  required String activePresetId,
  required bool workspaceMode,
  required String activeWorkspaceId,
  required StudioFilterKind initialFilter,
  required bool isArabic,
  required bool isDark,
  bool expandWorkspaces = false,
  Set<String> openedPresetIds = const <String>{},
  Set<String> openedWorkspaceIds = const <String>{},
  Future<void> Function()? onResetOpenedHistory,
  VoidCallback? onOpenGamesHub,
  VoidCallback? onOpenCalcPro,
}) {
  return showDialog<QudsGallerySelection>(
    context: context,
    builder: (_) => _QudsExamplesTreeDialog(
      activePresetId: activePresetId,
      workspaceMode: workspaceMode,
      activeWorkspaceId: activeWorkspaceId,
      isArabic: isArabic,
      isDark: isDark,
      expandWorkspaces: expandWorkspaces,
      openedPresetIds: openedPresetIds,
      openedWorkspaceIds: openedWorkspaceIds,
      onResetOpenedHistory: onResetOpenedHistory,
      onOpenGamesHub: onOpenGamesHub,
      onOpenCalcPro: onOpenCalcPro,
    ),
  );
}

class _QudsExamplesTreeDialog extends StatefulWidget {
  const _QudsExamplesTreeDialog({
    required this.activePresetId,
    required this.workspaceMode,
    required this.activeWorkspaceId,
    required this.isArabic,
    required this.isDark,
    required this.expandWorkspaces,
    required this.openedPresetIds,
    required this.openedWorkspaceIds,
    this.onResetOpenedHistory,
    this.onOpenGamesHub,
    this.onOpenCalcPro,
  });

  final String activePresetId;
  final bool workspaceMode;
  final String activeWorkspaceId;
  final bool isArabic;
  final bool isDark;
  final bool expandWorkspaces;
  final Set<String> openedPresetIds;
  final Set<String> openedWorkspaceIds;
  final Future<void> Function()? onResetOpenedHistory;
  final VoidCallback? onOpenGamesHub;
  final VoidCallback? onOpenCalcPro;

  @override
  State<_QudsExamplesTreeDialog> createState() =>
      _QudsExamplesTreeDialogState();
}

class _QudsExamplesTreeDialogState extends State<_QudsExamplesTreeDialog> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // All nodes start COLLAPSED cleanly by default (unless Workspaces shortcut was tapped)
  late bool _workspacesExpanded;
  final Set<WorkspaceSection> _expandedWorkspaceSections = {
    WorkspaceSection.webSites,
    WorkspaceSection.scientificLabs,
    WorkspaceSection.proAppsTools,
  };
  final Set<GameGenre> _expandedGameGenres = {};
  final Set<StudioDomain> _expandedDomains = {};
  final Set<StudioCategory> _expandedCategories = {};
  bool _motionOnly = false;
  _OpenedFilterMode _openedFilter = _OpenedFilterMode.all;
  String _query = '';
  late Set<String> _openedPresets;
  late Set<String> _openedWorkspaces;

  StudioPreset? get _activePreset {
    if (widget.workspaceMode) return null;
    for (final p in studioPresets) {
      if (p.id == widget.activePresetId) return p;
    }
    return null;
  }

  StudioProjectTemplate? get _activeWorkspace {
    if (!widget.workspaceMode) return null;
    for (final t in studioProjectTemplates) {
      if (t.id == widget.activeWorkspaceId) return t;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _workspacesExpanded = widget.expandWorkspaces;
    _openedPresets = Set<String>.from(widget.openedPresetIds);
    _openedWorkspaces = Set<String>.from(widget.openedWorkspaceIds);
    final activeWs = _activeWorkspace;
    if (activeWs != null) {
      final sec = resolveWorkspaceSection(activeWs);
      _expandedWorkspaceSections.add(sec);
      if (sec == WorkspaceSection.gamesHub) {
        _expandedGameGenres.add(resolveGameGenre(activeWs));
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool _isPresetOpened(String id) =>
      _openedPresets.contains(id) ||
      (!widget.workspaceMode && widget.activePresetId == id);

  bool _isWorkspaceOpened(String id) =>
      _openedWorkspaces.contains(id) ||
      (widget.workspaceMode && widget.activeWorkspaceId == id);

  bool _matchesOpenedFilter(bool isOpened) => switch (_openedFilter) {
        _OpenedFilterMode.all => true,
        _OpenedFilterMode.unopenedOnly => !isOpened,
        _OpenedFilterMode.openedOnly => isOpened,
      };

  void _collapseAll() {
    setState(() {
      _workspacesExpanded = false;
      _expandedWorkspaceSections.clear();
      _expandedGameGenres.clear();
      _expandedDomains.clear();
      _expandedCategories.clear();
    });
  }

  void _revealActiveInTree() {
    setState(() {
      _query = '';
      _searchController.clear();
      _motionOnly = false;
      _openedFilter = _OpenedFilterMode.all;
      _workspacesExpanded = false;
      _expandedWorkspaceSections.clear();
      _expandedGameGenres.clear();
      _expandedDomains.clear();
      _expandedCategories.clear();
      if (widget.workspaceMode) {
        _workspacesExpanded = true;
        final activeWs = _activeWorkspace;
        if (activeWs != null) {
          final sec = resolveWorkspaceSection(activeWs);
          _expandedWorkspaceSections.add(sec);
          if (sec == WorkspaceSection.gamesHub) {
            _expandedGameGenres.add(resolveGameGenre(activeWs));
          }
        }
      } else {
        final active = _activePreset;
        if (active != null) {
          _expandedDomains.add(active.category.domain);
          _expandedCategories.add(active.category);
        }
      }
    });
  }

  Future<void> _resetOpenedHistory() async {
    if (widget.onResetOpenedHistory != null) {
      await widget.onResetOpenedHistory!();
    }
    if (!mounted) return;
    setState(() {
      _openedPresets.clear();
      _openedWorkspaces.clear();
      if (!widget.workspaceMode && widget.activePresetId.isNotEmpty) {
        _openedPresets.add(widget.activePresetId);
      } else if (widget.workspaceMode && widget.activeWorkspaceId.isNotEmpty) {
        _openedWorkspaces.add(widget.activeWorkspaceId);
      }
    });
  }

  List<StudioPreset> _presetsInCategory(StudioCategory cat) => [
        for (final p in studioPresets)
          if (p.category == cat &&
              (!_motionOnly || p.isAnimated) &&
              _matchesOpenedFilter(_isPresetOpened(p.id)))
            p,
      ];

  List<StudioProjectTemplate> _filteredWorkspaces() => [
        for (final tpl in studioProjectTemplates)
          if (_matchesOpenedFilter(_isWorkspaceOpened(tpl.id))) tpl,
      ];

  @override
  Widget build(BuildContext context) {
    final dialogTheme = ThemeData(
      useMaterial3: true,
      brightness: widget.isDark ? Brightness.dark : Brightness.light,
      fontFamily: 'IBMPlexSansArabic',
      colorSchemeSeed: const Color(0xFF2563EB),
    );
    final bg = widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final panelBg =
        widget.isDark ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC);
    final fg =
        widget.isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
    final sub =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final chipBg =
        widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final q = _query.trim().toLowerCase();
    final isSearching = q.isNotEmpty;

    final activePreset = _activePreset;
    final activeWs = _activeWorkspace;
    final activeDomain = activePreset?.category.domain;
    final activeCategory = activePreset?.category;

    final totalCount = studioPresets.length + studioProjectTemplates.length;
    final openedPresetCount =
        studioPresets.where((p) => _isPresetOpened(p.id)).length;
    final openedWorkspaceCount =
        studioProjectTemplates.where((t) => _isWorkspaceOpened(t.id)).length;
    final openedTotal = openedPresetCount + openedWorkspaceCount;
    final unopenedTotal = totalCount - openedTotal;
    final progressRatio =
        totalCount == 0 ? 0.0 : (openedTotal / totalCount).clamp(0.0, 1.0);
    final progressPct = (progressRatio * 100).toStringAsFixed(1);

    final matchingWorkspaces = isSearching
        ? studioProjectTemplates.where((t) {
            if (!_matchesOpenedFilter(_isWorkspaceOpened(t.id))) return false;
            final hay =
                '${t.id} ${t.nameAr} ${t.nameEn} ${t.subtitleAr} ${t.subtitleEn}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList()
        : const <StudioProjectTemplate>[];

    final matchingPresets = isSearching
        ? studioPresets.where((p) {
            if (_motionOnly && !p.isAnimated) return false;
            if (!_matchesOpenedFilter(_isPresetOpened(p.id))) return false;
            final hay =
                '${p.id} ${p.titleAr} ${p.titleEn} ${p.subtitleAr} ${p.fileName} ${p.category.label(true)} ${p.category.label(false)}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList()
        : const <StudioPreset>[];

    final filteredWorkspaces = _filteredWorkspaces();

    return Theme(
      data: dialogTheme,
      child: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Dialog(
          key: const Key('quds_examples_tree_dialog'),
          backgroundColor: bg,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880, maxHeight: 760),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF10B981)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.account_tree_rounded,
                            size: 18, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isArabic
                                  ? 'مستعرض شجرة الأمثلة والمشاريع ($totalCount)'
                                  : 'Quds Examples & Workspaces Tree ($totalCount)',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: fg,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              widget.isArabic
                                  ? '${studioProjectTemplates.length} مشروعاً كاملاً · ${studioPresets.length} مثالاً في ${StudioCategory.values.length} تصنيفاً — كل الفروع مطوية افتراضياً'
                                  : '${studioProjectTemplates.length} full Workspaces · ${studioPresets.length} presets across ${StudioCategory.values.length} categories',
                              style: TextStyle(fontSize: 11, color: sub),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, color: sub),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 1b. Exploration Progress Strip (Opened vs. Unopened)
                  Container(
                    key: const Key('gallery_opened_progress_bar'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: panelBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: dialogTheme.dividerColor.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                size: 14, color: Color(0xFF10B981)),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                widget.isArabic
                                    ? 'تقدم الاستكشاف: تم فتح $openedTotal من $totalCount ($progressPct%) · لم يُفتح بعد: $unopenedTotal'
                                    : 'Explored: $openedTotal / $totalCount ($progressPct%) · Unopened: $unopenedTotal',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (openedTotal > 1)
                              InkWell(
                                key: const Key('btn_reset_opened_history'),
                                borderRadius: BorderRadius.circular(6),
                                onTap: _resetOpenedHistory,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.restart_alt_rounded,
                                          size: 13, color: sub),
                                      const SizedBox(width: 3),
                                      Text(
                                        widget.isArabic ? 'تصفير' : 'Reset',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: sub,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: progressRatio,
                            minHeight: 5,
                            backgroundColor: widget.isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFE2E8F0),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 2. Search
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('gallery_search_input'),
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          style: TextStyle(fontSize: 12.5, color: fg),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: panelBg,
                            prefixIcon: Icon(Icons.search_rounded,
                                size: 18, color: sub),
                            suffixIcon: _query.isNotEmpty
                                ? IconButton(
                                    icon: Icon(Icons.clear_rounded,
                                        size: 16, color: sub),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                  )
                                : null,
                            hintText: widget.isArabic
                                ? 'ابحث في ${studioPresets.length} مثالاً و${studioProjectTemplates.length} مشروعاً (مثل: قبلة، ذكاء، تشفير، روبوت، فراكتل، ECG)...'
                                : 'Search ${studioPresets.length} presets & ${studioProjectTemplates.length} Workspaces (e.g. ML, crypto, Qibla, Kalman, ECG)...',
                            hintStyle: TextStyle(fontSize: 12, color: sub),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: dialogTheme.dividerColor
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 3. Row A: Active Item + Collapse All + Motion Filter
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        // Active currently-open item indicator + 1-tap Reveal in Tree!
                        ActionChip(
                          key: const Key('btn_reveal_active'),
                          avatar: const Icon(Icons.my_location_rounded,
                              size: 14, color: Color(0xFF38BDF8)),
                          label: Text(
                            widget.isArabic
                                ? 'المفتوح الآن: ${activeWs != null ? activeWs.nameAr : (activePreset?.titleAr ?? '')}'
                                : 'Open: ${activeWs != null ? activeWs.nameEn : (activePreset?.titleEn ?? '')}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                          backgroundColor:
                              const Color(0xFF2563EB).withValues(alpha: 0.24),
                          side: BorderSide(
                            color:
                                const Color(0xFF38BDF8).withValues(alpha: 0.55),
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: _revealActiveInTree,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          key: const Key('btn_collapse_all'),
                          avatar: Icon(Icons.unfold_less_rounded,
                              size: 14, color: fg),
                          label: Text(
                            widget.isArabic ? 'طي الكل' : 'Collapse All',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          backgroundColor: chipBg,
                          side: BorderSide(
                            color:
                                dialogTheme.dividerColor.withValues(alpha: 0.3),
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: _collapseAll,
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          key: const Key('chip_tree_motion_only'),
                          selected: _motionOnly,
                          avatar: const Icon(Icons.bolt_rounded,
                              size: 14, color: Color(0xFFF59E0B)),
                          label: Text(
                            widget.isArabic
                                ? 'الحركة الحية فقط'
                                : 'Motion Only',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          backgroundColor: chipBg,
                          selectedColor:
                              const Color(0xFFF59E0B).withValues(alpha: 0.24),
                          side: BorderSide(
                            color:
                                dialogTheme.dividerColor.withValues(alpha: 0.3),
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setState(() => _motionOnly = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  // 3b. Row B: Dedicated Opened / Unopened Filter Chips (always visible)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          key: const Key('chip_filter_all'),
                          selected: _openedFilter == _OpenedFilterMode.all,
                          label: Text(
                            widget.isArabic
                                ? 'الكل ($totalCount)'
                                : 'All ($totalCount)',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          backgroundColor: chipBg,
                          selectedColor:
                              const Color(0xFF2563EB).withValues(alpha: 0.25),
                          side: BorderSide(
                            color:
                                dialogTheme.dividerColor.withValues(alpha: 0.3),
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(
                            () => _openedFilter = _OpenedFilterMode.all,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          key: const Key('chip_filter_unopened'),
                          selected:
                              _openedFilter == _OpenedFilterMode.unopenedOnly,
                          avatar: const Icon(Icons.fiber_new_rounded,
                              size: 15, color: Color(0xFFF59E0B)),
                          label: Text(
                            widget.isArabic
                                ? 'لم يُفتح بعد ($unopenedTotal)'
                                : 'Unopened ($unopenedTotal)',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          backgroundColor: chipBg,
                          selectedColor:
                              const Color(0xFFF59E0B).withValues(alpha: 0.24),
                          side: BorderSide(
                            color:
                                dialogTheme.dividerColor.withValues(alpha: 0.3),
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(
                            () =>
                                _openedFilter = _OpenedFilterMode.unopenedOnly,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          key: const Key('chip_filter_opened'),
                          selected:
                              _openedFilter == _OpenedFilterMode.openedOnly,
                          avatar: const Icon(Icons.check_circle_rounded,
                              size: 14, color: Color(0xFF10B981)),
                          label: Text(
                            widget.isArabic
                                ? 'تم فتحه ($openedTotal)'
                                : 'Opened ($openedTotal)',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          backgroundColor: chipBg,
                          selectedColor:
                              const Color(0xFF10B981).withValues(alpha: 0.24),
                          side: BorderSide(
                            color:
                                dialogTheme.dividerColor.withValues(alpha: 0.3),
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(
                            () => _openedFilter = _OpenedFilterMode.openedOnly,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 4. Main Tree Body (or Instant Search Results)
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: panelBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              dialogTheme.dividerColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: isSearching
                          ? _buildSearchResults(
                              dialogTheme, matchingWorkspaces, matchingPresets)
                          : ListView(
                              key: const Key('examples_tree_list'),
                              controller: _scrollController,
                              padding: const EdgeInsets.all(8),
                              children: [
                                // Root Node 0: Full Multi-Folder Workspaces (with assets/)
                                if (filteredWorkspaces.isNotEmpty) ...[
                                  _buildWorkspacesRootNode(
                                    dialogTheme,
                                    filteredWorkspaces,
                                    openedCount: openedWorkspaceCount,
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                // Root Nodes 1..6: Super-Domains -> Categories -> Examples
                                for (final domain in StudioDomain.values) ...[
                                  _buildDomainTreeNode(
                                    dialogTheme,
                                    domain,
                                    containsActive: !widget.workspaceMode &&
                                        activeDomain == domain,
                                    activeCategory: activeCategory,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const List<WorkspaceSection> _workspaceSectionOrder = [
    WorkspaceSection.webSites,
    WorkspaceSection.scientificLabs,
    WorkspaceSection.proAppsTools,
    WorkspaceSection.gamesHub,
    WorkspaceSection.medicalEngineering,
  ];

  Widget _buildWorkspacesRootNode(
    ThemeData theme,
    List<StudioProjectTemplate> items, {
    required int openedCount,
  }) {
    final containsActive = widget.workspaceMode;
    const accent = Color(0xFF10B981);
    final total = studioProjectTemplates.length;

    return Container(
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: containsActive
              ? accent
              : accent.withValues(alpha: _workspacesExpanded ? 0.5 : 0.25),
          width: containsActive ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('tree_node_workspaces'),
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                setState(() => _workspacesExpanded = !_workspacesExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    _workspacesExpanded
                        ? Icons.expand_more_rounded
                        : (widget.isArabic
                            ? Icons.chevron_left_rounded
                            : Icons.chevron_right_rounded),
                    size: 20,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(Icons.workspaces_rounded,
                        size: 16, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isArabic
                              ? '📦 المشاريع المتكاملة والمصنّفة (Workspaces)'
                              : '📦 Categorized Full Multi-Folder Projects',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          widget.isArabic
                              ? 'مواقع الويب • المختبرات العلمية • الحاسبة والتطبيقات • مركز الألعاب (50) • الطب والهندسة'
                              : 'Websites • Scientific Labs • Calc Pro & Apps • Games Hub (50) • Medical & Engineering',
                          style:
                              TextStyle(fontSize: 10.5, color: theme.hintColor),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (containsActive) _buildActiveDotBadge(accent),
                  const SizedBox(width: 6),
                  _buildProgressPill(
                    opened: openedCount,
                    shown: items.length,
                    total: total,
                    accent: accent,
                  ),
                ],
              ),
            ),
          ),
          if (_workspacesExpanded) ...[
            Divider(
                height: 1, color: theme.dividerColor.withValues(alpha: 0.2)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Quick-Launch Hub Shortcuts inside Workspaces root
                  if (widget.onOpenGamesHub != null ||
                      widget.onOpenCalcPro != null) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (widget.onOpenGamesHub != null)
                          FilledButton.tonalIcon(
                            key: const Key('tree_btn_open_games_hub'),
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenGamesHub!();
                            },
                            icon: const Icon(Icons.sports_esports_rounded,
                                size: 15, color: Color(0xFFEC4899)),
                            label: Text(
                              widget.isArabic
                                  ? '🎮 افتح مركز الألعاب الكامل (${studioGameTemplates.length} لعبة)'
                                  : '🎮 Open Full Games Hub (${studioGameTemplates.length} Games)',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEC4899)
                                  .withValues(alpha: 0.14),
                              foregroundColor: widget.isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              visualDensity: VisualDensity.compact,
                              side: BorderSide(
                                color: const Color(0xFFEC4899)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        if (widget.onOpenCalcPro != null)
                          OutlinedButton.icon(
                            key: const Key('tree_btn_open_calc_pro'),
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenCalcPro!();
                            },
                            icon: const Icon(Icons.calculate_rounded,
                                size: 15, color: Color(0xFFF59E0B)),
                            label: Text(
                              widget.isArabic
                                  ? '🧮 الآلة الحاسبة (قياسي + علمي)'
                                  : '🧮 Quds Calc Pro (Std + Sci)',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              side: BorderSide(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.48),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final section in _workspaceSectionOrder)
                    _buildWorkspaceSectionNode(
                      theme,
                      section,
                      [
                        for (final tpl in items)
                          if (resolveWorkspaceSection(tpl) == section) tpl,
                      ],
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkspaceSectionNode(
    ThemeData theme,
    WorkspaceSection section,
    List<StudioProjectTemplate> sectionItems,
  ) {
    if (sectionItems.isEmpty) return const SizedBox.shrink();
    final expanded = _expandedWorkspaceSections.contains(section);
    final secColor = section.color;
    final openedInSec =
        sectionItems.where((t) => _isWorkspaceOpened(t.id)).length;
    final activeInSec = widget.workspaceMode &&
        sectionItems.any((t) => t.id == widget.activeWorkspaceId);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark
              ? const Color(0xFF131D33)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: activeInSec
                ? secColor
                : secColor.withValues(alpha: expanded ? 0.45 : 0.22),
            width: activeInSec ? 1.3 : 0.9,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('tree_ws_section_${section.name}'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => setState(() {
                if (expanded) {
                  _expandedWorkspaceSections.remove(section);
                } else {
                  _expandedWorkspaceSections.add(section);
                }
              }),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                child: Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.expand_more_rounded
                          : (widget.isArabic
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded),
                      size: 18,
                      color: secColor,
                    ),
                    const SizedBox(width: 5),
                    Icon(section.icon, size: 15, color: secColor),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        section.title(widget.isArabic),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (activeInSec) _buildActiveDotBadge(secColor),
                    const SizedBox(width: 4),
                    _buildProgressPill(
                      opened: openedInSec,
                      shown: sectionItems.length,
                      total: sectionItems.length,
                      accent: secColor,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(
                  height: 1, color: theme.dividerColor.withValues(alpha: 0.16)),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: section == WorkspaceSection.gamesHub
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final genre in GameGenre.values)
                            _buildGameGenreNode(
                              theme,
                              genre,
                              [
                                for (final g in sectionItems)
                                  if (resolveGameGenre(g) == genre) g,
                              ],
                            ),
                        ],
                      )
                    : Column(
                        children: [
                          for (final tpl in sectionItems)
                            _buildWorkspaceLeafRow(theme, tpl),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGameGenreNode(
    ThemeData theme,
    GameGenre genre,
    List<StudioProjectTemplate> games,
  ) {
    if (games.isEmpty) return const SizedBox.shrink();
    final expanded = _expandedGameGenres.contains(genre);
    final gColor = genre.color;
    final openedCount = games.where((t) => _isWorkspaceOpened(t.id)).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark
              ? const Color(0xFF0F172A)
              : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: gColor.withValues(alpha: expanded ? 0.45 : 0.2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('tree_game_genre_${genre.name}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                if (expanded) {
                  _expandedGameGenres.remove(genre);
                } else {
                  _expandedGameGenres.add(genre);
                }
              }),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.expand_more_rounded
                          : (widget.isArabic
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded),
                      size: 16,
                      color: gColor,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        genre.label(widget.isArabic),
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    _buildProgressPill(
                      opened: openedCount,
                      shown: games.length,
                      total: games.length,
                      accent: gColor,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(
                  height: 1, color: theme.dividerColor.withValues(alpha: 0.14)),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 5, 6, 4),
                child: Column(
                  children: [
                    for (final tpl in games) _buildWorkspaceLeafRow(theme, tpl),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceLeafRow(ThemeData theme, StudioProjectTemplate tpl) {
    final selected = widget.workspaceMode && widget.activeWorkspaceId == tpl.id;
    final opened = _isWorkspaceOpened(tpl.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: InkWell(
        key: Key('tree_workspace_${tpl.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context)
            .pop(QudsGallerySelection.workspace(workspaceTemplate: tpl)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? tpl.accentColor.withValues(alpha: 0.16)
                : (opened
                    ? const Color(0xFF10B981).withValues(
                        alpha: widget.isDark ? 0.08 : 0.06,
                      )
                    : (widget.isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.45)
                        : const Color(0xFFF1F5F9))),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? tpl.accentColor
                  : (opened
                      ? const Color(0xFF10B981).withValues(alpha: 0.38)
                      : theme.dividerColor.withValues(alpha: 0.2)),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              _buildStatusIndicator(
                selected: selected,
                opened: opened,
                fallbackIcon: tpl.icon,
                accent: tpl.accentColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isArabic ? tpl.nameAr : tpl.nameEn,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? tpl.accentColor : null,
                      ),
                    ),
                    Text(
                      widget.isArabic ? tpl.subtitleAr : tpl.subtitleEn,
                      style: TextStyle(fontSize: 10.5, color: theme.hintColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (!selected)
                _buildOpenedStatusPill(
                  opened: opened,
                  itemKeyPrefix: 'workspace_status',
                  id: tpl.id,
                ),
              if (!selected) const SizedBox(width: 4),
              InkWell(
                key: Key('tree_workspace_fullscreen_${tpl.id}'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => Navigator.of(context).pop(
                  QudsGallerySelection.workspace(
                    workspaceTemplate: tpl,
                    launchFullscreen: true,
                  ),
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.open_in_full_rounded,
                        size: 11,
                        color: Color(0xFF818CF8),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        widget.isArabic ? 'تطبيق' : 'App',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF818CF8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (selected)
                _buildSelectedLeafBadge(tpl.accentColor)
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: tpl.accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    widget.isArabic ? 'فتح' : 'Open',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: tpl.accentColor,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDomainTreeNode(
    ThemeData theme,
    StudioDomain domain, {
    required bool containsActive,
    required StudioCategory? activeCategory,
  }) {
    final domainShown = domain.categories
        .fold<int>(0, (sum, cat) => sum + _presetsInCategory(cat).length);
    if (domainShown == 0) return const SizedBox.shrink();

    final domainAll = studioPresets
        .where((p) =>
            p.category.domain == domain && (!_motionOnly || p.isAnimated))
        .toList();
    final domainOpened = domainAll.where((p) => _isPresetOpened(p.id)).length;

    final expanded = _expandedDomains.contains(domain);
    final accent = _domainAccent(domain);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: containsActive
                ? const Color(0xFF38BDF8)
                : theme.dividerColor.withValues(alpha: 0.25),
            width: containsActive ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('tree_domain_${domain.name}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() {
                if (expanded) {
                  _expandedDomains.remove(domain);
                } else {
                  _expandedDomains.add(domain);
                }
              }),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.expand_more_rounded
                          : (widget.isArabic
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded),
                      size: 20,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        domain.label(widget.isArabic),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (containsActive)
                      _buildActiveDotBadge(const Color(0xFF38BDF8)),
                    const SizedBox(width: 6),
                    _buildProgressPill(
                      opened: domainOpened,
                      shown: domainShown,
                      total: domainAll.length,
                      accent: accent,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(
                  height: 1, color: theme.dividerColor.withValues(alpha: 0.18)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: Column(
                  children: [
                    for (final cat in domain.categories)
                      _buildCategoryTreeNode(
                        theme,
                        cat,
                        containsActive:
                            !widget.workspaceMode && activeCategory == cat,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryTreeNode(
    ThemeData theme,
    StudioCategory cat, {
    required bool containsActive,
  }) {
    final items = _presetsInCategory(cat);
    if (items.isEmpty) return const SizedBox.shrink();

    final catAll = studioPresets
        .where((p) => p.category == cat && (!_motionOnly || p.isAnimated))
        .toList();
    final catOpened = catAll.where((p) => _isPresetOpened(p.id)).length;

    final expanded = _expandedCategories.contains(cat);
    final accent = _categoryColor(cat);

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark
              ? const Color(0xFF1E293B).withValues(alpha: 0.4)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: containsActive
                ? accent
                : theme.dividerColor.withValues(alpha: 0.2),
            width: containsActive ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('folder_card_${cat.name}'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => setState(() {
                if (expanded) {
                  _expandedCategories.remove(cat);
                } else {
                  _expandedCategories.add(cat);
                }
              }),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.expand_more_rounded
                          : (widget.isArabic
                              ? Icons.chevron_left_rounded
                              : Icons.chevron_right_rounded),
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: 5),
                    Icon(_categoryIcon(cat), size: 16, color: accent),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cat.label(widget.isArabic),
                            style: const TextStyle(
                                fontSize: 12.2, fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            cat.description(widget.isArabic),
                            style:
                                TextStyle(fontSize: 10, color: theme.hintColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (containsActive) _buildActiveDotBadge(accent),
                    const SizedBox(width: 5),
                    _buildProgressPill(
                      opened: catOpened,
                      shown: items.length,
                      total: catAll.length,
                      accent: accent,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(
                  height: 1, color: theme.dividerColor.withValues(alpha: 0.16)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 5, 10, 6),
                child: Column(
                  children: [
                    for (final preset in items)
                      _buildPresetLeafRow(theme, preset),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPresetLeafRow(ThemeData theme, StudioPreset p) {
    final selected = !widget.workspaceMode && p.id == widget.activePresetId;
    final opened = _isPresetOpened(p.id);
    final accent = _categoryColor(p.category);
    final lineCount = '\n'.allMatches(p.code).length + 1;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        key: Key('gallery_item_${p.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context).pop(
          QudsGallerySelection.preset(
            preset: p,
            filter: filterForCategory(p.category),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF2563EB).withValues(alpha: 0.18)
                : (opened
                    ? const Color(0xFF10B981).withValues(
                        alpha: widget.isDark ? 0.08 : 0.06,
                      )
                    : (widget.isDark
                        ? const Color(0xFF0F172A).withValues(alpha: 0.78)
                        : Colors.white)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? const Color(0xFF38BDF8)
                  : (opened
                      ? const Color(0xFF10B981).withValues(alpha: 0.36)
                      : theme.dividerColor.withValues(alpha: 0.18)),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              _buildStatusIndicator(
                selected: selected,
                opened: opened,
                fallbackIcon: p.isAnimated
                    ? Icons.bolt_rounded
                    : _categoryIcon(p.category),
                accent: p.isAnimated ? const Color(0xFFF59E0B) : accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isArabic ? p.titleAr : p.titleEn,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w800
                            : (opened ? FontWeight.w600 : FontWeight.w700),
                        color: selected
                            ? const Color(0xFF38BDF8)
                            : (opened
                                ? (widget.isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF334155))
                                : null),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      p.subtitleAr,
                      style: TextStyle(fontSize: 10.2, color: theme.hintColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (selected)
                _buildSelectedLeafBadge(const Color(0xFF38BDF8))
              else ...[
                _buildOpenedStatusPill(
                  opened: opened,
                  itemKeyPrefix: 'preset_status',
                  id: p.id,
                ),
                const SizedBox(width: 5),
                Text(
                  widget.isArabic ? '$lineCount س' : '${lineCount}L',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 9.5,
                    color: theme.hintColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator({
    required bool selected,
    required bool opened,
    required IconData fallbackIcon,
    required Color accent,
  }) {
    if (selected) {
      return const Icon(
        Icons.play_circle_filled_rounded,
        size: 16,
        color: Color(0xFF38BDF8),
      );
    }
    if (opened) {
      return const Icon(
        Icons.check_circle_rounded,
        size: 16,
        color: Color(0xFF10B981),
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(fallbackIcon, size: 15, color: accent),
        Positioned(
          top: -2,
          right: -2,
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Color(0xFFF59E0B),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOpenedStatusPill({
    required bool opened,
    required String itemKeyPrefix,
    required String id,
  }) {
    if (opened) {
      return Container(
        key: Key('${itemKeyPrefix}_opened_$id'),
        padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: const Color(0xFF10B981).withValues(alpha: 0.4),
          ),
        ),
        child: Text(
          widget.isArabic ? '✓ فُتح' : '✓ Seen',
          style: const TextStyle(
            fontSize: 9.2,
            fontWeight: FontWeight.w800,
            color: Color(0xFF10B981),
          ),
        ),
      );
    }
    return Container(
      key: Key('${itemKeyPrefix}_unopened_$id'),
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
        ),
      ),
      child: Text(
        widget.isArabic ? 'جديد' : 'New',
        style: const TextStyle(
          fontSize: 9.2,
          fontWeight: FontWeight.w800,
          color: Color(0xFFF59E0B),
        ),
      ),
    );
  }

  Widget _buildSearchResults(
    ThemeData theme,
    List<StudioProjectTemplate> workspaces,
    List<StudioPreset> presets,
  ) {
    if (workspaces.isEmpty && presets.isEmpty) {
      return Center(
        child: Text(
          widget.isArabic
              ? 'لا توجد نتائج مطابقة للبحث «$_query»'
              : 'No matching examples or workspaces for "$_query".',
          style: TextStyle(fontSize: 12.5, color: theme.hintColor),
        ),
      );
    }

    // Build a flat virtualized item list so searching 1,000+ presets stays 60fps
    final entries = <Object>[];
    if (workspaces.isNotEmpty) {
      entries.add(
        widget.isArabic
            ? '📦 مشاريع كاملة (${workspaces.length})'
            : '📦 Workspaces (${workspaces.length})',
      );
      entries.addAll(workspaces);
    }
    if (presets.isNotEmpty) {
      entries.add(
        widget.isArabic
            ? '✨ الأمثلة المطابقة (${presets.length})'
            : '✨ Matching Examples (${presets.length})',
      );
      entries.addAll(presets);
    }

    return ListView.builder(
      key: const Key('gallery_examples_list'),
      padding: const EdgeInsets.all(10),
      itemCount: entries.length,
      itemBuilder: (context, idx) {
        final item = entries[idx];
        if (item is String) {
          final isWsHeader = item.startsWith('📦');
          return Padding(
            padding: EdgeInsets.only(top: idx == 0 ? 0 : 8, bottom: 6),
            child: Text(
              item,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: isWsHeader
                    ? const Color(0xFF10B981)
                    : const Color(0xFF38BDF8),
              ),
            ),
          );
        }
        if (item is StudioProjectTemplate) {
          return _buildWorkspaceLeafRow(theme, item);
        }
        return _buildPresetLeafRow(theme, item as StudioPreset);
      },
    );
  }

  Widget _buildActiveDotBadge(Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            widget.isArabic ? 'مفتوح' : 'open',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedLeafBadge(Color color) {
    return Container(
      key: const Key('tree_active_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        widget.isArabic ? 'مفتوح الآن' : 'Active',
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _buildProgressPill({
    required int opened,
    required int shown,
    required int total,
    required Color accent,
  }) {
    final allDone = total > 0 && opened >= total;
    final pillColor = allDone
        ? const Color(0xFF10B981)
        : (opened > 0 ? const Color(0xFF10B981) : accent);
    final label = _openedFilter == _OpenedFilterMode.all
        ? (opened > 0 ? '✓ $opened/$total' : '$total')
        : '$shown';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: pillColor.withValues(alpha: allDone ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(99),
        border: allDone
            ? Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.6))
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 10.2,
          fontWeight: FontWeight.w800,
          color: pillColor,
        ),
      ),
    );
  }
}

Color _domainAccent(StudioDomain d) => switch (d) {
      StudioDomain.gamesAndSims => const Color(0xFF0EA5E9),
      StudioDomain.sciences => const Color(0xFF10B981),
      StudioDomain.aiAndData => const Color(0xFFEC4899),
      StudioDomain.appliedWorlds => const Color(0xFF06B6D4),
      StudioDomain.mathAndCs => const Color(0xFF8B5CF6),
      StudioDomain.languageAndVm => const Color(0xFFF59E0B),
    };

Color _categoryColor(StudioCategory c) => switch (c) {
      StudioCategory.pen => const Color(0xFF06B6D4),
      StudioCategory.apps => const Color(0xFF10B981),
      StudioCategory.games => const Color(0xFFA855F7),
      StudioCategory.simulations => const Color(0xFF0EA5E9),
      StudioCategory.engineering => const Color(0xFF3B82F6),
      StudioCategory.finance => const Color(0xFF22C55E),
      StudioCategory.physics => const Color(0xFFEF4444),
      StudioCategory.chemistry => const Color(0xFF14B8A6),
      StudioCategory.mathematics => const Color(0xFF6366F1),
      StudioCategory.waves => const Color(0xFF06B6D4),
      StudioCategory.geometry => const Color(0xFFEC4899),
      StudioCategory.astronomy => const Color(0xFFF59E0B),
      StudioCategory.biology => const Color(0xFF10B981),
      StudioCategory.machineLearning => const Color(0xFFEC4899),
      StudioCategory.cybersecurity => const Color(0xFFEF4444),
      StudioCategory.signalProcessing => const Color(0xFF0EA5E9),
      StudioCategory.arabicIslamic => const Color(0xFF10B981),
      StudioCategory.earthClimate => const Color(0xFF22C55E),
      StudioCategory.musicVisuals => const Color(0xFFA855F7),
      StudioCategory.roboticsControl => const Color(0xFF3B82F6),
      StudioCategory.networkingWeb => const Color(0xFF06B6D4),
      StudioCategory.math3d => const Color(0xFF8B5CF6),
      StudioCategory.algorithms => const Color(0xFFEAB308),
      StudioCategory.language => const Color(0xFF34D399),
      StudioCategory.tools => const Color(0xFF64748B),
      StudioCategory.benchmarks => const Color(0xFFF97316),
    };

IconData _categoryIcon(StudioCategory c) => switch (c) {
      StudioCategory.pen => Icons.draw_rounded,
      StudioCategory.apps => Icons.widgets_rounded,
      StudioCategory.games => Icons.sports_esports_rounded,
      StudioCategory.simulations => Icons.location_city_rounded,
      StudioCategory.engineering => Icons.precision_manufacturing_rounded,
      StudioCategory.finance => Icons.trending_up_rounded,
      StudioCategory.physics => Icons.science_rounded,
      StudioCategory.chemistry => Icons.biotech_rounded,
      StudioCategory.mathematics => Icons.functions_rounded,
      StudioCategory.waves => Icons.waves_rounded,
      StudioCategory.geometry => Icons.auto_awesome_rounded,
      StudioCategory.astronomy => Icons.public_rounded,
      StudioCategory.biology => Icons.monitor_heart_rounded,
      StudioCategory.machineLearning => Icons.psychology_rounded,
      StudioCategory.cybersecurity => Icons.shield_rounded,
      StudioCategory.signalProcessing => Icons.graphic_eq_rounded,
      StudioCategory.arabicIslamic => Icons.explore_rounded,
      StudioCategory.earthClimate => Icons.terrain_rounded,
      StudioCategory.musicVisuals => Icons.music_note_rounded,
      StudioCategory.roboticsControl => Icons.smart_toy_rounded,
      StudioCategory.networkingWeb => Icons.hub_rounded,
      StudioCategory.math3d => Icons.view_in_ar_rounded,
      StudioCategory.algorithms => Icons.account_tree_rounded,
      StudioCategory.language => Icons.code_rounded,
      StudioCategory.tools => Icons.build_circle_outlined,
      StudioCategory.benchmarks => Icons.speed_rounded,
    };
