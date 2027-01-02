/// محرّك تصدير PDF محلي (Offline 100%) للمستندات باستخدام رسم Flutter المباشر
/// للحفاظ التام على اتجاه RTL، التشكيل الكامل، الخطوط العربية المضمّنة،
/// الهوامش، الترويسة، التذييل، والترقيم التلقائي.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/local_pdf_exporter.dart';
import '../../core/utils/studio_doc.dart';

/// يرسم المستند كصفحات عالية الدقة ويُرجع بايتات ملف PDF 1.4 صالح تماماً
Future<Uint8List> exportDocumentToPdf({
  required String title,
  required List<dynamic> ops,
  required Map<String, dynamic> settings,
  bool highQuality = true,
}) async {
  final s = {...defaultStudioSettings, ...settings};
  final pageSizeSpec = StudioPageSize.fromName('${s['pageSize'] ?? 'a4'}');
  final landscape = s['orientation'] == 'landscape';
  final ptSize = pageSizeSpec.sizeFor(landscape: landscape);
  final scale = highQuality ? 2.0 : 1.35;
  final width = ptSize.width * scale;
  final height = ptSize.height * scale;

  final cmToPt = 28.3465;
  final margin = ((s['margin'] as num?)?.toDouble() ?? 2.5) * cmToPt * scale;
  final contentWidth = (width - 2 * margin).clamp(100.0, width);
  final baseFontSize = ((s['size'] as num?)?.toDouble() ?? 18.0) * 0.85 * scale;
  final lineHeight = (s['lineSpacing'] as num?)?.toDouble() ?? 1.5;
  final headerText = '${s['header'] ?? ''}'.trim();
  final footerText = '${s['footer'] ?? ''}'.trim();
  final showPageNumbers = s['pageNumbers'] == true;
  final hideFirst = s['hideFirstPageNumber'] == true;
  final baseFont = '${s['font'] ?? AppConstants.fontFamily}';
  final effectiveFont = const {
    'NotoNaskhArabic',
    'Amiri',
    'ArefRuqaa',
    'ReemKufi',
  }.contains(baseFont)
      ? baseFont
      : AppConstants.fontFamily;

  final topReserve = headerText.isNotEmpty ? baseFontSize * 2.0 : 0.0;
  final bottomReserve =
      (footerText.isNotEmpty || showPageNumbers) ? baseFontSize * 2.0 : 0.0;
  final contentTop = margin + topReserve;
  final maxY = height - margin - bottomReserve;

  final blocks = parseDelta(ops);
  final pages = <PdfExportPage>[];

  ui.PictureRecorder recorder = ui.PictureRecorder();
  Canvas canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
  double cursorY = contentTop;
  int pageIndex = 1;
  int noteNumber = 0;
  int orderedNum = 0;

  void startNewPage() {
    recorder = ui.PictureRecorder();
    canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    cursorY = contentTop;
  }

  Future<void> finishCurrentPage() async {
    final showNumOnThis = showPageNumbers && !(hideFirst && pageIndex == 1);
    if (headerText.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: headerText,
          style: TextStyle(
            fontFamily: effectiveFont,
            fontSize: baseFontSize * 0.72,
            color: const Color(0xFF5D6A65),
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: contentWidth);
      tp.paint(
        canvas,
        Offset(margin + (contentWidth - tp.width) / 2, margin * 0.55),
      );
      tp.dispose();
    }

    final footParts = <String>[
      if (footerText.isNotEmpty) footerText,
      if (showNumOnThis) '— $pageIndex —',
    ];
    if (footParts.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: footParts.join('   '),
          style: TextStyle(
            fontFamily: effectiveFont,
            fontSize: baseFontSize * 0.72,
            color: const Color(0xFF5D6A65),
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: contentWidth);
      tp.paint(
        canvas,
        Offset(
          margin + (contentWidth - tp.width) / 2,
          height - margin * 0.65 - tp.height / 2,
        ),
      );
      tp.dispose();
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.round(), height.round());
    pages.add(
      await PdfExportPage.fromImage(
        image,
        pageWidthPt: ptSize.width,
        pageHeightPt: ptSize.height,
      ),
    );
    image.dispose();
    picture.dispose();
    pageIndex++;
  }

  startNewPage();

  // رسم صفحة الغلاف إن كان مفعّلاً
  final cover = s['cover'];
  if (cover != null && cover != 'none') {
    if (cover == 'framed') {
      canvas.drawRect(
        Rect.fromLTWH(margin, margin, contentWidth, height - 2 * margin),
        Paint()
          ..color = AppConstants.primaryDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * scale,
      );
    }
    final titleTp = TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          fontFamily: effectiveFont,
          fontSize: baseFontSize * 2.0,
          fontWeight: FontWeight.w700,
          color: AppConstants.primaryDark,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout(maxWidth: contentWidth - 24 * scale);
    titleTp.paint(
      canvas,
      Offset(margin + (contentWidth - titleTp.width) / 2, height * 0.36),
    );
    final author = '${s['author'] ?? ''}'.trim();
    if (author.isNotEmpty) {
      final authorTp = TextPainter(
        text: TextSpan(
          text: author,
          style: TextStyle(
            fontFamily: effectiveFont,
            fontSize: baseFontSize * 1.15,
            color: AppConstants.inkColor,
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: contentWidth - 24 * scale);
      authorTp.paint(
        canvas,
        Offset(
          margin + (contentWidth - authorTp.width) / 2,
          height * 0.36 + titleTp.height + 24 * scale,
        ),
      );
      authorTp.dispose();
    }
    titleTp.dispose();
    await finishCurrentPage();
    startNewPage();
  }

  Color? parseHex(Object? raw) {
    if (raw == null) return null;
    final m =
        RegExp(r'^#(?:([0-9a-fA-F]{2}))?([0-9a-fA-F]{6})$').firstMatch('$raw');
    if (m == null) return null;
    final a = m[1] ?? 'FF';
    return Color(int.parse('$a${m[2]}', radix: 16));
  }

  for (final block in blocks) {
    if (block.type == 'pageBreak') {
      if (cursorY > contentTop) {
        await finishCurrentPage();
        startNewPage();
      }
      continue;
    }

    if (block.type == 'divider') {
      const divH = 26.0;
      final needed = divH * scale;
      if (cursorY + needed > maxY && cursorY > contentTop) {
        await finishCurrentPage();
        startNewPage();
      }
      final cy = cursorY + needed / 2;
      final cx = margin + contentWidth / 2;
      final p = Paint()
        ..color = AppConstants.primaryColor
        ..strokeWidth = 1.2 * scale;
      canvas
        ..drawLine(Offset(margin + 12 * scale, cy), Offset(cx - 14 * scale, cy), p)
        ..drawLine(
          Offset(cx + 14 * scale, cy),
          Offset(margin + contentWidth - 12 * scale, cy),
          p,
        );
      final path = Path()
        ..moveTo(cx, cy - 5 * scale)
        ..lineTo(cx + 5 * scale, cy)
        ..lineTo(cx, cy + 5 * scale)
        ..lineTo(cx - 5 * scale, cy)
        ..close();
      canvas.drawPath(path, Paint()..color = AppConstants.primaryColor);
      cursorY += needed;
      continue;
    }

    if (block.type == 'box') {
      final kind = '${block.data?['kind'] ?? 'فائدة'}';
      final body = '${block.data?['text'] ?? ''}';
      final warning = kind == 'تنبيه';
      final accent =
          warning ? AppConstants.goldAccent : AppConstants.primaryColor;
      final tp = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$kind: ',
              style: TextStyle(fontWeight: FontWeight.w700, color: accent),
            ),
            TextSpan(text: body),
          ],
          style: TextStyle(
            fontFamily: effectiveFont,
            fontSize: baseFontSize * 0.92,
            height: lineHeight,
            color: AppConstants.inkColor,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: contentWidth - 20 * scale);
      final boxH = tp.height + 16 * scale;
      if (cursorY + boxH > maxY && cursorY > contentTop) {
        await finishCurrentPage();
        startNewPage();
      }
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(margin, cursorY + 4 * scale, contentWidth, boxH),
        Radius.circular(6 * scale),
      );
      canvas
        ..drawRRect(rect, Paint()..color = accent.withValues(alpha: 0.08))
        ..drawRRect(
          rect,
          Paint()
            ..color = accent.withValues(alpha: 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0 * scale,
        );
      tp.paint(canvas, Offset(margin + 10 * scale, cursorY + 12 * scale));
      tp.dispose();
      cursorY += boxH + 10 * scale;
      continue;
    }

    if (block.type == 'table') {
      final rows = tableRows(block.data ?? const {'rows': []});
      if (rows.isEmpty) continue;
      final cols = rows.fold(1, (n, r) => r.length > n ? r.length : n);
      final colW = contentWidth / cols;
      final borderPaint = Paint()
        ..color = AppConstants.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9 * scale;
      for (var r = 0; r < rows.length; r++) {
        final row = rows[r];
        var rowH = baseFontSize * 1.9;
        final painters = <TextPainter>[];
        for (var c = 0; c < cols; c++) {
          final tp = TextPainter(
            text: TextSpan(
              text: c < row.length ? row[c] : '',
              style: TextStyle(
                fontFamily: effectiveFont,
                fontSize: baseFontSize * 0.85,
                fontWeight: r == 0 ? FontWeight.w700 : FontWeight.w400,
                color: AppConstants.inkColor,
              ),
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          )..layout(maxWidth: colW - 8 * scale);
          if (tp.height + 10 * scale > rowH) rowH = tp.height + 10 * scale;
          painters.add(tp);
        }
        if (cursorY + rowH > maxY && cursorY > contentTop) {
          await finishCurrentPage();
          startNewPage();
        }
        for (var c = 0; c < cols; c++) {
          // RTL columns
          final x = margin + contentWidth - (c + 1) * colW;
          final cellRect = Rect.fromLTWH(x, cursorY, colW, rowH);
          if (r == 0) {
            canvas.drawRect(cellRect, Paint()..color = const Color(0xFFE8F3EF));
          }
          canvas.drawRect(cellRect, borderPaint);
          painters[c].paint(
            canvas,
            Offset(
              x + (colW - painters[c].width) / 2,
              cursorY + (rowH - painters[c].height) / 2,
            ),
          );
          painters[c].dispose();
        }
        cursorY += rowH;
      }
      cursorY += 8 * scale;
      continue;
    }

    if (block.type == 'figure') {
      final path = '${block.data?['path'] ?? ''}';
      final file = File(path);
      if (path.isNotEmpty && await file.exists()) {
        try {
          final bytes = await file.readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          final img = frame.image;
          final widthFactor =
              ((block.data?['width'] as num?)?.toDouble() ?? 0.75)
                  .clamp(0.15, 1.0);
          final drawW = contentWidth * widthFactor;
          final aspect = img.width > 0 ? img.height / img.width : 0.75;
          var drawH = drawW * aspect;
          final maxImgH = (maxY - contentTop) * 0.85;
          if (drawH > maxImgH) drawH = maxImgH;
          if (cursorY + drawH > maxY && cursorY > contentTop) {
            await finishCurrentPage();
            startNewPage();
          }
          final align = '${block.data?['align'] ?? 'center'}';
          final dx = switch (align) {
            'right' => margin + contentWidth - drawW,
            'left' => margin,
            _ => margin + (contentWidth - drawW) / 2,
          };
          canvas.drawImageRect(
            img,
            Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            Rect.fromLTWH(dx, cursorY, drawW, drawH),
            Paint()..filterQuality = FilterQuality.high,
          );
          img.dispose();
          codec.dispose();
          cursorY += drawH + 10 * scale;
        } catch (_) {
          // تجاهل الصورة إن تعذّر فك ترميزها محلياً
        }
      }
      continue;
    }

    // فقرة نصية عادية / عنوان / قائمة
    final header = block.attrs['header'] as int?;
    final listType = block.attrs['list'] as String?;
    orderedNum = listType == 'ordered' ? orderedNum + 1 : 0;
    final prefix = listType == 'bullet'
        ? '• '
        : listType == 'ordered'
            ? '$orderedNum. '
            : '';

    final spans = <InlineSpan>[];
    if (prefix.isNotEmpty) {
      spans.add(TextSpan(text: prefix));
    }
    for (final run in block.runs) {
      if (run.footnote != null) {
        noteNumber++;
        spans.add(
          TextSpan(
            text: ' ($noteNumber) ',
            style: TextStyle(
              fontSize: baseFontSize * 0.65,
              color: AppConstants.primaryColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      } else {
        final runSizeRaw = run.attrs['size'];
        final runSize = double.tryParse('$runSizeRaw') != null
            ? double.parse('$runSizeRaw') * 0.85 * scale
            : (header != null
                ? baseFontSize + const [6, 4, 2][header - 1] * scale
                : baseFontSize);
        final runFont = const {
          'NotoNaskhArabic',
          'Amiri',
          'ArefRuqaa',
          'ReemKufi',
        }.contains(run.attrs['font'])
            ? '${run.attrs['font']}'
            : effectiveFont;
        final decs = <TextDecoration>[];
        if (run.attrs['underline'] == true) decs.add(TextDecoration.underline);
        if (run.attrs['strike'] == true) decs.add(TextDecoration.lineThrough);
        spans.add(
          TextSpan(
            text: run.text,
            style: TextStyle(
              fontFamily: runFont,
              fontSize: runSize,
              fontWeight: (run.attrs['bold'] == true || header != null)
                  ? FontWeight.w700
                  : FontWeight.w400,
              fontStyle: run.attrs['italic'] == true
                  ? FontStyle.italic
                  : FontStyle.normal,
              color: parseHex(run.attrs['color']) ??
                  (header != null
                      ? AppConstants.primaryDark
                      : AppConstants.inkColor),
              backgroundColor: parseHex(run.attrs['background']),
              decoration:
                  decs.isEmpty ? TextDecoration.none : TextDecoration.combine(decs),
            ),
          ),
        );
      }
    }

    final align = switch (block.attrs['align']) {
      'center' => TextAlign.center,
      'right' => TextAlign.left, // «right» في Quill يقابل اليسار في RTL
      'justify' => TextAlign.justify,
      _ => TextAlign.right,
    };

    final tp = TextPainter(
      text: TextSpan(
        children: spans.isEmpty ? [const TextSpan(text: ' ')] : spans,
        style: TextStyle(
          fontFamily: effectiveFont,
          fontSize: header != null
              ? baseFontSize + const [6, 4, 2][header - 1] * scale
              : baseFontSize,
          height: lineHeight,
          color: AppConstants.inkColor,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    )..layout(maxWidth: contentWidth);

    if (cursorY + tp.height > maxY && cursorY > contentTop) {
      await finishCurrentPage();
      startNewPage();
    }

    tp.paint(canvas, Offset(margin, cursorY));
    cursorY += tp.height + (header != null ? 8 * scale : 4 * scale);
    tp.dispose();
  }

  await finishCurrentPage();

  return buildLocalPdf(
    pages: pages,
    title: title,
    author: '${s['author'] ?? ''}',
  );
}
