import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import 'embeds.dart';
import 'writing_document.dart';
import 'writing_fonts.dart';

/// فقرة واحدة من المستند مع تنسيق سطرها
class DocBlock {
  DocBlock(this.runs, this.attributes, {this.embed});

  final List<(String, Map<String, dynamic>)> runs;
  final Map<String, dynamic> attributes;

  /// صورة أو فاصل، وعندها لا نص للفقرة
  final Map<String, dynamic>? embed;
}

/// تحويل Delta إلى فقرات
List<DocBlock> parseBlocks(List<dynamic> ops) {
  final blocks = <DocBlock>[];
  var runs = <(String, Map<String, dynamic>)>[];
  for (final op in ops.whereType<Map>()) {
    final attrs = Map<String, dynamic>.from(op['attributes'] as Map? ?? {});
    final insert = op['insert'];
    if (insert is Map) {
      if (runs.isNotEmpty) blocks.add(DocBlock(runs, const {}));
      runs = [];
      blocks.add(
        DocBlock(const [], attrs, embed: Map<String, dynamic>.from(insert)),
      );
      continue;
    }
    if (insert is! String) continue;
    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty) runs.add((parts[i], attrs));
      if (i == parts.length - 1) break;
      // السطر الفارغ بعد الصورة أو الفاصل جزء منه لا فقرة مستقلة
      final afterEmbed = runs.isEmpty &&
          blocks.isNotEmpty &&
          blocks.last.embed != null &&
          i == 0;
      if (!afterEmbed) blocks.add(DocBlock(runs, attrs));
      runs = [];
    }
  }
  if (runs.isNotEmpty) blocks.add(DocBlock(runs, const {}));
  return blocks;
}

Color? parseColor(Object? value) {
  if (value is! String || !value.startsWith('#')) return null;
  final hex = value.substring(1);
  final number = int.tryParse(hex, radix: 16);
  if (number == null) return null;
  return Color(hex.length == 6 ? 0xFF000000 | number : number);
}

const Map<int, double> headerSizes = {1: 24, 2: 20, 3: 18};
const double bodyFontSize = 16;

/// ما يُرسم على الصفحة: دالة رسم، ومواضع الروابط
class RenderedPage {
  final List<void Function(Canvas)> paint = [];
  final List<(Rect, String)> links = [];

  /// مواضع الإشارات المرجعية على الصفحة
  final List<(String, double)> anchors = [];
}

/// يقسّم المستند على صفحات بمقاساته وهوامشه، ويرسمها بمحرك نصوص Flutter
/// نفسه فيبقى التشكيل واتصال الحروف كما يظهر على الشاشة.
class PageLayout {
  PageLayout._(this.setup, this.pages, this._disposables);

  final PageSetup setup;
  final List<RenderedPage> pages;
  final List<void Function()> _disposables;

  static Future<PageLayout> build(
    WritingDocument doc,
    Directory imagesDir, {
    // إطار نص في قسم التصميم: بمقاسه ودون هوامش ولا رأس ولا تذييل
    Size? box,
  }) async {
    final setup = box == null
        ? doc.setup
        : const PageSetup(margin: 0, pageNumbers: false);
    final margin = setup.margin;
    final width = box?.width ?? setup.width - margin * 2;
    final bottom = box?.height ?? setup.height - margin;
    final pages = [RenderedPage()];
    final disposables = <void Function()>[];
    var y = margin;
    final counters = <int, int>{};
    final headings = HeadingNumbers();

    void newPage() {
      pages.add(RenderedPage());
      y = margin;
    }

    void ensure(double height) {
      if (y + height > bottom && y > margin) newPage();
    }

    for (final block in parseBlocks(doc.ops)) {
      final embed = block.embed;
      if (embed != null) {
        counters.clear();
        if (embed.containsKey('pagebreak')) {
          newPage();
        } else if (embed.containsKey('divider')) {
          ensure(24);
          final top = y;
          pages.last.paint.add((c) => _paintDivider(c, margin, top, width));
          y += 24;
        } else if (embed['bookmark'] is String) {
          ensure(bodyFontSize * setup.lineHeight);
          pages.last.anchors.add(
            (Bookmark.parse(embed['bookmark']).id, y),
          );
        } else if (embed['table'] is String) {
          y = _layoutTable(
            TableData.parse(embed['table']),
            setup,
            pages,
            disposables,
            y,
            width,
            bottom,
          );
        } else if (embed['image'] is String) {
          final ref = ImageRef.parse(embed['image']);
          final file = File(p.join(imagesDir.path, p.basename(ref.name)));
          if (!file.existsSync()) continue;
          final codec =
              await ui.instantiateImageCodec(await file.readAsBytes());
          final image = (await codec.getNextFrame()).image;
          codec.dispose();
          disposables.add(image.dispose);
          final percent = ref.percent;
          final scale = math.min(
            percent == null
                ? math.min(1.0, width / image.width)
                : width * percent / 100 / image.width,
            (bottom - margin) / image.height,
          );
          final w = image.width * scale;
          final h = image.height * scale;
          ensure(h);
          final target = Rect.fromLTWH(margin + (width - w) / 2, y, w, h);
          final source = Rect.fromLTWH(
            0,
            0,
            image.width.toDouble(),
            image.height.toDouble(),
          );
          pages.last.paint.add(
            (c) => c.drawImageRect(
              image,
              source,
              target,
              Paint()..filterQuality = FilterQuality.high,
            ),
          );
          y += h + setup.paragraphSpacing;
        }
        continue;
      }

      final a = block.attributes;
      final header = a['header'] as int?;
      final list = a['list'] as String?;
      final level = (a['indent'] as num?)?.toInt() ?? 0;
      final indent = level * 24.0 + (list == null ? 0 : 24.0);
      final base = TextStyle(
        fontFamily: AppConstants.fontFamily,
        fontFamilyFallback: writingFontFallback,
        fontSize: headerSizes[header] ?? bodyFontSize,
        fontWeight: header == null ? FontWeight.w400 : FontWeight.w700,
        height: (a['line-height'] as num?)?.toDouble() ?? setup.lineHeight,
        color: header == null
            ? AppConstants.inkColor
            : parseColor(setup.headingColors[header.clamp(1, 3) - 1]) ??
                AppConstants.inkColor,
      );
      final align = a['align'];
      final indented = setup.firstLineIndent > 0 &&
          header == null &&
          list == null &&
          align != 'center' &&
          block.runs.isNotEmpty;
      final runs = [
        if (header != null && setup.numberHeadings)
          ('${headings.next(header)}  ', const <String, dynamic>{}),
        ...block.runs,
      ];
      if (y > margin) y += setup.spacingBefore;

      final text = TextPainter(
        textDirection: TextDirection.rtl,
        // في العربية: «البداية» يمين، و«النهاية» (right في المحرر) يسار
        textAlign: switch (align) {
          'center' => TextAlign.center,
          'justify' => TextAlign.justify,
          'right' => TextAlign.end,
          _ => TextAlign.start,
        },
        text: TextSpan(
          style: base,
          children: [
            if (indented)
              const WidgetSpan(child: SizedBox.shrink()),
            for (final (value, attrs) in runs)
              TextSpan(text: value, style: _inline(attrs, base)),
            if (block.runs.isEmpty) const TextSpan(text: '\u200F'),
          ],
        ),
      );
      final textWidth = math.max(40.0, width - indent);
      if (indented) {
        text.setPlaceholderDimensions([
          PlaceholderDimensions(
            size: Size(setup.firstLineIndent, 1),
            alignment: PlaceholderAlignment.bottom,
          ),
        ]);
      }
      text.layout(minWidth: textWidth, maxWidth: textWidth);
      disposables.add(text.dispose);

      TextPainter? marker;
      if (list != null) {
        counters.removeWhere((key, _) => key > level);
        final n = counters[level] = (counters[level] ?? 0) + 1;
        marker = TextPainter(
          textDirection: TextDirection.rtl,
          text: TextSpan(
            text: list == 'ordered' ? '$n.' : (level.isEven ? '•' : '◦'),
            style: base,
          ),
        )..layout();
        disposables.add(marker.dispose);
      } else {
        counters.clear();
      }

      // توزيع أسطر الفقرة على الصفحات
      final lines = text.computeLineMetrics();
      final left = margin;
      var lineTop = 0.0;
      var sliceTop = 0.0;
      var sliceY = y;
      var first = true;

      void flush() {
        if (lineTop <= sliceTop) return;
        final from = sliceTop;
        final to = lineTop;
        final top = sliceY;
        final page = pages.last;
        final withMarker = first ? marker : null;
        first = false;
        page.paint.add((c) {
          c.save();
          c.clipRect(Rect.fromLTWH(left, top, textWidth, to - from));
          text.paint(c, Offset(left, top - from));
          c.restore();
          withMarker?.paint(
            c,
            Offset(margin + width - level * 24.0 - withMarker.width, top),
          );
        });
        var offset = indented ? 1 : 0;
        for (final (value, attrs) in runs) {
          final link = attrs['link'];
          if (link is String) {
            for (final box in text.getBoxesForSelection(
              TextSelection(
                baseOffset: offset,
                extentOffset: offset + value.length,
              ),
            )) {
              final rect = box.toRect();
              if (rect.center.dy >= from && rect.center.dy < to) {
                page.links.add((rect.shift(Offset(left, top - from)), link));
              }
            }
          }
          offset += value.length;
        }
      }

      for (final line in lines) {
        final used = lineTop - sliceTop;
        if (sliceY + used + line.height > bottom && (used > 0 || y > margin)) {
          flush();
          newPage();
          sliceTop = lineTop;
          sliceY = y;
        }
        lineTop += line.height;
      }
      flush();
      y = sliceY + (lineTop - sliceTop) + setup.paragraphSpacing;
    }

    if (box == null) _addHeaderAndFooter(setup, pages, disposables);
    return PageLayout._(setup, pages, disposables);
  }

  /// يرسم الجدول صفاً صفاً، والصف لا يُقسم بين صفحتين. يعيد الموضع بعده
  static double _layoutTable(
    TableData table,
    PageSetup setup,
    List<RenderedPage> pages,
    List<void Function()> disposables,
    double y,
    double width,
    double bottom,
  ) {
    const padding = 6.0;
    final margin = setup.margin;
    final columnWidth = width / table.columns;
    for (final row in table.rows) {
      final cells = [
        for (final cell in row)
          TextPainter(
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            text: TextSpan(
              text: cell.text.isEmpty ? ' ' : cell.text,
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontFamilyFallback: writingFontFallback,
                fontSize: 13,
                height: 1.6,
                color: AppConstants.inkColor,
              ),
            ),
          )..layout(
              minWidth: math.max(1, columnWidth - padding * 2),
              maxWidth: math.max(1, columnWidth - padding * 2),
            ),
      ];
      disposables.addAll([for (final c in cells) c.dispose]);
      // صف أطول من الصفحة يُقص عند أسفلها
      final height = math.min(
        cells.map((c) => c.height).reduce(math.max) + padding * 2,
        bottom - margin,
      );
      if (y + height > bottom && y > margin) {
        pages.add(RenderedPage());
        y = margin;
      }
      final top = y;
      pages.last.paint.add((c) {
        for (var i = 0; i < cells.length; i++) {
          // العمود الأول عن اليمين
          final rect = Rect.fromLTWH(
            margin + width - (i + 1) * columnWidth,
            top,
            columnWidth,
            height,
          );
          final fill = parseColor(row[i].color);
          if (fill != null) c.drawRect(rect, Paint()..color = fill);
          c.drawRect(
            rect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.7
              ..color = AppConstants.mutedInkColor,
          );
          c.save();
          c.clipRect(rect);
          cells[i].paint(c, rect.topLeft + const Offset(padding, padding));
          c.restore();
        }
      });
      y += height;
    }
    return y + setup.paragraphSpacing;
  }

  static TextStyle _inline(Map<String, dynamic> a, TextStyle base) {
    final link = a['link'] != null;
    return TextStyle(
      fontWeight: a['bold'] == true ? FontWeight.w700 : null,
      fontStyle: a['italic'] == true ? FontStyle.italic : null,
      fontFamily: a['font'] as String?,
      fontSize: double.tryParse('${a['size']}'),
      color: parseColor(a['color']) ?? (link ? const Color(0xFF1565C0) : null),
      backgroundColor: parseColor(a['background']),
      decoration: TextDecoration.combine([
        if (a['underline'] == true || link) TextDecoration.underline,
        if (a['strike'] == true) TextDecoration.lineThrough,
      ]),
    );
  }

  static void _paintDivider(Canvas c, double left, double top, double width) {
    final y = top + 12;
    final center = left + width / 2;
    final paint = Paint()
      ..color = AppConstants.goldAccent
      ..strokeWidth = 1;
    c.drawLine(Offset(left + 24, y), Offset(center - 12, y), paint);
    c.drawLine(Offset(center + 12, y), Offset(left + width - 24, y), paint);
    c.drawPath(
      Path()
        ..moveTo(center, y - 6)
        ..lineTo(center + 6, y)
        ..lineTo(center, y + 6)
        ..lineTo(center - 6, y)
        ..close(),
      paint,
    );
  }

  static void _addHeaderAndFooter(
    PageSetup setup,
    List<RenderedPage> pages,
    List<void Function()> disposables,
  ) {
    for (var i = 0; i < pages.length; i++) {
      if (i == 0 && setup.hideOnFirstPage) continue;
      void add(String value, double centerY) {
        if (value.isEmpty) return;
        final painter = TextPainter(
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          maxLines: 1,
          text: TextSpan(
            text: value,
            style: const TextStyle(
              fontFamily: AppConstants.fontFamily,
              fontSize: 10,
              color: AppConstants.mutedInkColor,
            ),
          ),
        );
        final width = setup.width - setup.margin * 2;
        painter.layout(minWidth: width, maxWidth: width);
        disposables.add(painter.dispose);
        pages[i].paint.add(
              (c) => painter.paint(
                c,
                Offset(setup.margin, centerY - painter.height / 2),
              ),
            );
      }

      add(setup.header, setup.margin / 2);
      add(
        [setup.footer, if (setup.pageNumbers) '${i + 1}']
            .where((s) => s.isNotEmpty)
            .join('  —  '),
        setup.height - setup.margin / 2,
      );
    }
  }

  /// صورة الصفحة بدقة [ratio] بكسل لكل نقطة
  Future<ui.Image> rasterize(int index, double ratio) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, setup.width, setup.height),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    for (final paint in pages[index].paint) {
      paint(canvas);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (setup.width * ratio).round(),
      (setup.height * ratio).round(),
    );
    picture.dispose();
    return image;
  }

  void dispose() {
    for (final d in _disposables) {
      d();
    }
  }
}
