import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

class DocxException implements Exception {
  const DocxException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// استخراج نص ملف Word ‎(.docx) مع الفقرات والعناوين والتشكيل.
///
/// العنوان الرئيس يُكتب «# …» والفرعي «## …» ليعرضهما القارئ عناوينَ.
/// الحواشي تُرقّم في موضعها وتُجمع في آخر الكتاب.
abstract final class DocxParser {
  static const int _maxXmlBytes = 200 * 1024 * 1024;

  static String parse(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const DocxException('الملف تالف أو ليس بصيغة docx.');
    }

    String? readText(String name) {
      final file = archive.findFile(name);
      if (file == null) return null;
      if (file.size > _maxXmlBytes) {
        throw const DocxException('ملف الوورد أكبر من أن يُستورد.');
      }
      try {
        return utf8.decode(file.content as List<int>);
      } catch (_) {
        throw const DocxException('تعذّرت قراءة محتوى ملف الوورد.');
      }
    }

    XmlDocument? read(String name) {
      final text = readText(name);
      if (text == null) return null;
      try {
        return XmlDocument.parse(text);
      } catch (_) {
        throw const DocxException('تعذّرت قراءة محتوى ملف الوورد.');
      }
    }

    final document = readText('word/document.xml');
    if (document == null) {
      throw const DocxException('الملف ليس مستند Word بصيغة docx.');
    }

    final headings = _headingStyles(read('word/styles.xml'));
    final footnotes = <String, String>{};
    for (final note in _elements(read('word/footnotes.xml'), 'w:footnote')) {
      final id = note.getAttribute('w:id');
      final text = note.descendantElements
          .where((e) => e.name.qualified == 'w:p')
          .map((p) => _paragraphText(p, null).trim())
          .where((t) => t.isNotEmpty)
          .join(' ');
      if (id != null && text.isNotEmpty) footnotes[id] = text;
    }

    final used = <String>[];
    final out = <String>[];
    String note(String id) {
      final text = footnotes[id];
      if (text == null) return '';
      used.add(text);
      return ' (${used.length})';
    }

    try {
      for (final block in _bodyBlocks(document)) {
        _walk(block, out, headings, note);
      }
    } on XmlException {
      throw const DocxException('تعذّرت قراءة محتوى ملف الوورد.');
    }

    if (used.isNotEmpty) {
      out
        ..add('')
        ..add('## الحواشي');
      for (var i = 0; i < used.length; i++) {
        out.add('(${i + 1}) ${used[i]}');
      }
    }

    final result =
        out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (result.isEmpty) {
      throw const DocxException('لم يُعثر على نص في الملف.');
    }
    return result;
  }

  /// أبناء «w:body» واحداً واحداً، كلٌّ في غلاف مؤقت. بناء شجرة المستند
  /// كاملةً يستهلك أضعاف حجم الملف ويُسقط الهاتف مع الملفات الكبيرة.
  static Iterable<XmlElement> _bodyBlocks(String xml) sync* {
    var inBody = false;
    var depth = 0;
    final pending = <XmlEvent>[];
    for (final event in parseEvents(xml)) {
      if (!inBody) {
        inBody = event is XmlStartElementEvent && event.name == 'w:body';
        continue;
      }
      if (event is XmlEndElementEvent && depth == 0) return;
      pending.add(event);
      if (event is XmlStartElementEvent && !event.isSelfClosing) depth++;
      if (event is XmlEndElementEvent) depth--;
      if (depth == 0) {
        final nodes = const XmlNodeDecoder().convert(pending);
        pending.clear();
        yield XmlElement.tag('w:body', children: nodes);
      }
    }
  }

  static Iterable<XmlElement> _elements(XmlDocument? doc, String name) =>
      doc?.descendantElements.where((e) => e.name.qualified == name) ??
      const [];

  static XmlElement? _child(XmlElement? parent, String name) => parent
      ?.childElements
      .where((e) => e.name.qualified == name)
      .firstOrNull;

  static String? _val(XmlElement? e) => e?.getAttribute('w:val');

  /// معرّف النمط ← مستوى العنوان (1 أو 2). أسماء الأنماط المدمجة إنجليزية
  /// داخل الملف حتى في Word العربي، بخلاف معرّفاتها.
  static Map<String, int> _headingStyles(XmlDocument? styles) {
    final result = <String, int>{};
    for (final style in _elements(styles, 'w:style')) {
      final id = style.getAttribute('w:styleId');
      if (id == null) continue;
      final name = _val(_child(style, 'w:name'))?.toLowerCase() ?? '';
      final outline = int.tryParse(
        _val(_child(_child(style, 'w:pPr'), 'w:outlineLvl')) ?? '',
      );
      if (name == 'title' || name == 'heading 1' || outline == 0) {
        result[id] = 1;
      } else if (name == 'subtitle' ||
          name.startsWith('heading ') ||
          (outline != null && outline < 9)) {
        result[id] = 2;
      }
    }
    return result;
  }

  static void _walk(
    XmlElement parent,
    List<String> out,
    Map<String, int> headings,
    String Function(String id) footnote,
  ) {
    for (final element in parent.childElements) {
      switch (element.name.qualified) {
        case 'w:p':
          final text = _paragraphText(element, footnote).trim();
          if (text.isEmpty) {
            out.add('');
            break;
          }
          final props = _child(element, 'w:pPr');
          final outline = int.tryParse(
            _val(_child(props, 'w:outlineLvl')) ?? '',
          );
          final level = headings[_val(_child(props, 'w:pStyle'))] ??
              (outline == null || outline >= 9
                  ? null
                  : (outline == 0 ? 1 : 2));
          if (level != null) {
            out
              ..add('')
              ..add('${'#' * level} ${text.replaceAll('\n', ' ')}');
          } else {
            final listed = _child(props, 'w:numPr') != null;
            out.add(listed ? '• $text' : text);
          }
        case 'w:tbl':
          for (final row in element.childElements
              .where((e) => e.name.qualified == 'w:tr')) {
            final cells = [
              for (final cell in row.childElements
                  .where((e) => e.name.qualified == 'w:tc'))
                cell.descendantElements
                    .where((e) => e.name.qualified == 'w:p')
                    .map((p) => _paragraphText(p, footnote).trim())
                    .where((t) => t.isNotEmpty)
                    .join(' '),
            ];
            out.add(cells.join(' | '));
          }
          out.add('');
        case 'w:sdt' || 'w:sdtContent' || 'w:customXml':
          _walk(element, out, headings, footnote);
      }
    }
  }

  static String _paragraphText(
    XmlElement paragraph,
    String Function(String id)? footnote,
  ) {
    final buffer = StringBuffer();
    void visit(XmlElement e) {
      switch (e.name.qualified) {
        case 'w:t':
          buffer.write(e.innerText);
        case 'w:tab':
          buffer.write(' ');
        case 'w:br' || 'w:cr':
          buffer.write('\n');
        case 'w:noBreakHyphen':
          buffer.write('-');
        case 'w:footnoteReference':
          buffer.write(footnote?.call(e.getAttribute('w:id') ?? '') ?? '');
        // خصائص التنسيق، والنص المحذوف في «تعقب التغييرات»، والنسخة
        // البديلة المكررة لمربعات النص
        case 'w:pPr' || 'w:rPr' || 'w:del' || 'w:moveFrom' || 'mc:Fallback':
          break;
        default:
          e.childElements.forEach(visit);
      }
    }

    paragraph.childElements.forEach(visit);
    return buffer.toString();
  }
}
