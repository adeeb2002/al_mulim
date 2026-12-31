import 'dart:convert';

/// رابط داخلي إلى إشارة مرجعية. صيغته رابط كامل حتى لا يعدّله المحرر
const String bookmarkLinkPrefix = 'https://bookmark.almulim.local/';

Map<String, dynamic> _decode(Object? data) {
  try {
    return Map<String, dynamic>.from(jsonDecode('$data') as Map);
  } catch (_) {
    return const {};
  }
}

/// صورة: اسم ملفها، ونسبة عرضها من عرض الصفحة إن حُدّدت
class ImageRef {
  const ImageRef(this.name, [this.percent]);

  factory ImageRef.parse(Object? data) {
    final parts = '$data'.split('|');
    return ImageRef(
      parts.first,
      parts.length > 1 ? int.tryParse(parts[1])?.clamp(10, 100) : null,
    );
  }

  final String name;
  final int? percent;

  String get data => percent == null ? name : '$name|$percent';
}

class Bookmark {
  const Bookmark(this.id, this.name);

  factory Bookmark.parse(Object? data) {
    final json = _decode(data);
    return Bookmark('${json['id'] ?? ''}', '${json['name'] ?? ''}');
  }

  final String id;
  final String name;

  String get data => jsonEncode({'id': id, 'name': name});
}

typedef DocCell = ({String text, String? color});

class TableData {
  const TableData(this.rows);

  factory TableData.blank(int rows, int columns) => TableData([
        for (var r = 0; r < rows; r++)
          [for (var c = 0; c < columns; c++) (text: '', color: null)],
      ]);

  factory TableData.parse(Object? data) {
    final raw = _decode(data)['rows'];
    final rows = <List<DocCell>>[
      if (raw is List)
        for (final row in raw.whereType<List>())
          [
            for (final cell in row.whereType<Map>())
              (text: '${cell['t'] ?? ''}', color: cell['c'] as String?),
          ],
    ];
    if (rows.isEmpty || rows.first.isEmpty) return TableData.blank(1, 1);
    return TableData(rows);
  }

  final List<List<DocCell>> rows;

  int get columns => rows.first.length;

  String get data => jsonEncode({
        'rows': [
          for (final row in rows)
            [
              for (final cell in row)
                {'t': cell.text, if (cell.color != null) 'c': cell.color},
            ],
        ],
      });

  String get plainText =>
      rows.map((r) => r.map((c) => c.text).join('\t')).join('\n');
}

/// تعليق جانبي على المستند، لا يظهر في التصدير
class DocComment {
  const DocComment({
    required this.id,
    required this.text,
    required this.createdAt,
    this.quote = '',
    this.offset = 0,
  });

  factory DocComment.fromJson(Map<String, dynamic> json) => DocComment(
        id: '${json['id']}',
        text: (json['text'] as String?) ?? '',
        quote: (json['quote'] as String?) ?? '',
        offset: (json['offset'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );

  final String id;
  final String text;

  /// النص الذي عُلّق عليه وموضعه وقت التعليق
  final String quote;
  final int offset;
  final DateTime createdAt;

  /// موضع النص المعلَّق عليه الآن: أقرب تكرار له من موضعه القديم
  int locate(String document) {
    if (quote.isEmpty) return offset.clamp(0, document.length);
    var best = -1;
    for (var at = document.indexOf(quote);
        at != -1;
        at = document.indexOf(quote, at + 1)) {
      if (best == -1 || (at - offset).abs() < (best - offset).abs()) best = at;
    }
    return best == -1 ? offset.clamp(0, document.length) : best;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'quote': quote,
        'offset': offset,
        'createdAt': createdAt.toIso8601String(),
      };
}

/// ترقيم العناوين: 1 ثم 1.1 ثم 1.1.1
class HeadingNumbers {
  final List<int> _counts = [0, 0, 0];

  String next(int level) {
    final i = level.clamp(1, 3) - 1;
    _counts[i]++;
    for (var j = i + 1; j < 3; j++) {
      _counts[j] = 0;
    }
    return _counts.sublist(0, i + 1).where((n) => n > 0).join('.');
  }
}
