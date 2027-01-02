/// مستند استوديو الكتابة: قراءة Delta وتحويله إلى نص للقارئ أو ملف docx.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// زخارف صغيرة قد لا تدعمها خطوط Word؛ تُكتب في الملف المصدَّر نصاً صغيراً
const Map<String, String> honorificFallbacks = {
  '\uFD40': 'رحمه الله',
  '\uFD41': 'رضي الله عنه',
  '\uFD42': 'رضي الله عنها',
  '\uFD43': 'رضي الله عنهم',
  '\uFD44': 'رضي الله عنهما',
  '\uFD47': 'عليه السلام',
  '\uFD4F': 'رحمهم الله',
};

const Map<String, dynamic> defaultStudioSettings = {
  'font': 'NotoNaskhArabic',
  'size': 18,
  'lineSpacing': 1.5,
  'letterSpacing': 0.0,
  'margin': 2.5, // سم
  'pageSize': 'a4', // a4 | a5 | letter
  'orientation': 'portrait', // portrait | landscape
  'header': '',
  'footer': '',
  'pageNumbers': true,
  'hideFirstPageNumber': false,
  'cover': 'none', // none | simple | framed
  'author': '',
  'endnotes': false,
  'zoom': 1.0,
};

/// أسماء الخطوط داخل Word؛ يعرضها إن كانت مثبتة على الجهاز الذي يفتح الملف
const Map<String, String> _wordFonts = {
  'NotoNaskhArabic': 'Noto Naskh Arabic',
  'Amiri': 'Amiri',
  'ArefRuqaa': 'Aref Ruqaa',
  'ReemKufi': 'Reem Kufi',
};

/// مقطع متجانس التنسيق، أو حاشية
class Run {
  Run(this.text, [this.attrs = const {}, this.footnote]);
  final String text;
  final Map<String, dynamic> attrs;
  final String? footnote;
}

/// فقرة، أو عنصر مضمَّن مستقل (table | box | figure)
class Block {
  Block(this.type, {this.runs = const [], this.attrs = const {}, this.data});
  final String type;
  final List<Run> runs;
  final Map<String, dynamic> attrs;
  final Map<String, dynamic>? data;

  String get text => runs.map((r) => r.text).join();
}

List<Block> parseDelta(List<dynamic> ops) {
  final blocks = <Block>[];
  var runs = <Run>[];

  void end(Map<String, dynamic> attrs) {
    blocks.add(Block('p', runs: runs, attrs: attrs));
    runs = [];
  }

  for (final op in ops) {
    final insert = (op as Map)['insert'];
    final attrs = Map<String, dynamic>.from(op['attributes'] as Map? ?? {});
    if (insert is String) {
      final parts = insert.split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].isNotEmpty) runs.add(Run(parts[i], attrs));
        if (i < parts.length - 1) end(attrs);
      }
    } else if (insert is Map) {
      final type = insert.keys.first as String;
      final value = insert.values.first;
      if (type == 'footnote') {
        runs.add(Run('', const {}, '$value'));
      } else if (type == 'table' ||
          type == 'box' ||
          type == 'figure' ||
          type == 'divider' ||
          type == 'pageBreak' ||
          type == 'link') {
        if (runs.isNotEmpty) end(const {});
        Map<String, dynamic> decoded;
        try {
          decoded = value is Map
              ? Map<String, dynamic>.from(value)
              : jsonDecode('$value') as Map<String, dynamic>;
        } catch (_) {
          decoded = <String, dynamic>{};
        }
        blocks.add(Block(type, data: decoded));
      }
    }
  }
  if (runs.isNotEmpty) end(const {});
  // السطر الفارغ التالي لعنصر مضمَّن هو نهاية سطره لا فقرة جديدة
  return [
    for (var i = 0; i < blocks.length; i++)
      if (!(i > 0 &&
          blocks[i - 1].type != 'p' &&
          blocks[i].type == 'p' &&
          blocks[i].runs.isEmpty))
        blocks[i],
  ];
}

List<List<String>> tableRows(Map<String, dynamic> data) => [
      for (final row in data['rows'] as List)
        [for (final cell in row as List) '$cell'],
    ];

/// نص بصيغة القارئ: «# » للعناوين والحواشي تحت «## الحواشي»
String studioText(List<dynamic> ops) {
  final out = <String>[];
  final notes = <String>[];
  var number = 0;
  for (final block in parseDelta(ops)) {
    switch (block.type) {
      case 'table':
        out.addAll(tableRows(block.data!).map((r) => r.join(' | ')));
      case 'box':
        out.add('【${block.data!['kind']}】 ${block.data!['text']}');
      case 'figure':
        out.add('[صورة]');
      case 'divider':
        out.add('—————');
      case 'pageBreak':
        out.add('\n--- صفحة جديدة ---\n');
      case 'link':
        final label = '${block.data?['label'] ?? block.data?['url'] ?? ''}';
        final url = '${block.data?['url'] ?? ''}';
        out.add(url.isEmpty ? label : '$label ($url)');
      default:
        final line = StringBuffer();
        for (final run in block.runs) {
          if (run.footnote != null) {
            notes.add(run.footnote!.replaceAll('\n', ' '));
            line.write(' (${notes.length})');
          } else {
            line.write(run.text);
          }
        }
        final header = block.attrs['header'];
        number = block.attrs['list'] == 'ordered' ? number + 1 : 0;
        final prefix = header != null
            ? (header == 1 ? '# ' : '## ')
            : switch (block.attrs['list']) {
                'bullet' => '• ',
                'ordered' => '$number. ',
                _ => '',
              };
        out.add(
          block.attrs['blockquote'] == true ? '« $line »' : '$prefix$line',
        );
    }
  }
  if (notes.isNotEmpty) {
    out
      ..add('')
      ..add('## الحواشي');
    for (var i = 0; i < notes.length; i++) {
      out.add('(${i + 1}) ${notes[i]}');
    }
  }
  return out.join('\n').trim();
}

/// عدد الكلمات والأسطر والصفحات (تقديري بحسب حجم الخط والهوامش)
({int words, int lines, int pages}) studioStats(
  List<dynamic> ops,
  Map<String, dynamic> settings,
) {
  final s = {...defaultStudioSettings, ...settings};
  final size = (s['size'] as num).toDouble();
  final margin = (s['margin'] as num).toDouble();
  // A4 = 21×29.7 سم، ومتوسط عرض الحرف العربي نحو 0.42 من حجمه
  final perLine = ((21 - 2 * margin) * 28.35 / (size * 0.42)).floor();
  final perPage = ((29.7 - 2 * margin) *
          28.35 /
          (size * (s['lineSpacing'] as num) * 1.15))
      .floor();
  var lines = 0;
  for (final line in studioText(ops).split('\n')) {
    lines += line.isEmpty ? 1 : (line.length / perLine).ceil();
  }
  final words = studioText(ops)
      .split(RegExp(r'\s+'))
      .where((w) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(w))
      .length;
  final pages = (lines / perPage).ceil();
  return (words: words, lines: lines, pages: pages < 1 ? 1 : pages);
}

String _esc(String s) => s
    // محارف التحكم تُفسد ملف XML
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFC]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String? _hex(Object? color) {
  final m = RegExp(r'^#(?:[0-9a-fA-F]{2})?([0-9a-fA-F]{6})$').firstMatch('$color');
  return m?[1]!.toUpperCase();
}

const String _ns =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';
const String _xml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const String _rel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const String _ct =
    'application/vnd.openxmlformats-officedocument.wordprocessingml';

/// يبني ملف docx من اليمين إلى اليسار.
/// [readImage] يقرأ صور المستند من الجهاز، وما تعذّر منها يُتجاوز.
Uint8List buildDocx({
  required String title,
  required List<dynamic> ops,
  Map<String, dynamic> settings = const {},
  Uint8List? Function(String path)? readImage,
}) {
  final s = {...defaultStudioSettings, ...settings};
  final font = _esc('${s['font']}');
  final size = (s['size'] as num).toDouble();
  final spacing = ((s['letterSpacing'] as num) * 20).round();
  final margin = ((s['margin'] as num) * 567).round();
  final textWidth = 11906 - 2 * margin; // twips
  final endnotes = s['endnotes'] == true;
  final noteTag = endnotes ? 'endnote' : 'footnote';

  final notes = <String>[];
  final media = <(String, Uint8List)>[];
  final orderedNums = <int>[];

  String runXml(String text, Map<String, dynamic> a, {double? points}) {
    String piece(String value, double sz) {
      final b = a['bold'] == true ? '<w:b/><w:bCs/>' : '';
      final i = a['italic'] == true ? '<w:i/><w:iCs/>' : '';
      final strike = a['strike'] == true ? '<w:strike/>' : '';
      final color = _hex(a['color']);
      final back = _hex(a['background']);
      final half = (sz * 2).round();
      final own = _wordFonts[a['font']] ?? font;
      return '<w:r><w:rPr>'
          '<w:rFonts w:ascii="$own" w:hAnsi="$own" w:cs="$own"/>'
          '$b$i$strike'
          '${color == null ? '' : '<w:color w:val="$color"/>'}'
          '${spacing == 0 ? '' : '<w:spacing w:val="$spacing"/>'}'
          '<w:sz w:val="$half"/><w:szCs w:val="$half"/>'
          '${a['underline'] == true ? '<w:u w:val="single"/>' : ''}'
          '${back == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="$back"/>'}'
          '<w:rtl/></w:rPr><w:t xml:space="preserve">${_esc(value)}</w:t></w:r>';
    }

    final base = points ??
        double.tryParse('${a['size']}') ??
        switch (a['size']) {
          'small' => size * 0.75,
          'large' => size * 1.3,
          'huge' => size * 1.7,
          _ => size,
        };
    final out = StringBuffer();
    final plain = StringBuffer();
    void flush() {
      if (plain.isNotEmpty) out.write(piece(plain.toString(), base));
      plain.clear();
    }

    for (final ch in text.split('')) {
      final fallback = honorificFallbacks[ch];
      if (fallback == null) {
        plain.write(ch);
      } else {
        flush();
        out.write(piece(' $fallback ', (base * 0.7).roundToDouble()));
      }
    }
    flush();
    return out.toString();
  }

  String paragraph(
    String runs, {
    String? style,
    String? jc,
    int? numId,
    String border = '',
    num? lineSpacing,
    bool pageBreakBefore = false,
    int indent = 0,
  }) {
    final line = ((lineSpacing ?? s['lineSpacing'] as num) * 240).round();
    return '<w:p><w:pPr>'
        '${style == null ? '' : '<w:pStyle w:val="$style"/>'}'
        '${pageBreakBefore ? '<w:pageBreakBefore/>' : ''}'
        '${numId == null ? '' : '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$numId"/></w:numPr>'}'
        '$border<w:bidi/>'
        '<w:spacing w:after="80" w:line="$line" w:lineRule="auto"/>'
        '${indent > 0 ? '<w:ind w:start="${indent * 720}"/>' : ''}'
        '${jc == null ? '' : '<w:jc w:val="$jc"/>'}'
        '</w:pPr>$runs</w:p>';
  }

  String borders(String color, String fill) =>
      '<w:pBdr>${[
        for (final side in ['top', 'left', 'bottom', 'right'])
          '<w:$side w:val="single" w:sz="8" w:space="6" w:color="$color"/>',
      ].join()}</w:pBdr><w:shd w:val="clear" w:color="auto" w:fill="$fill"/>';

  String figure(Map<String, dynamic> data) {
    final bytes = readImage?.call('${data['path']}');
    final w = (data['w'] as num?)?.toDouble() ?? 0;
    final h = (data['h'] as num?)?.toDouble() ?? 0;
    if (bytes == null || w <= 0 || h <= 0) {
      return paragraph(runXml('[صورة غير متوفرة]', const {}), jc: 'center');
    }
    final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
    final id = media.length + 1;
    media.add(('image$id.${png ? 'png' : 'jpeg'}', bytes));
    final cx =
        (textWidth * 635 * ((data['width'] as num?) ?? 0.75).toDouble()).round();
    final cy = (cx * h / w).round();
    final run = '<w:r><w:drawing><wp:inline><wp:extent cx="$cx" cy="$cy"/>'
        '<wp:docPr id="$id" name="صورة $id"/>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="image$id"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="img$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
        '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
    // في الفقرة اليمينية: start هو اليمين و end هو اليسار
    final jc = switch (data['align']) {
      'right' => 'start',
      'left' => 'end',
      _ => 'center',
    };
    return paragraph(run, jc: jc);
  }

  String table(List<List<String>> rows) {
    final columns = rows.fold(1, (n, r) => r.length > n ? r.length : n);
    final width = textWidth ~/ columns;
    final line = [
      for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV'])
        '<w:$side w:val="single" w:sz="6" w:color="8AA59B"/>',
    ].join();
    return '<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="$textWidth" w:type="dxa"/>'
        '<w:tblBorders>$line</w:tblBorders></w:tblPr>'
        '<w:tblGrid>${'<w:gridCol w:w="$width"/>' * columns}</w:tblGrid>'
        '${[
      for (final row in rows)
        '<w:tr>${[
          for (var i = 0; i < columns; i++)
            '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/></w:tcPr>'
                '${paragraph(runXml(i < row.length ? row[i] : '', const {}), jc: 'center', lineSpacing: 1.0)}</w:tc>',
        ].join()}</w:tr>',
    ].join()}</w:tbl>${paragraph('')}';
  }

  final body = StringBuffer();
  final cover = s['cover'];
  if (cover != 'none') {
    final frame = cover == 'framed' ? borders('0F5B46', 'F3F8F5') : '';
    body
      ..write(paragraph('') * 6)
      ..write(
        paragraph(
          runXml(title, const {'bold': true}, points: size * 2),
          jc: 'center',
          border: frame,
        ),
      )
      ..write(paragraph(''))
      ..write(
        paragraph(
          runXml('${s['author']}', const {}, points: size * 1.2),
          jc: 'center',
        ),
      );
  }

  var first = cover != 'none';
  String? previousList;
  for (final block in parseDelta(ops)) {
    if (first) {
      body.write(paragraph('', pageBreakBefore: true, lineSpacing: 0.1));
      first = false;
    }
    final list = block.attrs['list'] as String?;
    switch (block.type) {
      case 'table':
        body.write(table(tableRows(block.data!)));
      case 'figure':
        body.write(figure(block.data!));
      case 'divider':
        body.write(
          paragraph(
            runXml('━━━━━━━━━━━━━━━', const {'color': '#0F5B46'}),
            jc: 'center',
          ),
        );
      case 'pageBreak':
        body.write(paragraph('', pageBreakBefore: true, lineSpacing: 0.1));
      case 'box':
        final warning = block.data!['kind'] == 'تنبيه';
        body.write(
          paragraph(
            runXml('${block.data!['kind']}: ', const {'bold': true}) +
                runXml('${block.data!['text']}', const {}),
            border: borders(
              warning ? 'C28A2C' : '2E7D63',
              warning ? 'FBF4E6' : 'EEF6F2',
            ),
          ),
        );
      default:
        final header = block.attrs['header'] as int?;
        final runs = StringBuffer();
        for (final run in block.runs) {
          if (run.footnote == null) {
            runs.write(
              runXml(
                run.text,
                run.attrs,
                points: header == null || run.attrs['size'] != null
                    ? null
                    : size + const [8, 5, 3][header - 1],
              ),
            );
          } else {
            notes.add(run.footnote!);
            runs.write(
              '<w:r><w:rPr><w:vertAlign w:val="superscript"/><w:rtl/></w:rPr>'
              '<w:${noteTag}Reference w:id="${notes.length}"/></w:r>',
            );
          }
        }
        int? numId;
        if (list == 'bullet') numId = 1;
        if (list == 'ordered') {
          // كل قائمة مرقمة منفصلة تبدأ من 1
          if (previousList != 'ordered') orderedNums.add(orderedNums.length + 2);
          numId = orderedNums.last;
        }
        body.write(
          paragraph(
            runs.toString(),
            style: header != null
                ? 'Heading$header'
                : (block.attrs['blockquote'] == true ? 'Quote' : null),
            numId: numId,
            border: block.attrs['blockquote'] == true
                ? borders('B9CFC6', 'F7FAF8')
                : '',
            // المحرر يعرض «left» عند بداية السطر أي اليمين
            jc: switch (block.attrs['align']) {
              'right' => 'end',
              'center' => 'center',
              'justify' => 'both',
              _ => null,
            },
            lineSpacing: block.attrs['line-height'] as num?,
            indent: block.attrs['indent'] as int? ?? 0,
            pageBreakBefore: block.attrs['pageBreak'] == true,
          ),
        );
    }
    previousList = list;
  }

  final header = '${s['header']}'.trim();
  final footer = '${s['footer']}'.trim();
  final numbers = s['pageNumbers'] == true;
  final sect = '<w:sectPr>'
      '<w:headerReference w:type="default" r:id="header"/>'
      '<w:footerReference w:type="default" r:id="footer"/>'
      '<w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="$margin" w:right="$margin" w:bottom="$margin" w:left="$margin" w:header="567" w:footer="567" w:gutter="0"/>'
      // الغلاف بلا ترويسة ولا رقم
      '${cover == 'none' ? '' : '<w:titlePg/>'}'
      '<w:bidi/></w:sectPr>';

  String part(String tag, String inner) =>
      '$_xml<w:$tag $_ns>$inner</w:$tag>';

  final noteParts = part(
    '${noteTag}s',
    '<w:$noteTag w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:$noteTag>'
        '<w:$noteTag w:type="continuationSeparator" w:id="0"><w:p><w:r><w:continuationSeparator/></w:r></w:p></w:$noteTag>'
        '${[
      for (var i = 0; i < notes.length; i++)
        '<w:$noteTag w:id="${i + 1}">${paragraph('<w:r><w:rPr><w:vertAlign w:val="superscript"/><w:rtl/></w:rPr><w:${noteTag}Ref/></w:r>${runXml(' ${notes[i]}', const {}, points: size * 0.75)}', lineSpacing: 1.0)}</w:$noteTag>',
    ].join()}',
  );

  String headingStyle(int level) =>
      '<w:style w:type="paragraph" w:styleId="Heading$level"><w:name w:val="heading $level"/>'
      '<w:pPr><w:keepNext/><w:outlineLvl w:val="${level - 1}"/></w:pPr>'
      '<w:rPr><w:b/><w:bCs/><w:color w:val="0F5B46"/></w:rPr></w:style>';

  String abstractNum(int id, String format, String text) =>
      '<w:abstractNum w:abstractNumId="$id"><w:lvl w:ilvl="0"><w:start w:val="1"/>'
      '<w:numFmt w:val="$format"/><w:lvlText w:val="$text"/>'
      '<w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>';

  final files = <String, List<int>>{};
  void add(String name, String content) => files[name] = utf8.encode(content);

  add(
    '[Content_Types].xml',
    '$_xml<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '${[
      for (final (name, type) in [
        ('document', 'document.main'),
        ('styles', 'styles'),
        ('numbering', 'numbering'),
        ('${noteTag}s', '${noteTag}s'),
        ('header1', 'header'),
        ('footer1', 'footer'),
      ])
        '<Override PartName="/word/$name.xml" ContentType="$_ct.$type+xml"/>',
    ].join()}</Types>',
  );
  add(
    '_rels/.rels',
    '$_xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="doc" Type="$_rel/officeDocument" Target="word/document.xml"/></Relationships>',
  );
  add(
    'word/_rels/document.xml.rels',
    '$_xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="styles" Type="$_rel/styles" Target="styles.xml"/>'
        '<Relationship Id="numbering" Type="$_rel/numbering" Target="numbering.xml"/>'
        '<Relationship Id="notes" Type="$_rel/${noteTag}s" Target="${noteTag}s.xml"/>'
        '<Relationship Id="header" Type="$_rel/header" Target="header1.xml"/>'
        '<Relationship Id="footer" Type="$_rel/footer" Target="footer1.xml"/>'
        '${[
      for (var i = 0; i < media.length; i++)
        '<Relationship Id="img${i + 1}" Type="$_rel/image" Target="media/${media[i].$1}"/>',
    ].join()}</Relationships>',
  );
  add('word/document.xml', part('document', '<w:body>$body$sect</w:body>'));
  add(
    'word/styles.xml',
    part(
      'styles',
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
          '${headingStyle(1)}${headingStyle(2)}${headingStyle(3)}'
          '<w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/></w:style>',
    ),
  );
  add(
    'word/numbering.xml',
    part(
      'numbering',
      '${abstractNum(0, 'bullet', '•')}${abstractNum(1, 'decimal', '%1.')}'
          '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
          '${[
        for (final id in orderedNums)
          '<w:num w:numId="$id"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>',
      ].join()}',
    ),
  );
  add('word/${noteTag}s.xml', noteParts);
  add(
    'word/header1.xml',
    part(
      'hdr',
      paragraph(
        runXml(header, const {}, points: size * 0.7),
        jc: 'center',
        lineSpacing: 1.0,
      ),
    ),
  );
  add(
    'word/footer1.xml',
    part(
      'ftr',
      paragraph(
        '${runXml(footer, const {}, points: size * 0.7)}'
        '${numbers ? '${runXml(footer.isEmpty ? '' : '  —  ', const {})}<w:fldSimple w:instr="PAGE"><w:r><w:t>1</w:t></w:r></w:fldSimple>' : ''}',
        jc: 'center',
        lineSpacing: 1.0,
      ),
    ),
  );

  final archive = Archive();
  files.forEach(
    (name, bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes)),
  );
  for (final (name, bytes) in media) {
    archive.addFile(ArchiveFile('word/media/$name', bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
