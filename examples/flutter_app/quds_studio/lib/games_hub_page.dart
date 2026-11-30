/// Dedicated Categorized Games Hub (`🎮 مركز الألعاب`) for Quds Studio:
/// Organizes all 50+ high-craft Quds games across 6 clear genres with live
/// search, stage/AI badges, 1-tap Full-Screen Arcade Play (`QudsStandaloneAppPage`),
/// and 1-tap Open Source Code in Quds Studio's Editor.
library;

import 'package:flutter/material.dart';

import 'project_templates.dart';
import 'standalone_app_page.dart';
import 'viz_widgets.dart';

class QudsGamesHubPage extends StatefulWidget {
  const QudsGamesHubPage({
    super.key,
    required this.isArabic,
    required this.isDark,
    required this.onOpenInEditor,
    this.lineStyle = const QudsLineStyleSettings(),
  });

  final bool isArabic;
  final bool isDark;
  final ValueChanged<StudioProjectTemplate> onOpenInEditor;
  final QudsLineStyleSettings lineStyle;

  @override
  State<QudsGamesHubPage> createState() => _QudsGamesHubPageState();
}

class _QudsGamesHubPageState extends State<QudsGamesHubPage> {
  GameGenre? _selectedGenre; // null = All genres
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StudioProjectTemplate> get _allGames => [
        for (final tpl in studioProjectTemplates)
          if (resolveWorkspaceSection(tpl) == WorkspaceSection.gamesHub) tpl,
      ];

  List<StudioProjectTemplate> get _filteredGames {
    final q = _query.trim().toLowerCase();
    return [
      for (final tpl in _allGames)
        if (_selectedGenre == null || resolveGameGenre(tpl) == _selectedGenre)
          if (q.isEmpty ||
              tpl.nameAr.toLowerCase().contains(q) ||
              tpl.nameEn.toLowerCase().contains(q) ||
              tpl.subtitleAr.toLowerCase().contains(q) ||
              tpl.subtitleEn.toLowerCase().contains(q))
            tpl,
    ];
  }

  void _launchFullScreen(StudioProjectTemplate tpl) {
    final ws = tpl.builder();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QudsStandaloneAppPage(
          title: widget.isArabic ? tpl.nameAr : tpl.nameEn,
          isArabic: widget.isArabic,
          isDark: widget.isDark,
          workspace: ws,
          icon: tpl.icon,
          accentColor: tpl.accentColor,
          usesSystemBridge: tpl.usesSystemBridgePolicy,
          usesBenchmarkPolicy: tpl.usesBenchmarkPolicy,
          lineStyle: widget.lineStyle,
          onOpenSourceCode: () => widget.onOpenInEditor(tpl),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF060B16) : const Color(0xFFF1F5F9);
    final card = widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final border = widget.isDark
        ? const Color(0xFF1E293B)
        : const Color(0xFFE2E8F0);
    final all = _allGames;
    final filtered = _filteredGames;

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: card,
          elevation: 0,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEC4899), Color(0xFF8B5CF6)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.sports_esports_rounded,
                    size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('مركز ألعاب قدس (${all.length} لعبة)',
                          'Quds Games Hub (${all.length} Games)'),
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      t('6 تصنيفات · تشغيل مباشر بملء الشاشة · 60 FPS',
                          '6 Genres · Instant Full-Screen Play · 60 FPS'),
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            // Search & Genre Filter Strip
            Container(
              color: card,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Column(
                children: [
                  TextField(
                    key: const Key('games_hub_search'),
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: t('ابحث في ${all.length} لعبة (فضاء، ألغاز، شطرنج، سباق، غولف، بلياردو...)',
                          'Search ${all.length} games (space, puzzle, chess, race, golf, pool...)'),
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _genreChip(
                          null,
                          t('الكل (${all.length})', 'All (${all.length})'),
                          const Color(0xFFEC4899),
                        ),
                        for (final g in GameGenre.values) ...[
                          const SizedBox(width: 7),
                          _genreChip(
                            g,
                            '${g.label(widget.isArabic)} (${all.where((x) => resolveGameGenre(x) == g).length})',
                            g.color,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: border),

            // Responsive Arcade Grid
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        t('لا توجد ألعاب مطابقة للبحث', 'No matching games'),
                        style: const TextStyle(fontSize: 14),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 980
                            ? 3
                            : (constraints.maxWidth >= 600 ? 2 : 1);
                        return GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            mainAxisExtent: 158,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) =>
                              _buildGameCard(filtered[i], card, border),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _genreChip(GameGenre? genre, String label, Color color) {
    final active = _selectedGenre == genre;
    return InkWell(
      key: Key('games_genre_${genre?.name ?? 'all'}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _selectedGenre = genre),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
        decoration: BoxDecoration(
          color: active ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? color : color.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : color,
          ),
        ),
      ),
    );
  }

  Widget _buildGameCard(
    StudioProjectTemplate tpl,
    Color card,
    Color border,
  ) {
    final genre = resolveGameGenre(tpl);
    final accent = tpl.accentColor;

    return Container(
      key: Key('game_card_${tpl.id}'),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.32)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: widget.isDark ? 0.08 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accent, accent.withValues(alpha: 0.55)],
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(tpl.icon, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isArabic ? tpl.nameAr : tpl.nameEn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: genre.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              genre.label(widget.isArabic),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: genre.color,
                              ),
                            ),
                          ),
                          if (tpl.stagesCount > 0) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t('${tpl.stagesCount} مراحل',
                                    '${tpl.stagesCount} Stages'),
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFF59E0B),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(
                widget.isArabic ? tpl.subtitleAr : tpl.subtitleEn,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.3,
                  color: widget.isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF475569),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: Key('game_card_play_${tpl.id}'),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => _launchFullScreen(tpl),
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(
                      t('العب الآن', 'Play Now'),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: Key('game_card_code_${tpl.id}'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: border),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  onPressed: () => widget.onOpenInEditor(tpl),
                  icon: const Icon(Icons.code_rounded, size: 15),
                  label: Text(
                    t('الكود', 'Code'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
