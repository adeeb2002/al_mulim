import 'dart:io';
import 'dart:typed_data';

import 'docx_parser.dart';

/// يقرأ ملف Word من مساره (يُستدعى في خيط خلفي عبر compute)
String parseWordFile(String path) => parseWordBytes(File(path).readAsBytesSync());

/// يميّز الصيغة من محتوى الملف لا من امتداده
String parseWordBytes(Uint8List bytes) {
  if (bytes.length > 8 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    return DocxParser.parse(bytes);
  }
  if (bytes.length > 512 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0) {
    try {
      return _DocFile(bytes).text();
    } on RangeError {
      throw const DocxException('ملف الوورد القديم تالف.');
    }
  }
  throw const DocxException('الملف ليس مستند Word بصيغة doc أو docx.');
}

/// ملف ‎.doc (Word 97–2003): حاوية OLE2 وفيها النص مقسّماً إلى قطع.
///
/// shortcut: يُستخرج النص والحواشي دون أنماط العناوين؛ قراءتها تتطلب
/// تحليل جداول التنسيق الثنائية إن طُلبت.
class _DocFile {
  _DocFile(this.bytes) : data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData data;

  static const int _end = 0xFFFFFFFA; // ما فوقه علامات لا أرقام قطاعات

  int _u32(int offset) => data.getUint32(offset, Endian.little);
  int get _sectorSize => 1 << data.getUint16(0x1E, Endian.little);
  int _offset(int sector) => (sector + 1) * _sectorSize;

  late final List<int> _fat = () {
    final count = _u32(0x2C);
    final sectors = <int>[for (var i = 0; i < 109; i++) _u32(0x4C + 4 * i)];
    var difat = _u32(0x44);
    for (var n = _u32(0x48); n > 0 && difat < _end; n--) {
      final base = _offset(difat);
      for (var i = 0; i < _sectorSize ~/ 4 - 1; i++) {
        sectors.add(_u32(base + 4 * i));
      }
      difat = _u32(base + _sectorSize - 4);
    }
    return [
      for (final sector in sectors.take(count))
        for (var i = 0; i < _sectorSize ~/ 4; i++) _u32(_offset(sector) + 4 * i),
    ];
  }();

  Uint8List _chain(int start, {int? size}) {
    final out = BytesBuilder();
    var sector = start;
    for (var guard = 0; sector < _end && guard <= _fat.length; guard++) {
      final from = _offset(sector);
      final to = from + _sectorSize;
      out.add(Uint8List.sublistView(
        bytes,
        from,
        to > bytes.length ? bytes.length : to,
      ));
      sector = _fat[sector];
    }
    final all = out.takeBytes();
    return size == null || size > all.length
        ? all
        : Uint8List.sublistView(all, 0, size);
  }

  Uint8List _stream(String name) {
    final directory = _chain(_u32(0x30));
    final view = ByteData.sublistView(directory);
    int? rootStart;
    for (var at = 0; at + 128 <= directory.length; at += 128) {
      final length = view.getUint16(at + 64, Endian.little);
      if (length < 2 || length > 64) continue;
      final entry = String.fromCharCodes([
        for (var i = 0; i < length - 2; i += 2)
          view.getUint16(at + i, Endian.little),
      ]);
      final start = view.getUint32(at + 116, Endian.little);
      final size = view.getUint32(at + 120, Endian.little);
      if (directory[at + 66] == 5) rootStart = start;
      if (entry != name) continue;
      if (size >= _u32(0x38)) return _chain(start, size: size);
      // الملفات الصغيرة مخزنة في «المجرى المصغّر» بقطاعات 64 بايت
      final container = _chain(rootStart!);
      final miniFat = ByteData.sublistView(_chain(_u32(0x3C)));
      final out = BytesBuilder();
      var sector = start;
      for (var guard = 0;
          sector < _end && guard <= miniFat.lengthInBytes ~/ 4;
          guard++) {
        out.add(Uint8List.sublistView(container, sector * 64, sector * 64 + 64));
        sector = miniFat.getUint32(sector * 4, Endian.little);
      }
      return Uint8List.sublistView(out.takeBytes(), 0, size);
    }
    throw const DocxException('الملف ليس مستند Word.');
  }

  String text() {
    final word = _stream('WordDocument');
    final fib = ByteData.sublistView(word);
    if (fib.getUint16(0, Endian.little) != 0xA5EC) {
      throw const DocxException('إصدار ملف الوورد قديم جداً ولا يمكن قراءته.');
    }
    final flags = fib.getUint16(0x0A, Endian.little);
    if (flags & 0x0100 != 0) {
      throw const DocxException('ملف الوورد محمي بكلمة سر.');
    }
    final table = _stream(flags & 0x0200 != 0 ? '1Table' : '0Table');
    final mainLength = fib.getUint32(0x4C, Endian.little);
    final noteLength = fib.getUint32(0x50, Endian.little);
    var at = fib.getUint32(0x01A2, Endian.little);
    final view = ByteData.sublistView(table);
    while (table[at] == 1) {
      at += 3 + view.getUint16(at + 1, Endian.little);
    }
    if (table[at] != 2) throw const DocxException('تعذّرت قراءة نص الملف.');
    final pieces = (view.getUint32(at + 1, Endian.little) - 4) ~/ 12;
    final cps = at + 5;
    final pcds = cps + 4 * (pieces + 1);

    final chars = <int>[];
    for (var i = 0; i < pieces; i++) {
      final length = view.getUint32(cps + 4 * (i + 1), Endian.little) -
          view.getUint32(cps + 4 * i, Endian.little);
      final fc = view.getUint32(pcds + 8 * i + 2, Endian.little);
      if (fc & 0x40000000 != 0) {
        final from = (fc & 0x3FFFFFFF) ~/ 2;
        for (var j = 0; j < length; j++) {
          final b = word[from + j];
          chars.add(_cp1252[b] ?? b);
        }
      } else {
        for (var j = 0; j < length; j++) {
          chars.add(fib.getUint16(fc + 2 * j, Endian.little));
        }
      }
    }

    var reference = 0;
    final body = _clean(
      chars.take(mainLength),
      onNote: () => ' (${++reference})',
    );
    final notes = _clean(
      chars.skip(mainLength).take(noteLength),
      onNote: () => '\u0000',
    )
        .split('\u0000')
        .map((n) => n.replaceAll('\n', ' ').trim())
        .where((n) => n.isNotEmpty)
        .toList();

    final result = [
      body.trim(),
      if (notes.isNotEmpty) ...[
        '',
        '## الحواشي',
        for (var i = 0; i < notes.length; i++) '(${i + 1}) ${notes[i]}',
      ],
    ].join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (result.isEmpty) throw const DocxException('لم يُعثر على نص في الملف.');
    return result;
  }

  static String _clean(Iterable<int> chars, {required String Function() onNote}) {
    final out = StringBuffer();
    // لكل حقل مفتوح: هل ما زلنا في تعليمته (تُحذف) أم في نتيجته (تبقى)
    final fields = <bool>[];
    for (final c in chars) {
      if (c == 0x13) {
        fields.add(true);
      } else if (c == 0x14) {
        if (fields.isNotEmpty) fields.last = false;
      } else if (c == 0x15) {
        if (fields.isNotEmpty) fields.removeLast();
      } else if (fields.contains(true)) {
        continue;
      } else if (c == 0x0D || c == 0x0B || c == 0x0C) {
        out.write('\n');
      } else if (c == 0x07) {
        out.write(' | ');
      } else if (c == 0x02) {
        out.write(onNote());
      } else if (c == 0x09) {
        out.write(' ');
      } else if (c == 0x1E) {
        out.write('-');
      } else if (c >= 0x20) {
        out.writeCharCode(c);
      }
    }
    // نهاية صف الجدول: علامة خلية زائدة
    return out.toString().replaceAll(' |  | ', '\n').replaceAll(RegExp(r' \| $'), '');
  }

  static const Map<int, int> _cp1252 = {
    0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026, 0x86: 0x2020,
    0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039,
    0x8C: 0x0152, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D,
    0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014, 0x98: 0x02DC, 0x99: 0x2122,
    0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153, 0x9F: 0x0178,
  };
}
