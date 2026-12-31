import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'page_renderer.dart';
import 'writing_document.dart';

enum PdfQuality {
  standard('قياسية', 2),
  high('عالية', 3);

  const PdfQuality(this.label, this.ratio);
  final String label;
  final double ratio;
}

typedef _Raw = ({Uint8List rgba, int width, int height});
typedef _Page = ({Uint8List jpeg, List<(List<double>, String)> links});

Uint8List _toJpeg(_Raw raw) => img.encodeJpg(
      img.Image.fromBytes(
        width: raw.width,
        height: raw.height,
        bytes: raw.rgba.buffer,
        numChannels: 4,
      ),
      quality: 92,
    );

Future<Uint8List> _assemble(
  ({List<_Page> pages, double width, double height, String title}) data,
) {
  final pdf = pw.Document(title: data.title);
  for (final page in data.pages) {
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(data.width, data.height),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Stack(
          children: [
            pw.Image(
              pw.MemoryImage(page.jpeg),
              width: data.width,
              height: data.height,
            ),
            for (final (r, url) in page.links)
              pw.Positioned(
                left: r[0],
                top: r[1],
                child: pw.UrlLink(
                  destination: url,
                  child: pw.SizedBox(width: r[2], height: r[3]),
                ),
              ),
          ],
        ),
      ),
    );
  }
  return pdf.save();
}

/// تصدير المستند إلى PDF على الجهاز. الصفحات صورٌ عالية الدقة فيبقى التشكيل
/// والخطوط كما هي (لكن النص لا يُنسخ من الملف). الضغط في خيط منفصل.
Future<Uint8List> exportPdf(
  WritingDocument doc,
  Directory imagesDir, {
  PdfQuality quality = PdfQuality.standard,
  void Function(int done, int total)? onProgress,
}) async {
  final layout = await PageLayout.build(doc, imagesDir);
  try {
    final pages = <_Page>[];
    for (var i = 0; i < layout.pages.length; i++) {
      final image = await layout.rasterize(i, quality.ratio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final raw = (
        rgba: bytes!.buffer.asUint8List(),
        width: image.width,
        height: image.height,
      );
      image.dispose();
      pages.add((
        jpeg: await compute(_toJpeg, raw),
        links: [
          for (final (rect, url) in layout.pages[i].links)
            ([rect.left, rect.top, rect.width, rect.height], url),
        ],
      ));
      onProgress?.call(i + 1, layout.pages.length);
    }
    return await compute(_assemble, (
      pages: pages,
      width: layout.setup.width,
      height: layout.setup.height,
      title: doc.title,
    ));
  } finally {
    layout.dispose();
  }
}
