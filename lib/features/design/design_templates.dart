import 'dart:io';
import 'dart:ui';

import '../writing/page_renderer.dart';
import '../writing/writing_document.dart';
import 'design_project.dart';

/// هوية بصرية: ألوان وخط يستعملها المستخدم في تصاميمه
class BrandKit {
  const BrandKit({
    this.colors = const ['#1B5E4A', '#B58A3A', '#F6F4EC'],
    this.font = 'NotoNaskhArabic',
  });

  factory BrandKit.fromJson(Map<String, dynamic> j) => BrandKit(
        colors: switch (j['colors']) {
          final List<dynamic> l when l.length == 3 => l.cast<String>(),
          _ => const BrandKit().colors,
        },
        font: (j['font'] as String?) ?? const BrandKit().font,
      );

  /// الأساسي ثم المميِّز ثم الخلفية
  final List<String> colors;
  final String font;

  Map<String, dynamic> toJson() => {'colors': colors, 'font': font};
}

/// عمليات Delta لفقرة موسّطة بحجم ولون
List<Map<String, dynamic>> paragraph(
  String text,
  BrandKit brand, {
  int size = 16,
  String? color,
  bool bold = false,
  String align = 'center',
}) =>
    [
      {
        'insert': text,
        'attributes': {
          'size': '$size',
          'font': brand.font,
          'color': ?color,
          if (bold) 'bold': true,
        },
      },
      {
        'insert': '\n',
        if (align.isNotEmpty) 'attributes': {'align': align},
      },
    ];

DesignElement textElement(Rect r, List<Map<String, dynamic>> ops) =>
    DesignElement(
      type: ElementType.text,
      x: r.left,
      y: r.top,
      w: r.width,
      h: r.height,
      props: {'ops': ops},
    );

DesignElement shapeElement(Rect r, String shape, String color) => DesignElement(
      type: ElementType.shape,
      x: r.left,
      y: r.top,
      w: r.width,
      h: r.height,
      props: {'shape': shape, 'color': color},
    );

const Map<String, String> pageTemplates = {
  'blank': 'صفحة فارغة',
  'cover': 'غلاف',
  'toc': 'فهرس',
  'chapter': 'بداية فصل',
  'quote': 'اقتباس',
};

DesignPage buildTemplate(String kind, DesignProject project, BrandKit brand) {
  final [primary, accent, paper] = brand.colors;
  final w = project.width, h = project.height, m = project.margin;
  final inner = w - m * 2;
  Rect row(double top, double height) => Rect.fromLTWH(m, h * top, inner, height);
  switch (kind) {
    case 'cover':
      return DesignPage(noNumber: true, background: {
        'color': paper,
      }, elements: [
        shapeElement(
          Rect.fromLTWH(m / 2, m / 2, w - m, h - m),
          'frame',
          accent,
        ),
        textElement(row(.28, 120),
            paragraph('عُنْوَانُ الكِتَابِ', brand, size: 34, color: primary, bold: true)),
        shapeElement(row(.5, 24), 'ornament', accent),
        textElement(row(.58, 50), paragraph('اسْمُ المُؤَلِّفِ', brand, size: 18)),
      ]);
    case 'toc':
      return DesignPage(noNumber: true, elements: [
        textElement(Rect.fromLTWH(m, m, inner, 60),
            paragraph('الفِهْرِسُ', brand, size: 26, color: primary, bold: true)),
        shapeElement(Rect.fromLTWH(m, m + 64, inner, 20), 'ornament', accent),
        textElement(
          Rect.fromLTWH(m, m + 100, inner, h - m * 2 - 100),
          [
            for (var i = 1; i <= 5; i++)
              ...paragraph('الباب $i', brand, size: 18, align: ''),
          ],
        ),
      ]);
    case 'chapter':
      return DesignPage(elements: [
        shapeElement(
          Rect.fromLTWH(w / 2 - 40, h * .22, 80, 80),
          'star',
          accent,
        ),
        textElement(row(.42, 90),
            paragraph('البَابُ الأَوَّلُ', brand, size: 30, color: primary, bold: true)),
        textElement(row(.6, 120), paragraph('تمهيد الفصل', brand, size: 16)),
      ]);
    case 'quote':
      return DesignPage(background: {'color': paper}, elements: [
        shapeElement(row(.25, 20), 'ornament', accent),
        textElement(row(.33, h * .3),
            paragraph('«العِلْمُ نُورٌ»', brand, size: 24, color: primary)),
        shapeElement(row(.68, 20), 'ornament', accent),
      ]);
    default:
      return DesignPage();
  }
}

/// أسطر Delta: كل سطر عملياته منتهيةً بـ '\n' بتنسيق فقرته
List<List<Map<String, dynamic>>> _lines(List<dynamic> ops) {
  final lines = <List<Map<String, dynamic>>>[];
  var current = <Map<String, dynamic>>[];
  for (final op in ops.whereType<Map>()) {
    final insert = op['insert'];
    if (insert is! String) {
      current.add(Map<String, dynamic>.from(op));
      continue;
    }
    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty) {
        current.add({...Map<String, dynamic>.from(op), 'insert': parts[i]});
      }
      if (i < parts.length - 1) {
        current.add({...Map<String, dynamic>.from(op), 'insert': '\n'});
        lines.add(current);
        current = [];
      }
    }
  }
  if (current.isNotEmpty) {
    lines.add([
      ...current,
      {'insert': '\n'},
    ]);
  }
  return lines;
}

/// ينقل المستند إلى صفحات تصميم: إطار نص في كل صفحة، مع احترام فواصل
/// الصفحات، وتوزيع ما يزيد على صفحة فقرةً فقرة.
Future<List<DesignPage>> pagesFromDocument(
  WritingDocument doc,
  DesignProject project,
  Directory imagesDir,
) async {
  final box = Size(
    project.width - project.margin * 2,
    project.height - project.margin * 2,
  );
  final pages = <DesignPage>[];
  var chunk = <Map<String, dynamic>>[];

  void close() {
    if (chunk.isEmpty) return;
    pages.add(DesignPage(elements: [
      textElement(
        Rect.fromLTWH(project.margin, project.margin, box.width, box.height),
        chunk,
      ),
    ]));
    chunk = [];
  }

  Future<bool> fits(List<Map<String, dynamic>> ops) async {
    final layout = await PageLayout.build(
      doc.copyWith(ops: ops),
      imagesDir,
      // الإطار يترك حاشية داخلية حول النص
      box: Size(box.width - 8, box.height - 8),
    );
    final result = layout.pages.length == 1;
    layout.dispose();
    return result;
  }

  for (final line in _lines(doc.ops)) {
    if (line.any((op) => op['insert'] is Map && op['insert']['pagebreak'] != null)) {
      close();
      continue;
    }
    if (chunk.isNotEmpty && !await fits([...chunk, ...line])) close();
    chunk.addAll(line);
  }
  close();
  return pages.isEmpty ? [DesignPage()] : pages;
}
