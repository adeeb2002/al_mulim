/// رياضة قلبية: عمل يُواظَب عليه عدداً من الأيام
class HeartExerciseModel {
  const HeartExerciseModel({
    required this.id,
    required this.title,
    required this.targetDays,
    required this.createdAt,
    required this.updatedAt,
    this.doneDates = const [],
    this.completedAt,
  });

  final String id;
  final String title;
  final int targetDays;

  /// الأيام المسجّلة بصيغة yyyy-MM-dd
  final List<String> doneDates;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  bool get isCompleted => completedAt != null;
  int get doneDays => doneDates.length;
  int get remainingDays => (targetDays - doneDays).clamp(0, targetDays);
  double get progress => (doneDays / targetDays).clamp(0.0, 1.0);

  HeartExerciseModel copyWith({
    List<String>? doneDates,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompleted = false,
  }) =>
      HeartExerciseModel(
        id: id,
        title: title,
        targetDays: targetDays,
        createdAt: createdAt,
        doneDates: doneDates ?? this.doneDates,
        updatedAt: updatedAt ?? this.updatedAt,
        completedAt: clearCompleted ? null : completedAt ?? this.completedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDays': targetDays,
        'doneDates': doneDates,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
      };

  factory HeartExerciseModel.fromJson(Map<String, dynamic> json) {
    DateTime date(String key) =>
        DateTime.tryParse(json[key] as String? ?? '') ?? DateTime.now();
    final target = (json['targetDays'] as num?)?.toInt() ?? 40;
    return HeartExerciseModel(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      targetDays: target < 1 ? 1 : target,
      doneDates: ((json['doneDates'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(),
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
      completedAt: DateTime.tryParse(json['completedAt'] as String? ?? ''),
    );
  }
}
