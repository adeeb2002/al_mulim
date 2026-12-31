import 'embeds.dart';

/// مقاسات الصفحة بوحدة النقطة (1/72 بوصة)
enum PageSizeKind {
  a4('A4', 595, 842),
  a5('A5', 420, 595),
  letter('Letter', 612, 792);

  const PageSizeKind(this.label, this.width, this.height);
  final String label;
  final double width;
  final double height;
}

class PageSetup {
  const PageSetup({
    this.size = PageSizeKind.a4,
    this.landscape = false,
    this.margin = 56,
    this.lineHeight = 1.8,
    this.paragraphSpacing = 6,
    this.header = '',
    this.footer = '',
    this.pageNumbers = true,
    this.hideOnFirstPage = false,
    this.spacingBefore = 0,
    this.firstLineIndent = 0,
    this.numberHeadings = false,
    this.headingColors = const ['', '', ''],
  });

  static const double minMargin = 24;
  static const double maxMargin = 120;

  final PageSizeKind size;
  final bool landscape;
  final double margin;
  final double lineHeight;
  final double paragraphSpacing;
  final String header;
  final String footer;
  final bool pageNumbers;
  final bool hideOnFirstPage;
  final double spacingBefore;
  final double firstLineIndent;
  final bool numberHeadings;

  /// لون كل مستوى من العناوين (#RRGGBB)، والفارغ لون النص
  final List<String> headingColors;

  double get width => landscape ? size.height : size.width;
  double get height => landscape ? size.width : size.height;

  PageSetup copyWith({
    PageSizeKind? size,
    bool? landscape,
    double? margin,
    double? lineHeight,
    double? paragraphSpacing,
    String? header,
    String? footer,
    bool? pageNumbers,
    bool? hideOnFirstPage,
    double? spacingBefore,
    double? firstLineIndent,
    bool? numberHeadings,
    List<String>? headingColors,
  }) =>
      PageSetup(
        size: size ?? this.size,
        landscape: landscape ?? this.landscape,
        margin: (margin ?? this.margin).clamp(minMargin, maxMargin),
        lineHeight: lineHeight ?? this.lineHeight,
        paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
        header: header ?? this.header,
        footer: footer ?? this.footer,
        pageNumbers: pageNumbers ?? this.pageNumbers,
        hideOnFirstPage: hideOnFirstPage ?? this.hideOnFirstPage,
        spacingBefore: spacingBefore ?? this.spacingBefore,
        firstLineIndent: firstLineIndent ?? this.firstLineIndent,
        numberHeadings: numberHeadings ?? this.numberHeadings,
        headingColors: headingColors ?? this.headingColors,
      );

  Map<String, dynamic> toJson() => {
        'size': size.name,
        'landscape': landscape,
        'margin': margin,
        'lineHeight': lineHeight,
        'paragraphSpacing': paragraphSpacing,
        'header': header,
        'footer': footer,
        'pageNumbers': pageNumbers,
        'hideOnFirstPage': hideOnFirstPage,
        'spacingBefore': spacingBefore,
        'firstLineIndent': firstLineIndent,
        'numberHeadings': numberHeadings,
        'headingColors': headingColors,
      };

  factory PageSetup.fromJson(Map<String, dynamic> json) => const PageSetup()
      .copyWith(
        size: PageSizeKind.values.asNameMap()[json['size']],
        landscape: json['landscape'] as bool?,
        margin: (json['margin'] as num?)?.toDouble(),
        lineHeight: (json['lineHeight'] as num?)?.toDouble(),
        paragraphSpacing: (json['paragraphSpacing'] as num?)?.toDouble(),
        header: json['header'] as String?,
        footer: json['footer'] as String?,
        pageNumbers: json['pageNumbers'] as bool?,
        hideOnFirstPage: json['hideOnFirstPage'] as bool?,
        spacingBefore: (json['spacingBefore'] as num?)?.toDouble(),
        firstLineIndent: (json['firstLineIndent'] as num?)?.toDouble(),
        numberHeadings: json['numberHeadings'] as bool?,
        headingColors: switch (json['headingColors']) {
          final List<dynamic> l when l.length == 3 => l.cast<String>(),
          _ => null,
        },
      );
}

/// مستند في قسم «الكتابة». المحتوى بصيغة Delta (قائمة عمليات JSON)
/// ليسهل نقله لاحقاً إلى قسم التصميم.
class WritingDocument {
  const WritingDocument({
    required this.id,
    required this.title,
    required this.ops,
    required this.createdAt,
    required this.updatedAt,
    this.setup = const PageSetup(),
    this.comments = const [],
  });

  final String id;
  final String title;
  final List<dynamic> ops;
  final PageSetup setup;
  final List<DocComment> comments;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get plainText => [
        for (final op in ops.whereType<Map>())
          if (op['insert'] case final String text)
            text
          else if (op['insert'] case {'table': final data})
            TableData.parse(data).plainText,
      ].join();

  WritingDocument copyWith({
    String? title,
    List<dynamic>? ops,
    PageSetup? setup,
    List<DocComment>? comments,
    DateTime? updatedAt,
  }) =>
      WritingDocument(
        id: id,
        title: title ?? this.title,
        ops: ops ?? this.ops,
        setup: setup ?? this.setup,
        comments: comments ?? this.comments,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'ops': ops,
        'setup': setup.toJson(),
        if (comments.isNotEmpty)
          'comments': comments.map((c) => c.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory WritingDocument.fromJson(Map<String, dynamic> json) {
    final ops = (json['ops'] as List<dynamic>?) ?? const [];
    return WritingDocument(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'مستند بلا عنوان',
      ops: ops.isEmpty
          ? const [
              {'insert': '\n'}
            ]
          : ops,
      setup: json['setup'] is Map
          ? PageSetup.fromJson(Map<String, dynamic>.from(json['setup'] as Map))
          : const PageSetup(),
      comments: [
        for (final c in ((json['comments'] as List<dynamic>?) ?? const [])
            .whereType<Map>())
          DocComment.fromJson(Map<String, dynamic>.from(c)),
      ],
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
