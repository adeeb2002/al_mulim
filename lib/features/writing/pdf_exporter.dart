import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'embeds.dart';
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
typedef PdfPageData = ({
  Uint8List jpeg,
  List<(List<double>, String)> links,
  List<(String, double)> anchors,
});

Uint8List _toJpeg(_Raw raw) => img.encodeJpg(
      img.Image.fromBytes(
        width: raw.width,
        height: raw.height,
        bytes: raw.rgba.buffer,
        numChannels: 4,
      ),
      quality: 92,
    );

Future<Uint8List> assemblePdf(
  ({List<PdfPageData> pages, double width, double height, String title}) data,
) {
  final pdf = pw.Document(title: data.title);
  final anchors = {
    for (final page in data.pages)
      for (final (name, _) in page.anchors) name,
  };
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
            for (final (name, top) in page.anchors)
              pw.Positioned(
                left: 0,
                top: top,
                child: pw.Anchor(
                  name: name,
                  child: pw.SizedBox(width: 1, height: 1),
                ),
              ),
            for (final (r, url) in page.links)
              if (!url.startsWith(bookmarkLinkPrefix))
                pw.Positioned(
                  left: r[0],
                  top: r[1],
                  child: pw.UrlLink(
                    destination: url,
                    child: pw.SizedBox(width: r[2], height: r[3]),
                  ),
                )
              else if (anchors
                  .contains(url.substring(bookmarkLinkPrefix.length)))
                pw.Positioned(
                  left: r[0],
                  top: r[1],
                  child: pw.Link(
                    destination: url.substring(bookmarkLinkPrefix.length),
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
    final pages = <PdfPageData>[];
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
        anchors: layout.pages[i].anchors,
        links: [
          for (final (rect, url) in layout.pages[i].links)
            ([rect.left, rect.top, rect.width, rect.height], url),
        ],
      ));
      onProgress?.call(i + 1, layout.pages.length);
    }
    return await compute(assemblePdf, (
      pages: pages,
      width: layout.setup.width,
      height: layout.setup.height,
      title: doc.title,
    ));
  } finally {
    layout.dispose();
  }
}
