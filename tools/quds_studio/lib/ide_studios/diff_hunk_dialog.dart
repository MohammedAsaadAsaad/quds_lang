/// Interactive Diff Hunk viewer and Single-Hunk Revert dialog.
library;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';

import 'studio_ui_helpers.dart';

class QudsDiffHunkDialog extends StatelessWidget {
  const QudsDiffHunkDialog({
    super.key,
    required this.file,
    required this.hunk,
    required this.isArabic,
    required this.onRevertHunk,
  });

  final String file;
  final QudsDiffHunk hunk;
  final bool isArabic;
  final VoidCallback onRevertHunk;

  String _t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final kindColor = switch (hunk.kind) {
      QudsDiffHunkKind.added => const Color(0xFF10B981),
      QudsDiffHunkKind.modified => const Color(0xFF38BDF8),
      QudsDiffHunkKind.deleted => const Color(0xFFEF4444),
    };
    final kindLabel = switch (hunk.kind) {
      QudsDiffHunkKind.added => _t('إضافة', 'Added'),
      QudsDiffHunkKind.modified => _t('تعديل', 'Modified'),
      QudsDiffHunkKind.deleted => _t('حذف', 'Deleted'),
    };

    return Dialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: kindColor.withValues(alpha: 0.55)),
      ),
      child: SizedBox(
        width: 540,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF162033),
                borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
              ),
              child: Row(
                children: [
                  Icon(Icons.difference_rounded, size: 17, color: kindColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$file · L${hunk.startLine}–L${hunk.endLine}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'JetBrainsMono',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  studioTagChip(kindLabel, kindColor),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('btn_revert_single_hunk'),
                    onPressed: () {
                      onRevertHunk();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.undo_rounded, size: 14),
                    label: Text(
                      _t('تراجع عن هذه الفقرة', 'Revert Hunk'),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final oldLine in hunk.oldLines)
                        Container(
                          color: const Color(0x28EF4444),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                            '- $oldLine',
                            style: const TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      for (final newLine in hunk.newLines)
                        Container(
                          color: const Color(0x2810B981),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                            '+ $newLine',
                            style: const TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
