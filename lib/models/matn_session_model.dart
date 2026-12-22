/// سجل جلسة تكرار متن مكتملة
class MatnSessionModel {
  const MatnSessionModel({
    required this.id,
    required this.matnText,
    required this.targetCount,
    required this.completedAt,
  });

  final String id;
  final String matnText;
  final int targetCount;
  final DateTime completedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'matnText': matnText,
        'targetCount': targetCount,
        'completedAt': completedAt.toIso8601String(),
      };

  factory MatnSessionModel.fromJson(Map<String, dynamic> json) {
    return MatnSessionModel(
      id: json['id'] as String,
      matnText: (json['matnText'] as String?) ?? '',
      targetCount: ((json['targetCount'] as num?)?.toInt() ?? 1).clamp(1, 100000),
      completedAt: DateTime.tryParse(json['completedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// حالة عداد تكرار المتون الحالية
class MatnCounterState {
  const MatnCounterState({
    this.matnText = '',
    this.targetCount = 30,
    this.currentCount = 0,
    this.hapticsEnabled = true,
    this.sessions = const [],
    required this.updatedAt,
  });

  final String matnText;
  final int targetCount;
  final int currentCount;
  final bool hapticsEnabled;
  final List<MatnSessionModel> sessions;
  final DateTime updatedAt;

  MatnCounterState copyWith({
    String? matnText,
    int? targetCount,
    int? currentCount,
    bool? hapticsEnabled,
    List<MatnSessionModel>? sessions,
    DateTime? updatedAt,
  }) {
    return MatnCounterState(
      matnText: matnText ?? this.matnText,
      targetCount: (targetCount ?? this.targetCount).clamp(1, 100000),
      currentCount: (currentCount ?? this.currentCount).clamp(0, 100000),
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      sessions: sessions ?? this.sessions,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'matnText': matnText,
        'targetCount': targetCount,
        'currentCount': currentCount,
        'hapticsEnabled': hapticsEnabled,
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory MatnCounterState.fromJson(Map<String, dynamic> json) {
    final rawSessions = (json['sessions'] as List<dynamic>?) ?? const [];
    return MatnCounterState(
      matnText: (json['matnText'] as String?) ?? '',
      targetCount: ((json['targetCount'] as num?)?.toInt() ?? 30).clamp(1, 100000),
      currentCount: ((json['currentCount'] as num?)?.toInt() ?? 0).clamp(0, 100000),
      hapticsEnabled: (json['hapticsEnabled'] as bool?) ?? true,
      sessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(MatnSessionModel.fromJson)
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
