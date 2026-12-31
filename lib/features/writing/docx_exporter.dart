import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import 'embeds.dart';
import 'page_renderer.dart';
import 'writing_document.dart';

const _w =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';
const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

String _x(String value) => value
    .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// وحدة Word للأطوال: جزء من عشرين من النقطة
int _twips(double points) => (points * 20).round();

String? _hex(Object? color) {
  final c = parseColor(color);
  return c == null
      ? null
      : (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
}

String _run(String text, Map<String, dynamic> a, {double? size, String? color}) {
  final font = _x((a['font'] as String?) ?? AppConstants.fontFamily);
  final half =
      ((double.tryParse('${a['size']}') ?? size ?? bodyFontSize) * 2).round();
  final ink = _hex(a['color']) ?? _hex(color);
  final fill = _hex(a['background']);
  final bold = a['bold'] == true;
  final italic = a['italic'] == true;
  final props = [
    '<w:rFonts w:ascii="$font" w:hAnsi="$font" w:cs="$font"/>',
    if (bold) '<w:b/><w:bCs/>',
    if (italic) '<w:i/><w:iCs/>',
    if (a['strike'] == true) '<w:strike/>',
    if (ink != null) '<w:color w:val="$ink"/>',
    '<w:sz w:val="$half"/><w:szCs w:val="$half"/>',
    if (a['underline'] == true) '<w:u w:val="single"/>',
    if (fill != null) '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>',
    '<w:rtl/>',
  ].join();
  return '<w:r><w:rPr>$props</w:rPr>'
      '<w:t xml:space="preserve">${_x(text)}</w:t></w:r>';
}

/// تصدير المستند إلى Word. التعليقات الجانبية لا تُصدَّر.
Future<List<int>> exportDocx(WritingDocument doc, Directory imagesDir) async {
  final setup = doc.setup;
  final contentWidth = setup.width - setup.margin * 2;
  final body = StringBuffer();
  final rels = StringBuffer(
    '<Relationship Id="styles" Type="$_rel/styles" Target="styles.xml"/>'
    '<Relationship Id="numbering" Type="$_rel/numbering" Target="numbering.xml"/>'
    '<Relationship Id="header" Type="$_rel/header" Target="header1.xml"/>'
    '<Relationship Id="footer" Type="$_rel/footer" Target="footer1.xml"/>',
  );
  final media = <String, List<int>>{};
  final extensions = <String>{};
  final headings = HeadingNumbers();
  var relation = 0;
  var bookmark = 0;
  // رقم قائمة مستقل لكل قائمة رقمية حتى يبدأ كل منها من 1
  var orderedList = 1;
  var inOrdered = false;

  for (final block in parseBlocks(doc.ops)) {
    final a = block.attributes;
    final embed = block.embed;
    if (embed != null) {
      inOrdered = false;
      if (embed.containsKey('pagebreak')) {
        body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      } else if (embed.containsKey('divider')) {
        body.write(
          '<w:p><w:pPr><w:bidi/><w:jc w:val="center"/></w:pPr>'
          '${_run('───── ◆ ─────', const {}, color: '#B58A3A')}</w:p>',
        );
      } else if (embed['bookmark'] is String) {
        final mark = Bookmark.parse(embed['bookmark']);
        bookmark++;
        body.write(
          '<w:p><w:bookmarkStart w:id="$bookmark" w:name="${_x(mark.id)}"/>'
          '<w:bookmarkEnd w:id="$bookmark"/></w:p>',
        );
      } else if (embed['table'] is String) {
        final table = TableData.parse(embed['table']);
        final cell = _twips(contentWidth / table.columns);
        body.write(
          '<w:tbl><w:tblPr><w:bidiVisual/><w:tblW w:w="0" w:type="auto"/>'
          '<w:tblBorders>${[
            'top', 'left', 'bottom', 'right', 'insideH', 'insideV' //
          ].map((s) => '<w:$s w:val="single" w:sz="4" w:color="808080"/>').join()}'
          '</w:tblBorders></w:tblPr>'
          '<w:tblGrid>${'<w:gridCol w:w="$cell"/>' * table.columns}</w:tblGrid>',
        );
        for (final row in table.rows) {
          body.write('<w:tr>');
          for (final c in row) {
            final fill = _hex(c.color);
            body.write(
              '<w:tc><w:tcPr><w:tcW w:w="$cell" w:type="dxa"/>'
              '${fill == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>'}'
              '</w:tcPr>',
            );
            for (final line in c.text.split('\n')) {
              body.write(
                '<w:p><w:pPr><w:bidi/><w:jc w:val="center"/></w:pPr>'
                '${_run(line, const {}, size: 13)}</w:p>',
              );
            }
            body.write('</w:tc>');
          }
          body.write('</w:tr>');
        }
        body.write('</w:tbl>');
      } else if (embed['image'] is String) {
        final ref = ImageRef.parse(embed['image']);
        final file = File(p.join(imagesDir.path, p.basename(ref.name)));
        if (!file.existsSync()) continue;
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        final percent = ref.percent;
        final width = percent == null
            ? (image.width < contentWidth ? image.width * 1.0 : contentWidth)
            : contentWidth * percent / 100;
        final cx = (width * 12700).round();
        final cy = (width * image.height / image.width * 12700).round();
        image.dispose();
        codec.dispose();
        final ext = p.extension(ref.name).replaceFirst('.', '').toLowerCase();
        extensions.add(ext.isEmpty ? 'png' : ext);
        final n = ++relation;
        final target = 'media/image$n.${ext.isEmpty ? 'png' : ext}';
        media['word/$target'] = bytes;
        rels.write(
          '<Relationship Id="img$n" Type="$_rel/image" Target="$target"/>',
        );
        body.write(
          '<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:drawing>'
          '<wp:inline><wp:extent cx="$cx" cy="$cy"/>'
          '<wp:docPr id="$n" name="image$n"/>'
          '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
          '<pic:pic><pic:nvPicPr><pic:cNvPr id="$n" name="image$n"/><pic:cNvPicPr/></pic:nvPicPr>'
          '<pic:blipFill><a:blip r:embed="img$n"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
          '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
          '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
          '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>',
        );
      }
      continue;
    }

    final header = a['header'] as int?;
    final list = a['list'] as String?;
    final level = ((a['indent'] as num?)?.toInt() ?? 0).clamp(0, 8);
    final align = a['align'];
    if (list == 'ordered') {
      if (!inOrdered) orderedList++;
      inOrdered = true;
    } else if (list == null) {
      inOrdered = false;
    }
    final line = (a['line-height'] as num?)?.toDouble() ?? setup.lineHeight;
    final props = [
      if (header != null) '<w:pStyle w:val="Heading$header"/>',
      if (list != null)
        '<w:numPr><w:ilvl w:val="$level"/>'
            '<w:numId w:val="${list == 'ordered' ? orderedList : 1}"/></w:numPr>',
      '<w:bidi/>',
      '<w:spacing w:before="${_twips(setup.spacingBefore)}" '
          'w:after="${_twips(setup.paragraphSpacing)}" '
          'w:line="${(line / 1.4 * 240).round()}" w:lineRule="auto"/>',
      if (list == null && level > 0)
        '<w:ind w:start="${_twips(level * 24)}"/>'
      else if (list == null &&
          header == null &&
          align != 'center' &&
          setup.firstLineIndent > 0)
        '<w:ind w:firstLine="${_twips(setup.firstLineIndent)}"/>',
      // في فقرة من اليمين: start يمين و end يسار
      '<w:jc w:val="${switch (align) {
        'center' => 'center',
        'justify' => 'both',
        'right' => 'end',
        _ => 'start',
      }}"/>',
    ].join();
    final size = header == null ? null : headerSizes[header];
    final color =
        header == null ? null : setup.headingColors[header.clamp(1, 3) - 1];
    body.write('<w:p><w:pPr>$props</w:pPr>');
    if (header != null && setup.numberHeadings) {
      body.write(
        _run('${headings.next(header)}  ', const {}, size: size, color: color),
      );
    }
    for (final (text, attrs) in block.runs) {
      final style = header == null ? attrs : {'bold': true, ...attrs};
      final link = attrs['link'];
      // Word لا يميّز الرابط من تلقاء نفسه
      final run = _run(
        text,
        link is String ? {'underline': true, 'color': '#1565C0', ...style} : style,
        size: size,
        color: color,
      );
      if (link is! String) {
        body.write(run);
      } else if (link.startsWith(bookmarkLinkPrefix)) {
        final target = _x(link.substring(bookmarkLinkPrefix.length));
        body.write('<w:hyperlink w:anchor="$target">$run</w:hyperlink>');
      } else {
        final n = ++relation;
        rels.write(
          '<Relationship Id="link$n" Type="$_rel/hyperlink" '
          'Target="${_x(link)}" TargetMode="External"/>',
        );
        body.write('<w:hyperlink r:id="link$n">$run</w:hyperlink>');
      }
    }
    body.write('</w:p>');
  }

  body.write(
    '<w:sectPr><w:headerReference w:type="default" r:id="header"/>'
    '<w:footerReference w:type="default" r:id="footer"/>'
    '<w:pgSz w:w="${_twips(setup.width)}" w:h="${_twips(setup.height)}"'
    '${setup.landscape ? ' w:orient="landscape"' : ''}/>'
    '<w:pgMar w:top="${_twips(setup.margin)}" w:right="${_twips(setup.margin)}" '
    'w:bottom="${_twips(setup.margin)}" w:left="${_twips(setup.margin)}" '
    'w:header="${_twips(setup.margin / 3)}" w:footer="${_twips(setup.margin / 3)}" w:gutter="0"/>'
    // صفحة أولى بلا رأس ولا تذييل
    '${setup.hideOnFirstPage ? '<w:titlePg/>' : ''}<w:bidi/></w:sectPr>',
  );

  String part(String tag, String content) => '$_head<w:$tag $_w>'
      '<w:p><w:pPr><w:bidi/><w:jc w:val="center"/></w:pPr>$content</w:p></w:$tag>';
  final footer = [
    if (setup.footer.isNotEmpty) _run('${setup.footer}  ', const {}, size: 10),
    if (setup.pageNumbers)
      '<w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple>',
  ].join();

  final styles = StringBuffer('$_head<w:styles $_w>');
  for (var i = 1; i <= 3; i++) {
    styles.write(
      '<w:style w:type="paragraph" w:styleId="Heading$i">'
      '<w:name w:val="heading $i"/><w:qFormat/>'
      '<w:pPr><w:keepNext/><w:outlineLvl w:val="${i - 1}"/></w:pPr></w:style>',
    );
  }
  styles.write('</w:styles>');

  String levels(bool ordered) => [
        for (var i = 0; i < 9; i++)
          '<w:lvl w:ilvl="$i"><w:start w:val="1"/>'
              '<w:numFmt w:val="${ordered ? 'decimal' : 'bullet'}"/>'
              '<w:lvlText w:val="${ordered ? '%${i + 1}.' : '•'}"/>'
              '<w:pPr><w:ind w:start="${_twips(24.0 * (i + 1))}" w:hanging="360"/></w:pPr>'
              '</w:lvl>',
      ].join();
  final numbering = StringBuffer(
    '$_head<w:numbering $_w>'
    '<w:abstractNum w:abstractNumId="0">${levels(false)}</w:abstractNum>'
    '<w:abstractNum w:abstractNumId="1">${levels(true)}</w:abstractNum>'
    '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>',
  );
  for (var i = 2; i <= orderedList; i++) {
    numbering.write(
      '<w:num w:numId="$i"><w:abstractNumId w:val="1"/>'
      '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>',
    );
  }
  numbering.write('</w:numbering>');

  const main = 'application/vnd.openxmlformats-officedocument.wordprocessingml';
  final types = '$_head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '${extensions.map((e) => '<Default Extension="$e" ContentType="image/${e == 'jpg' ? 'jpeg' : e}"/>').join()}'
      '<Override PartName="/word/document.xml" ContentType="$main.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="$main.styles+xml"/>'
      '<Override PartName="/word/numbering.xml" ContentType="$main.numbering+xml"/>'
      '<Override PartName="/word/header1.xml" ContentType="$main.header+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="$main.footer+xml"/>'
      '</Types>';

  final archive = Archive();
  void add(String name, String content) =>
      archive.addFile(ArchiveFile.string(name, content));
  add('[Content_Types].xml', types);
  add(
    '_rels/.rels',
    '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="doc" Type="$_rel/officeDocument" Target="word/document.xml"/></Relationships>',
  );
  add('word/document.xml', '$_head<w:document $_w><w:body>$body</w:body></w:document>');
  add(
    'word/_rels/document.xml.rels',
    '$_head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>',
  );
  add('word/styles.xml', '$styles');
  add('word/numbering.xml', '$numbering');
  add('word/header1.xml', part('hdr', setup.header.isEmpty ? '' : _run(setup.header, const {}, size: 10)));
  add('word/footer1.xml', part('ftr', footer));
  for (final entry in media.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return ZipEncoder().encode(archive);
}
