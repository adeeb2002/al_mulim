import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:al_mulim/core/utils/docx_parser.dart';
import 'package:al_mulim/core/utils/studio_doc.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

// صورة PNG بنقطة واحدة
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWpW2wAAAABJRU5ErkJggg==',
);

final List<Map<String, dynamic>> _ops = [
  {'insert': 'الباب الأول'},
  {'insert': '\n', 'attributes': {'header': 1}},
  {'insert': 'قال المصنف \uFD40', 'attributes': {'bold': true, 'color': '#FF0F5B46'}},
  {'insert': {'footnote': 'حاشية <أولى> & «ثانية»'}},
  {'insert': '\nالأول'},
  {'insert': '\n', 'attributes': {'list': 'ordered'}},
  {'insert': 'الثاني'},
  {'insert': '\n', 'attributes': {'list': 'ordered'}},
  {'insert': 'اقتباس'},
  {'insert': '\n', 'attributes': {'blockquote': true, 'align': 'center'}},
  {'insert': {'table': jsonEncode({'rows': [['أ', 'ب'], ['ج']]})}},
  {'insert': '\n'},
  {'insert': {'box': jsonEncode({'kind': 'تنبيه', 'text': 'انتبه'})}},
  {'insert': '\n'},
  {'insert': {'figure': jsonEncode({'path': 'x.png', 'w': 1, 'h': 1, 'width': 0.5, 'align': 'center'})}},
  {'insert': '\n'},
];

void main() {
  test('نص القارئ يحفظ العناوين والترقيم والحواشي', () {
    expect(
      studioText(_ops),
      '# الباب الأول\nقال المصنف \uFD40 (1)\n1. الأول\n2. الثاني\n'
      '« اقتباس »\nأ | ب\nج\n【تنبيه】 انتبه\n[صورة]\n\n## الحواشي\n'
      '(1) حاشية <أولى> & «ثانية»',
    );
    expect(studioStats(_ops, const {}).pages, 1);
    expect(studioStats(_ops, const {}).words, greaterThan(10));
  });

  for (final endnotes in [false, true]) {
    test('ملف docx سليم XML (حواشٍ ختامية: $endnotes)', () {
      final bytes = buildDocx(
        title: 'تجربة',
        ops: _ops,
        settings: {
          'cover': 'framed',
          'author': 'مؤلف',
          'header': 'ترويسة',
          'footer': 'تذييل',
          'endnotes': endnotes,
        },
        readImage: (_) => _png,
      );
      final archive = ZipDecoder().decodeBytes(bytes);
      for (final file in archive.files.where(
        (f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'),
      )) {
        XmlDocument.parse(utf8.decode(file.content as List<int>));
      }
      expect(archive.findFile('word/media/image1.png'), isNotNull);
      // الزخرفة تُستبدل بنص، ولا تبقى في الملف
      final document = utf8.decode(
        archive.findFile('word/document.xml')!.content as List<int>,
      );
      expect(document, contains('رحمه الله'));
      expect(document, isNot(contains('\uFD40')));
      if (!endnotes) {
        expect(DocxParser.parse(bytes), contains('# الباب الأول'));
        File('build/studio_sample.docx')
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes);
      }
    });
  }
}
