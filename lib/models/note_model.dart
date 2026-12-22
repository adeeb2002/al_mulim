import 'package:flutter/material.dart';

/// نموذج الملاحظات بأسلوب Google Keep
class NoteModel {
  const NoteModel({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.colorValue = 0xFFFFFFFF,
    this.isPinned = false,
    this.label = '',
  });

  final String id;
  final String title;
  final String content;
  final int colorValue;
  final bool isPinned;
  final String label;
  final DateTime createdAt;
  final DateTime updatedAt;

  Color get color => Color(colorValue);

  NoteModel copyWith({
    String? id,
    String? title,
    String? content,
    int? colorValue,
    bool? isPinned,
    String? label,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return NoteModel(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      colorValue: colorValue ?? this.colorValue,
      isPinned: isPinned ?? this.isPinned,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'colorValue': colorValue,
        'isPinned': isPinned,
        'label': label,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    return NoteModel(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      colorValue: (json['colorValue'] as int?) ?? 0xFFFFFFFF,
      isPinned: (json['isPinned'] as bool?) ?? false,
      label: (json['label'] as String?) ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
