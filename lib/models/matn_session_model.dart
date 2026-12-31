import 'package:flutter/material.dart' show DateUtils;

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

/// مرة إتمام لتكرار ورد
typedef MatnRepetition = ({DateTime at, int count});

/// ورد حفظ: نصه ومرفقه (صورة أو PDF) وسجل تكراره المتراكم
class MatnWird {
  const MatnWird({
    required this.id,
    required this.number,
    required this.text,
    required this.createdAt,
    this.attachment,
    this.isPdf = false,
    this.repetitions = const [],
  });

  final String id;
  final int number;
  final String text;
  final DateTime createdAt;

  /// اسم الملف داخل مجلد مرفقات المتون (على هذا الجهاز)
  final String? attachment;
  final bool isPdf;
  final List<MatnRepetition> repetitions;

  int get total => repetitions.fold(0, (sum, r) => sum + r.count);

  bool doneOn(DateTime day) =>
      repetitions.any((r) => DateUtils.isSameDay(r.at, day));

  MatnWird addRepetition(MatnRepetition r) => MatnWird(
        id: id,
        number: number,
        text: text,
        createdAt: createdAt,
        attachment: attachment,
        isPdf: isPdf,
        repetitions: [...repetitions, r],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'attachment': attachment,
        'isPdf': isPdf,
        'repetitions': [
          for (final r in repetitions)
            {'at': r.at.toIso8601String(), 'count': r.count},
        ],
      };

  factory MatnWird.fromJson(Map<String, dynamic> json) => MatnWird(
        id: json['id'] as String,
        number: (json['number'] as num?)?.toInt() ?? 1,
        text: (json['text'] as String?) ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        attachment: json['attachment'] as String?,
        isPdf: (json['isPdf'] as bool?) ?? false,
        repetitions: [
          for (final r in ((json['repetitions'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>())
            (
              at: DateTime.tryParse(r['at'] as String? ?? '') ?? DateTime.now(),
              count: (r['count'] as num?)?.toInt() ?? 0,
            ),
        ],
      );
}

/// حالة عداد تكرار المتون الحالية
class MatnCounterState {
  const MatnCounterState({
    this.matnText = '',
    this.targetCount = 30,
    this.currentCount = 0,
    this.hapticsEnabled = true,
    this.sessions = const [],
    this.wirds = const [],
    this.activeWirdId,
    this.reviewAll = false,
    required this.updatedAt,
  });

  final String matnText;
  final int targetCount;
  final int currentCount;
  final bool hapticsEnabled;
  final List<MatnSessionModel> sessions;
  final DateTime updatedAt;

  /// أوراد الحفظ بترتيب إضافتها
  final List<MatnWird> wirds;
  final String? activeWirdId;
  final bool reviewAll;

  /// تسلسل اليوم: مراجعة الأوراد السابقة (آخر وردين أو كلها) ثم الجديد.
  /// القيمة الثانية true للمراجعة.
  List<(MatnWird, bool)> todaySequence(DateTime now) {
    final today = DateUtils.dateOnly(now);
    final earlier =
        wirds.where((w) => w.createdAt.isBefore(today)).toList();
    final review = reviewAll || earlier.length <= 2
        ? earlier
        : earlier.sublist(earlier.length - 2);
    return [
      for (final w in review) (w, true),
      for (final w in wirds)
        if (!w.createdAt.isBefore(today)) (w, false),
    ];
  }

  MatnCounterState copyWith({
    String? matnText,
    int? targetCount,
    int? currentCount,
    bool? hapticsEnabled,
    List<MatnSessionModel>? sessions,
    List<MatnWird>? wirds,
    String? activeWirdId,
    bool clearActiveWird = false,
    bool? reviewAll,
    DateTime? updatedAt,
  }) {
    return MatnCounterState(
      matnText: matnText ?? this.matnText,
      targetCount: (targetCount ?? this.targetCount).clamp(1, 100000),
      currentCount: (currentCount ?? this.currentCount).clamp(0, 100000),
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      sessions: sessions ?? this.sessions,
      wirds: wirds ?? this.wirds,
      activeWirdId:
          clearActiveWird ? null : activeWirdId ?? this.activeWirdId,
      reviewAll: reviewAll ?? this.reviewAll,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'matnText': matnText,
        'targetCount': targetCount,
        'currentCount': currentCount,
        'hapticsEnabled': hapticsEnabled,
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'wirds': wirds.map((w) => w.toJson()).toList(),
        'activeWirdId': activeWirdId,
        'reviewAll': reviewAll,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory MatnCounterState.fromJson(Map<String, dynamic> json) {
    final rawSessions = (json['sessions'] as List<dynamic>?) ?? const [];
    return MatnCounterState(
      matnText: (json['matnText'] as String?) ?? '',
      targetCount: ((json['targetCount'] as num?)?.toInt() ?? 30).clamp(1, 100000),
      currentCount: ((json['currentCount'] as num?)?.toInt() ?? 0).clamp(0, 100000),
      hapticsEnabled: (json['hapticsEnabled'] as bool?) ?? true,
      wirds: ((json['wirds'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MatnWird.fromJson)
          .toList(),
      activeWirdId: json['activeWirdId'] as String?,
      reviewAll: (json['reviewAll'] as bool?) ?? false,
      sessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(MatnSessionModel.fromJson)
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
