import 'dart:convert';
import 'dart:typed_data';

import 'package:al_mulim/core/utils/local_pdf_exporter.dart';
import 'package:al_mulim/core/utils/reading_wird.dart';
import 'package:al_mulim/core/utils/studio_doc.dart';
import 'package:al_mulim/models/book_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('مُصدّر PDF المحلي يبني ملف PDF 1.4 صالحاً باتجاه RTL وروابط داخلية', () {
    final fakeRgb = Uint8List.fromList([255, 255, 255, 200, 200, 200]);
    final pdf = buildLocalPdf(
      title: 'اختبار',
      author: 'طالب علم',
      pages: [
        PdfExportPage(
          imageBytes: fakeRgb,
          pixelWidth: 2,
          pixelHeight: 1,
          pageWidthPt: StudioPageSize.a4.widthPt,
          pageHeightPt: StudioPageSize.a4.heightPt,
          links: const [
            PdfLinkRect(x: 10, y: 10, width: 100, height: 20, targetPageIndex: 1),
          ],
        ),
        PdfExportPage(
          imageBytes: fakeRgb,
          pixelWidth: 2,
          pixelHeight: 1,
          pageWidthPt: StudioPageSize.a4.widthPt,
          pageHeightPt: StudioPageSize.a4.heightPt,
        ),
      ],
    );
    final text = latin1.decode(pdf);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text.trim().endsWith('%%EOF'), isTrue);
    expect(text, contains('/Direction /R2L'));
    expect(text, contains('/Dest'));
    expect(text, contains('/Count 2'));
  });

  test('ورد القراءة يحسب صفحة التوقف عند البدء من صفحة متقدمة', () {
    final wird = <String, dynamic>{
      'daily': 10,
      'startPage': 51,
      'total': 75,
      'start': '2026-03-27',
    };
    expect(wirdStopPage(wird, '2026-03-27'), 60);
    expect(wirdStopPage(wird, '2026-03-28'), 70);
    expect(wirdStopPage(wird, '2026-03-29'), 75);
    expect(wirdFinishDate(wird, '2026-03-27'), DateTime.utc(2026, 3, 29));
  });

  test('الكتاب يدعم تعدد الفنون والبحث بأي فن منها', () {
    final now = DateTime.now();
    final book = BookModel(
      id: 'b1',
      title: 'مختصر',
      author: '',
      category: 'العقيدة، التزكية',
      type: BookType.text,
      collection: BookCollection.library,
      createdAt: now,
      updatedAt: now,
    );
    expect(book.categories, ['العقيدة', 'التزكية']);
    expect(book.hasCategory('العقيدة'), isTrue);
    expect(book.hasCategory('التزكية'), isTrue);
    expect(book.hasCategory('الفقه'), isFalse);
  });

  test('مستند الاستوديو يقرأ الفاصل الزخرفي وفاصل الصفحة', () {
    final ops = [
      {'insert': 'الفقرة الأولى\n'},
      {
        'insert': {'divider': '{"style":"diamond"}'},
      },
      {'insert': '\n'},
      {
        'insert': {'pageBreak': '{}'},
      },
      {'insert': '\n'},
      {'insert': 'الفقرة الثانية\n'},
    ];
    final blocks = parseDelta(ops);
    expect(blocks.any((b) => b.type == 'divider'), isTrue);
    expect(blocks.any((b) => b.type == 'pageBreak'), isTrue);
    final text = studioText(ops);
    expect(text, contains('الفقرة الأولى'));
    expect(text, contains('الفقرة الثانية'));
    expect(text, contains('صفحة جديدة'));
  });
}
