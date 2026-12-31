import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../features/writing/embeds.dart';
import '../../features/writing/page_renderer.dart';
import 'table_editor.dart';

/// يستبدل بالعنصر المدمج آخر في موضعه
void _replace(EmbedContext embed, String type, String data) =>
    embed.controller.replaceText(
      embed.node.documentOffset,
      1,
      BlockEmbed(type, data),
      null,
    );

class ImageEmbed extends EmbedBuilder {
  const ImageEmbed(this.directory);
  final Directory directory;

  @override
  String get key => 'image';

  Future<void> _resize(BuildContext context, EmbedContext embed) async {
    final ref = ImageRef.parse(embed.node.value.data);
    final percent = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            for (final (value, label) in const [
              (25, 'ربع العرض'),
              (50, 'نصف العرض'),
              (75, 'ثلاثة أرباع'),
              (100, 'كامل العرض'),
            ])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.pop(ctx, value),
              ),
          ],
        ),
      ),
    );
    if (percent != null) {
      _replace(embed, key, ImageRef(ref.name, percent).data);
    }
  }

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final ref = ImageRef.parse(embedContext.node.value.data);
    final percent = ref.percent;
    Widget image = Image.file(
      File(p.join(directory.path, p.basename(ref.name))),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Padding(
        padding: EdgeInsets.all(16),
        child: Text('الصورة غير موجودة على هذا الجهاز'),
      ),
    );
    if (percent != null) {
      image = FractionallySizedBox(widthFactor: percent / 100, child: image);
    }
    return GestureDetector(
      onTap: embedContext.readOnly
          ? null
          : () => _resize(context, embedContext),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(child: image),
      ),
    );
  }
}

class TableEmbed extends EmbedBuilder {
  const TableEmbed();

  @override
  String get key => 'table';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final table = TableData.parse(embedContext.node.value.data);
    return GestureDetector(
      onTap: embedContext.readOnly
          ? null
          : () async {
              final next = await Navigator.of(context).push<TableData>(
                MaterialPageRoute(
                  builder: (_) => TableEditorScreen(table: table),
                ),
              );
              if (next != null) _replace(embedContext, key, next.data);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Table(
          border: TableBorder.all(color: AppConstants.mutedInkColor),
          children: [
            for (final row in table.rows)
              TableRow(
                children: [
                  for (final cell in row)
                    ColoredBox(
                      color: parseColor(cell.color) ?? Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(cell.text, textAlign: TextAlign.center),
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

class BookmarkEmbed extends EmbedBuilder {
  const BookmarkEmbed();

  @override
  String get key => 'bookmark';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => Row(
        children: [
          const Icon(Icons.bookmark_rounded,
              size: 16, color: AppConstants.goldAccent),
          const SizedBox(width: 4),
          Text(
            Bookmark.parse(embedContext.node.value.data).name,
            style: const TextStyle(
              fontSize: 12,
              color: AppConstants.mutedInkColor,
            ),
          ),
        ],
      );
}

class DividerEmbed extends EmbedBuilder {
  const DividerEmbed();

  @override
  String get key => 'divider';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => const Row(
        children: [
          Expanded(child: Divider(color: AppConstants.goldAccent)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.diamond_outlined,
                size: 16, color: AppConstants.goldAccent),
          ),
          Expanded(child: Divider(color: AppConstants.goldAccent)),
        ],
      );
}

class PageBreakEmbed extends EmbedBuilder {
  const PageBreakEmbed();

  @override
  String get key => 'pagebreak';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'فاصل صفحة',
                style:
                    TextStyle(fontSize: 12, color: AppConstants.mutedInkColor),
              ),
            ),
            Expanded(child: Divider()),
          ],
        ),
      );
}
