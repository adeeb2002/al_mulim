/// مُصدِّر PDF محلي بالكامل (Offline 100%) بصيغة PDF 1.4 نقية دون مكتبات خارجية.
///
/// يدمج صور الصفحات المرسومة بدقة عالية (PNG/JPEG) مع دعم مقاسات الصفحات
/// (A4 / A5 / Letter / مخصص)، الاتجاه العمودي والأفقي، والروابط الداخلية والخارجية.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// مقاسات الصفحات القياسية بالنقاط (PDF points: 72 pt = 1 inch)
enum StudioPageSize {
  a4('A4', 595.28, 841.89),
  a5('A5', 419.53, 595.28),
  letter('Letter', 612.0, 792.0);

  const StudioPageSize(this.label, this.widthPt, this.heightPt);
  final String label;
  final double widthPt;
  final double heightPt;

  static StudioPageSize fromName(String? name) => StudioPageSize.values.firstWhere(
        (s) => s.name == name,
        orElse: () => StudioPageSize.a4,
      );

  ui.Size sizeFor({required bool landscape}) =>
      landscape ? ui.Size(heightPt, widthPt) : ui.Size(widthPt, heightPt);
}

/// رابط قابل للنقر داخل صفحة PDF (داخلي لصفحة أخرى أو خارجي)
class PdfLinkRect {
  const PdfLinkRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.targetPageIndex,
    this.url,
  });

  /// الإحداثيات بنظام PDF (من أسفل اليسار، بالنقاط)
  final double x;
  final double y;
  final double width;
  final double height;
  final int? targetPageIndex;
  final String? url;
}

/// صفحة جاهزة للتصدير كصورة خام RGB/JPEG أو PNG مفكوكة
class PdfExportPage {
  const PdfExportPage({
    required this.imageBytes,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.pageWidthPt,
    required this.pageHeightPt,
    this.isJpeg = false,
    this.links = const [],
  });

  /// بيانات الصورة: JPEG إن كان [isJpeg] صحيحاً، وإلا RGB خام (3 بايت لكل بكسل)
  final Uint8List imageBytes;
  final int pixelWidth;
  final int pixelHeight;
  final double pageWidthPt;
  final double pageHeightPt;
  final bool isJpeg;
  final List<PdfLinkRect> links;

  /// تحويل [ui.Image] إلى [PdfExportPage] بخلفية بيضاء (RGBA -> RGB خام مضغوط بـ Flate عبر PDF)
  static Future<PdfExportPage> fromImage(
    ui.Image image, {
    required double pageWidthPt,
    required double pageHeightPt,
    List<PdfLinkRect> links = const [],
  }) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      throw StateError('تعذّر قراءة بيانات صورة الصفحة.');
    }
    final rgba = byteData.buffer.asUint8List();
    final pixels = image.width * image.height;
    final rgb = Uint8List(pixels * 3);
    for (var i = 0; i < pixels; i++) {
      final si = i * 4;
      final di = i * 3;
      final a = rgba[si + 3];
      if (a == 255) {
        rgb[di] = rgba[si];
        rgb[di + 1] = rgba[si + 1];
        rgb[di + 2] = rgba[si + 2];
      } else {
        // دمج الشفافية فوق خلفية بيضاء نقية
        final inv = 255 - a;
        rgb[di] = (rgba[si] * a + 255 * inv) ~/ 255;
        rgb[di + 1] = (rgba[si + 1] * a + 255 * inv) ~/ 255;
        rgb[di + 2] = (rgba[si + 2] * a + 255 * inv) ~/ 255;
      }
    }
    return PdfExportPage(
      imageBytes: rgb,
      pixelWidth: image.width,
      pixelHeight: image.height,
      pageWidthPt: pageWidthPt,
      pageHeightPt: pageHeightPt,
      isJpeg: false,
      links: links,
    );
  }
}

/// يبني ملف PDF 1.4 صالحاً من قائمة صفحات [PdfExportPage]
Uint8List buildLocalPdf({
  required List<PdfExportPage> pages,
  String title = '',
  String author = '',
}) {
  if (pages.isEmpty) {
    throw ArgumentError('لا توجد صفحات للتصدير.');
  }

  final out = BytesBuilder(copy: false);
  final offsets = <int>[0]; // الفهرس 0 محجوز للكائن 0

  void writeStr(String s) => out.add(latin1.encode(s));
  void writeBytes(List<int> b) => out.add(b);

  int startObj(int id) {
    final pos = out.length;
    offsets.add(pos);
    writeStr('$id 0 obj\n');
    return id;
  }

  void endObj() => writeStr('\nendobj\n');

  writeStr('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');

  // تخصيص أرقام الكائنات مسبقاً:
  // 1: Catalog, 2: Pages, 3: Info
  // لكل صفحة: imageObj, contentObj, pageObj (+ annotationObjs للروابط)
  const catalogId = 1;
  const pagesId = 2;
  const infoId = 3;
  var nextId = 4;

  final pageIds = <int>[];
  final imageIds = <int>[];
  final contentIds = <int>[];
  final pageAnnotIds = <List<int>>[];

  for (final page in pages) {
    imageIds.add(nextId++);
    contentIds.add(nextId++);
    pageIds.add(nextId++);
    final annots = <int>[];
    for (var i = 0; i < page.links.length; i++) {
      annots.add(nextId++);
    }
    pageAnnotIds.add(annots);
  }

  // 1. Catalog
  startObj(catalogId);
  writeStr('<< /Type /Catalog /Pages $pagesId 0 R /ViewerPreferences << /Direction /R2L >> >>');
  endObj();

  // 2. Pages
  startObj(pagesId);
  final kids = pageIds.map((id) => '$id 0 R').join(' ');
  writeStr('<< /Type /Pages /Kids [ $kids ] /Count ${pages.length} >>');
  endObj();

  // 3. Info (ترميز UTF-16BE للعربية)
  String pdfUtf16Hex(String text) {
    final units = <int>[0xFE, 0xFF];
    for (final code in text.codeUnits) {
      units.add((code >> 8) & 0xFF);
      units.add(code & 0xFF);
    }
    final hex = units.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join();
    return '<$hex>';
  }

  startObj(infoId);
  writeStr(
    '<< /Title ${pdfUtf16Hex(title)} /Author ${pdfUtf16Hex(author)} '
    '/Creator ${pdfUtf16Hex('المُلِمُّ لِطَالِبِ العِلْمِ')} >>',
  );
  endObj();

  // بقية الكائنات لكل صفحة
  for (var i = 0; i < pages.length; i++) {
    final p = pages[i];
    final imgId = imageIds[i];
    final cntId = contentIds[i];
    final pgId = pageIds[i];
    final annotIds = pageAnnotIds[i];

    // كائن الصورة
    startObj(imgId);
    final filter = p.isJpeg ? '/Filter /DCTDecode ' : '';
    writeStr(
      '<< /Type /XObject /Subtype /Image '
      '/Width ${p.pixelWidth} /Height ${p.pixelHeight} '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 '
      '$filter/Length ${p.imageBytes.length} >>\nstream\n',
    );
    writeBytes(p.imageBytes);
    writeStr('\nendstream');
    endObj();

    // كائن المحتوى (رسم الصورة بملء الصفحة)
    final wStr = p.pageWidthPt.toStringAsFixed(2);
    final hStr = p.pageHeightPt.toStringAsFixed(2);
    final stream = 'q $wStr 0 0 $hStr 0 0 cm /Im0 Do Q';
    startObj(cntId);
    writeStr('<< /Length ${stream.length} >>\nstream\n$stream\nendstream');
    endObj();

    // كائن الصفحة
    startObj(pgId);
    final annotsEntry = annotIds.isEmpty
        ? ''
        : ' /Annots [ ${annotIds.map((id) => '$id 0 R').join(' ')} ]';
    writeStr(
      '<< /Type /Page /Parent $pagesId 0 R '
      '/MediaBox [ 0 0 $wStr $hStr ] '
      '/Resources << /XObject << /Im0 $imgId 0 R >> >> '
      '/Contents $cntId 0 R$annotsEntry >>',
    );
    endObj();

    // كائنات الروابط (داخلية وخارجية)
    for (var j = 0; j < p.links.length; j++) {
      final link = p.links[j];
      final x1 = link.x.toStringAsFixed(2);
      final y1 = link.y.toStringAsFixed(2);
      final x2 = (link.x + link.width).toStringAsFixed(2);
      final y2 = (link.y + link.height).toStringAsFixed(2);
      startObj(annotIds[j]);
      if (link.targetPageIndex != null &&
          link.targetPageIndex! >= 0 &&
          link.targetPageIndex! < pageIds.length) {
        final targetId = pageIds[link.targetPageIndex!];
        writeStr(
          '<< /Type /Annot /Subtype /Link /Rect [ $x1 $y1 $x2 $y2 ] '
          '/Border [ 0 0 0 ] /Dest [ $targetId 0 R /Fit ] >>',
        );
      } else if (link.url != null && link.url!.isNotEmpty) {
        final safeUrl = link.url!.replaceAll('(', '\\(').replaceAll(')', '\\)');
        writeStr(
          '<< /Type /Annot /Subtype /Link /Rect [ $x1 $y1 $x2 $y2 ] '
          '/Border [ 0 0 0 ] /A << /S /URI /URI ($safeUrl) >> >>',
        );
      } else {
        writeStr(
          '<< /Type /Annot /Subtype /Link /Rect [ $x1 $y1 $x2 $y2 ] '
          '/Border [ 0 0 0 ] >>',
        );
      }
      endObj();
    }
  }

  // جدول xref
  final xrefPos = out.length;
  final totalObjs = offsets.length;
  writeStr('xref\n0 $totalObjs\n');
  writeStr('0000000000 65535 f \n');
  for (var i = 1; i < totalObjs; i++) {
    final off = offsets[i].toString().padLeft(10, '0');
    writeStr('$off 00000 n \n');
  }

  writeStr(
    'trailer\n<< /Size $totalObjs /Root $catalogId 0 R /Info $infoId 0 R >>\n'
    'startxref\n$xrefPos\n%%EOF\n',
  );

  return out.toBytes();
}
