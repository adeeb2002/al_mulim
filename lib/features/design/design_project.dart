import 'dart:convert';

import 'package:uuid/uuid.dart';

/// مشروع تصميم: صفحات بمقاس موحّد، وعلى كل صفحة عناصر بإحداثيات بالنقطة.
/// النص داخل العنصر بصيغة Delta نفسها المستعملة في المستندات.

String newId() => const Uuid().v4();

double _num(Object? v, double fallback) => (v as num?)?.toDouble() ?? fallback;

enum ElementType { text, image, shape, table }

class DesignElement {
  DesignElement({
    String? id,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.locked = false,
    this.opacity = 1,
    this.link = '',
    this.comment = '',
    Map<String, dynamic>? props,
  })  : id = id ?? newId(),
        props = props ?? {};

  factory DesignElement.fromJson(Map<String, dynamic> j) => DesignElement(
        id: j['id'] as String?,
        type: ElementType.values.asNameMap()[j['type']] ?? ElementType.shape,
        x: _num(j['x'], 0),
        y: _num(j['y'], 0),
        w: _num(j['w'], 100),
        h: _num(j['h'], 100),
        locked: j['locked'] == true,
        opacity: _num(j['opacity'], 1).clamp(0, 1),
        link: (j['link'] as String?) ?? '',
        comment: (j['comment'] as String?) ?? '',
        props: Map<String, dynamic>.from(j['props'] as Map? ?? {}),
      );

  final String id;
  final ElementType type;
  double x, y, w, h;
  bool locked;
  double opacity;

  /// رابط خارجي، أو `page:<معرّف>` لصفحة داخل المشروع
  String link;
  String comment;
  Map<String, dynamic> props;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        if (locked) 'locked': true,
        if (opacity != 1) 'opacity': opacity,
        if (link.isNotEmpty) 'link': link,
        if (comment.isNotEmpty) 'comment': comment,
        'props': props,
      };

  /// نسخة مستقلة بمعرّف جديد
  DesignElement duplicate() => DesignElement.fromJson(
        jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>
          ..['id'] = newId(),
      );
}

class DesignPage {
  DesignPage({
    String? id,
    List<DesignElement>? elements,
    Map<String, dynamic>? background,
    this.comment = '',
    this.noNumber = false,
  })  : id = id ?? newId(),
        elements = elements ?? [],
        background = background ?? {'color': '#FFFFFF'};

  factory DesignPage.fromJson(Map<String, dynamic> j) => DesignPage(
        id: j['id'] as String?,
        elements: [
          for (final e in (j['elements'] as List? ?? const []).whereType<Map>())
            DesignElement.fromJson(Map<String, dynamic>.from(e)),
        ],
        background: j['background'] is Map
            ? Map<String, dynamic>.from(j['background'] as Map)
            : null,
        comment: (j['comment'] as String?) ?? '',
        noNumber: j['noNumber'] == true,
      );

  final String id;
  final List<DesignElement> elements;

  /// color، وcolor2 للتدرج، وpattern وpatternOpacity للنقش
  Map<String, dynamic> background;
  String comment;

  /// صفحة تُستثنى من الترقيم (غلاف، فهرس)
  bool noNumber;

  Map<String, dynamic> toJson() => {
        'id': id,
        'elements': [for (final e in elements) e.toJson()],
        'background': background,
        if (comment.isNotEmpty) 'comment': comment,
        if (noNumber) 'noNumber': true,
      };

  DesignPage duplicate() => DesignPage(
        elements: [for (final e in elements) e.duplicate()],
        background: Map.of(background),
        comment: comment,
        noNumber: noNumber,
      );
}

const Map<String, (double, double)> designSizes = {
  'A4': (595, 842),
  'A5': (420, 595),
  'Letter': (612, 792),
};

const Map<String, String> numberPositions = {
  'bottomCenter': 'أسفل الوسط',
  'bottomRight': 'أسفل اليمين',
  'bottomLeft': 'أسفل اليسار',
  'topCenter': 'أعلى الوسط',
};

class DesignProject {
  DesignProject({
    required this.id,
    required this.title,
    this.width = 420,
    this.height = 595,
    this.margin = 36,
    this.pageNumbers = false,
    this.numberPosition = 'bottomCenter',
    List<DesignPage>? pages,
    required this.createdAt,
    required this.updatedAt,
  }) : pages = pages == null || pages.isEmpty ? [DesignPage()] : pages;

  factory DesignProject.fromJson(Map<String, dynamic> j) => DesignProject(
        id: j['id'] as String,
        title: (j['title'] as String?) ?? 'تصميم بلا عنوان',
        width: _num(j['width'], 420).clamp(100, 2000),
        height: _num(j['height'], 595).clamp(100, 2000),
        margin: _num(j['margin'], 36).clamp(0, 200),
        pageNumbers: j['pageNumbers'] == true,
        numberPosition: (j['numberPosition'] as String?) ?? 'bottomCenter',
        pages: [
          for (final p in (j['pages'] as List? ?? const []).whereType<Map>())
            DesignPage.fromJson(Map<String, dynamic>.from(p)),
        ],
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  final String id;
  String title;
  double width, height, margin;
  bool pageNumbers;
  String numberPosition;
  final List<DesignPage> pages;
  final DateTime createdAt;
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'width': width,
        'height': height,
        'margin': margin,
        'pageNumbers': pageNumbers,
        'numberPosition': numberPosition,
        'pages': [for (final p in pages) p.toJson()],
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  DesignProject clone() => DesignProject.fromJson(
        jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
      );

  /// أسماء ملفات الصور التي يشير إليها المشروع
  Set<String> get assets => {
        for (final page in pages)
          for (final e in page.elements)
            if (e.type == ElementType.image && e.props['file'] is String)
              e.props['file'] as String,
      };
}
