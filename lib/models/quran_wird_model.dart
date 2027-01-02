import '../core/constants/quran_data.dart';

/// اتجاه متابعة القرآن الكريم
enum QuranDirection {
  fromFatihaToNas('من الفاتحة إلى الناس'),
  fromNasToFatiha('من الناس إلى الفاتحة');

  const QuranDirection(this.label);
  final String label;
}

/// وحدة الورد اليومي المرن
enum WirdUnit {
  pages('صفحات', 'صفحة'),
  ayahs('آيات', 'آية'),
  surahs('سور', 'سورة'),
  juz('أجزاء', 'جزء');

  const WirdUnit(this.pluralLabel, this.singularLabel);
  final String pluralLabel;
  final String singularLabel;
}

class QuranWirdLogEntry {
  const QuranWirdLogEntry({
    required this.id,
    required this.summary,
    required this.amount,
    required this.unit,
    required this.direction,
    required this.completedAt,
  });

  final String id;
  final String summary;
  final int amount;
  final WirdUnit unit;
  final QuranDirection direction;
  final DateTime completedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'summary': summary,
        'amount': amount,
        'unit': unit.name,
        'direction': direction.name,
        'completedAt': completedAt.toIso8601String(),
      };

  factory QuranWirdLogEntry.fromJson(Map<String, dynamic> json) {
    return QuranWirdLogEntry(
      id: json['id'] as String,
      summary: (json['summary'] as String?) ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 1,
      unit: WirdUnit.values.firstWhere(
        (u) => u.name == json['unit'],
        orElse: () => WirdUnit.pages,
      ),
      direction: QuranDirection.values.firstWhere(
        (d) => d.name == json['direction'],
        orElse: () => QuranDirection.fromFatihaToNas,
      ),
      completedAt: DateTime.tryParse(json['completedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class QuranTrackerState {
  const QuranTrackerState({
    this.direction = QuranDirection.fromFatihaToNas,
    this.unit = WirdUnit.pages,
    this.dailyTarget = 5,
    this.customWirdNote = '',
    this.currentPage = 1,
    this.currentSurah = 1,
    this.currentAyah = 1,
    this.currentJuz = 1,
    this.completedKhatmahs = 0,
    this.logs = const [],
    required this.updatedAt,
  });

  final QuranDirection direction;
  final WirdUnit unit;
  final int dailyTarget;
  final String customWirdNote;
  final int currentPage;
  final int currentSurah;
  final int currentAyah;
  final int currentJuz;
  final int completedKhatmahs;
  final List<QuranWirdLogEntry> logs;
  final DateTime updatedAt;

  QuranTrackerState copyWith({
    QuranDirection? direction,
    WirdUnit? unit,
    int? dailyTarget,
    String? customWirdNote,
    int? currentPage,
    int? currentSurah,
    int? currentAyah,
    int? currentJuz,
    int? completedKhatmahs,
    List<QuranWirdLogEntry>? logs,
    DateTime? updatedAt,
  }) {
    return QuranTrackerState(
      direction: direction ?? this.direction,
      unit: unit ?? this.unit,
      dailyTarget: (dailyTarget ?? this.dailyTarget).clamp(1, 604),
      customWirdNote: customWirdNote ?? this.customWirdNote,
      currentPage: (currentPage ?? this.currentPage).clamp(1, 604),
      currentSurah: (currentSurah ?? this.currentSurah).clamp(1, 114),
      currentAyah: (currentAyah ?? this.currentAyah).clamp(1, 286),
      currentJuz: (currentJuz ?? this.currentJuz).clamp(1, 30),
      completedKhatmahs: completedKhatmahs ?? this.completedKhatmahs,
      logs: logs ?? this.logs,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// نسبة التقدم الإجمالية بحسب الاتجاه المختار
  double get overallProgress {
    switch (unit) {
      case WirdUnit.pages:
        return direction == QuranDirection.fromFatihaToNas
            ? ((currentPage - 1) / 604).clamp(0.0, 1.0)
            : ((604 - currentPage) / 604).clamp(0.0, 1.0);
      case WirdUnit.surahs:
        return direction == QuranDirection.fromFatihaToNas
            ? ((currentSurah - 1) / 114).clamp(0.0, 1.0)
            : ((114 - currentSurah) / 114).clamp(0.0, 1.0);
      case WirdUnit.juz:
        return direction == QuranDirection.fromFatihaToNas
            ? ((currentJuz - 1) / 30).clamp(0.0, 1.0)
            : ((30 - currentJuz) / 30).clamp(0.0, 1.0);
      case WirdUnit.ayahs:
        final index = QuranData.readingIndex(
          currentSurah,
          currentAyah,
          reverse: direction == QuranDirection.fromNasToFatiha,
        );
        return ((index - 1) / QuranData.totalAyahs).clamp(0.0, 1.0);
    }
  }

  Map<String, dynamic> toJson() => {
        'direction': direction.name,
        'unit': unit.name,
        'dailyTarget': dailyTarget,
        'customWirdNote': customWirdNote,
        'currentPage': currentPage,
        'currentSurah': currentSurah,
        'currentAyah': currentAyah,
        'currentJuz': currentJuz,
        'completedKhatmahs': completedKhatmahs,
        'logs': logs.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory QuranTrackerState.fromJson(Map<String, dynamic> json) {
    final rawLogs = (json['logs'] as List<dynamic>?) ?? const [];
    return QuranTrackerState(
      direction: QuranDirection.values.firstWhere(
        (d) => d.name == json['direction'],
        orElse: () => QuranDirection.fromFatihaToNas,
      ),
      unit: WirdUnit.values.firstWhere(
        (u) => u.name == json['unit'],
        orElse: () => WirdUnit.pages,
      ),
      dailyTarget: ((json['dailyTarget'] as num?)?.toInt() ?? 5).clamp(1, 604),
      customWirdNote: (json['customWirdNote'] as String?) ?? '',
      currentPage: ((json['currentPage'] as num?)?.toInt() ?? 1).clamp(1, 604),
      currentSurah: ((json['currentSurah'] as num?)?.toInt() ?? 1).clamp(1, 114),
      currentAyah: ((json['currentAyah'] as num?)?.toInt() ?? 1).clamp(1, 286),
      currentJuz: ((json['currentJuz'] as num?)?.toInt() ?? 1).clamp(1, 30),
      completedKhatmahs: (json['completedKhatmahs'] as num?)?.toInt() ?? 0,
      logs: rawLogs
          .whereType<Map<String, dynamic>>()
          .map(QuranWirdLogEntry.fromJson)
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
