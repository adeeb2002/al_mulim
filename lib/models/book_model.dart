import 'package:flutter/material.dart';

/// نوع الكتاب: ملف PDF أو كتاب نصي مضاف يدوياً بالتشكيل الكامل
enum BookType { pdf, text }

/// المجموعة التي ينتمي إليها الكتاب (المكتبة العامة أو مصنفاتي/كُتبي المستقلة)
enum BookCollection { library, myBooks }

class BookModel {
  const BookModel({
    required this.id,
    required this.title,
    required this.author,
    required this.type,
    required this.collection,
    required this.createdAt,
    required this.updatedAt,
    this.category = 'عام',
    this.pdfPath,
    this.textContent,
    this.coverColorValue = 0xFF1B5E4A,
    this.lastPage = 1,
    this.totalPages = 1,
    this.isFavorite = false,
    this.isFinished = false,
    this.cloudSynced = false,
    this.readOffset,
    this.cloudPath,
    this.fileSize,
    this.wirdPages,
    this.wirdFrom,
  });

  final String id;
  final String title;
  final String author;
  final String category;
  final BookType type;
  final BookCollection collection;

  /// المسار المحلي لملف PDF (إن كان نوع الكتاب PDF)
  final String? pdfPath;

  /// المحتوى النصي الكامل مع الحفاظ على التشكيل (إن كان كتاباً نصياً)
  final String? textContent;

  final int coverColorValue;
  final int lastPage;
  final int totalPages;
  final bool isFavorite;
  final bool isFinished;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool cloudSynced;

  /// موضع القراءة في الكتاب النصي (عدد الأحرف غير الفراغية قبله)، ليبقى
  /// ثابتاً عند تغيير حجم الخط وإعادة تقسيم الصفحات
  final int? readOffset;

  /// مسار ملف PDF في التخزين السحابي (بعد رفعه)
  final String? cloudPath;

  /// حجم ملف PDF بالبايت
  final int? fileSize;

  /// ورد الكتاب: عدد صفحاته، وأول صفحة في الورد الحالي
  final int? wirdPages;
  final int? wirdFrom;

  (int, int)? get wirdRange {
    final from = wirdFrom, pages = wirdPages;
    if (from == null || pages == null) return null;
    final end = from + pages - 1;
    return (from, totalPages > 1 && end > totalPages ? totalPages : end);
  }

  Color get coverColor => Color(coverColorValue);

  double get progress {
    if (isFinished) return 1.0;
    if (totalPages <= 1) return lastPage > 1 ? 1.0 : 0.0;
    return (lastPage / totalPages).clamp(0.0, 1.0);
  }

  BookModel copyWith({
    String? id,
    String? title,
    String? author,
    String? category,
    BookType? type,
    BookCollection? collection,
    String? pdfPath,
    String? textContent,
    int? coverColorValue,
    int? lastPage,
    int? totalPages,
    bool? isFavorite,
    bool? isFinished,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? cloudSynced,
    int? readOffset,
    String? cloudPath,
    int? fileSize,
    int? wirdPages,
    int? wirdFrom,
    bool clearWird = false,
    bool clearPdfPath = false,
  }) {
    return BookModel(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      category: category ?? this.category,
      type: type ?? this.type,
      collection: collection ?? this.collection,
      pdfPath: clearPdfPath ? null : pdfPath ?? this.pdfPath,
      textContent: textContent ?? this.textContent,
      coverColorValue: coverColorValue ?? this.coverColorValue,
      lastPage: lastPage ?? this.lastPage,
      totalPages: totalPages ?? this.totalPages,
      isFavorite: isFavorite ?? this.isFavorite,
      isFinished: isFinished ?? this.isFinished,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      cloudSynced: cloudSynced ?? this.cloudSynced,
      readOffset: readOffset ?? this.readOffset,
      cloudPath: cloudPath ?? this.cloudPath,
      fileSize: fileSize ?? this.fileSize,
      wirdPages: clearWird ? null : wirdPages ?? this.wirdPages,
      wirdFrom: clearWird ? null : wirdFrom ?? this.wirdFrom,
    );
  }

  /// تحويل لـ JSON (للتخزين المحلي والسحابي)
  Map<String, dynamic> toJson({bool includeLocalPath = true}) => {
        'id': id,
        'title': title,
        'author': author,
        'category': category,
        'type': type.name,
        'collection': collection.name,
        if (includeLocalPath) 'pdfPath': pdfPath,
        'textContent': textContent,
        'coverColorValue': coverColorValue,
        'lastPage': lastPage,
        'readOffset': readOffset,
        'cloudPath': cloudPath,
        'fileSize': fileSize,
        'wirdPages': wirdPages,
        'wirdFrom': wirdFrom,
        'totalPages': totalPages,
        'isFavorite': isFavorite,
        'isFinished': isFinished,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory BookModel.fromJson(Map<String, dynamic> json, {String? localPdfPath}) {
    return BookModel(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? 'كتاب بدون عنوان',
      author: (json['author'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'عام',
      type: BookType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => BookType.pdf,
      ),
      collection: BookCollection.values.firstWhere(
        (c) => c.name == json['collection'],
        orElse: () => BookCollection.library,
      ),
      pdfPath: localPdfPath ?? json['pdfPath'] as String?,
      textContent: json['textContent'] as String?,
      coverColorValue: (json['coverColorValue'] as int?) ?? 0xFF1B5E4A,
      lastPage: ((json['lastPage'] as num?)?.toInt() ?? 1).clamp(1, 100000),
      totalPages: ((json['totalPages'] as num?)?.toInt() ?? 1).clamp(1, 100000),
      isFavorite: (json['isFavorite'] as bool?) ?? false,
      isFinished: (json['isFinished'] as bool?) ?? false,
      readOffset: (json['readOffset'] as num?)?.toInt(),
      cloudPath: json['cloudPath'] as String?,
      fileSize: (json['fileSize'] as num?)?.toInt(),
      wirdPages: (json['wirdPages'] as num?)?.toInt(),
      wirdFrom: (json['wirdFrom'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
