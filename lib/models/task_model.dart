import 'package:flutter/material.dart';

/// مستوى أولوية المهمة العلمية
enum TaskPriority {
  high('عالية', Color(0xFFB9382C), Color(0xFFFDECEB)),
  medium('متوسطة', Color(0xFFB58A3A), Color(0xFFFAF3E3)),
  low('منخفضة', Color(0xFF1B5E4A), Color(0xFFE8F3EF));

  const TaskPriority(this.label, this.color, this.backgroundColor);

  final String label;
  final Color color;
  final Color backgroundColor;
}

/// نموذج مهمة طالب العلم (دون خانة مهام منتهية: عند الإنهاء تُحذف ويُعرض ملخص عدد الأيام)
class TaskModel {
  const TaskModel({
    required this.id,
    required this.title,
    required this.priority,
    required this.startDate,
    required this.createdAt,
    required this.updatedAt,
    this.details = '',
  });

  final String id;
  final String title;
  final String details;
  final TaskPriority priority;
  final DateTime startDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  TaskModel copyWith({
    String? id,
    String? title,
    String? details,
    TaskPriority? priority,
    DateTime? startDate,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TaskModel(
      id: id ?? this.id,
      title: title ?? this.title,
      details: details ?? this.details,
      priority: priority ?? this.priority,
      startDate: startDate ?? this.startDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'details': details,
        'priority': priority.name,
        'startDate': startDate.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    return TaskModel(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      details: (json['details'] as String?) ?? '',
      priority: TaskPriority.values.firstWhere(
        (p) => p.name == json['priority'],
        orElse: () => TaskPriority.medium,
      ),
      startDate: DateTime.tryParse(json['startDate'] as String? ?? '') ??
          DateTime.now(),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
