import 'dart:io';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

/// يرسم الصفحة الأولى من ملف PDF صورةً مؤقتة، أو null إن تعذّر
Future<String?> renderPdfCover(String pdfPath) async {
  if (!File(pdfPath).existsSync()) return null;
  try {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openFile(pdfPath);
    try {
      final page = document.pages.first;
      final rendered = await page.render(
        fullWidth: 360,
        fullHeight: 360 * page.height / page.width,
        backgroundColor: 0xFFFFFFFF,
      );
      if (rendered == null) return null;
      final image = await rendered.createImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      rendered.dispose();
      if (png == null) return null;
      final file = File(
        '${Directory.systemTemp.path}/cover_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(png.buffer.asUint8List());
      return file.path;
    } finally {
      await document.dispose();
    }
  } catch (_) {
    return null;
  }
}
