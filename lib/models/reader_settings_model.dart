import 'package:flutter/material.dart';

/// أوضاع القراءة المريحة للعين (مستوحاة من Moon+ Reader)
enum ReaderThemeMode {
  day(
    label: 'أبيض نقي',
    backgroundColor: Color(0xFFFFFFFF),
    textColor: Color(0xFF1B201E),
    barColor: Color(0xF5FFFFFF),
    tintColor: Colors.transparent,
  ),
  sepia(
    label: 'ورقي دافئ',
    backgroundColor: Color(0xFFF6EEDB),
    textColor: Color(0xFF3E301F),
    barColor: Color(0xF5EFE3C6),
    tintColor: Color(0x1EE6C587),
  ),
  eyeCare(
    label: 'مريح للعين',
    backgroundColor: Color(0xFFE7F0E4),
    textColor: Color(0xFF1E2D1F),
    barColor: Color(0xF5DBE7D6),
    tintColor: Color(0x1A9CC29B),
  ),
  night(
    label: 'ليلي',
    backgroundColor: Color(0xFF14171A),
    textColor: Color(0xFFDADFD9),
    barColor: Color(0xF21E2328),
    tintColor: Color(0x00000000),
  );

  const ReaderThemeMode({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    required this.barColor,
    required this.tintColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final Color barColor;
  final Color tintColor;

  bool get isDark => this == ReaderThemeMode.night;
}

class ReaderSettingsModel {
  const ReaderSettingsModel({
    this.themeMode = ReaderThemeMode.day,
    this.brightness = 1.0,
    this.useSystemBrightness = true,
    this.fontSize = 20.0,
    this.lineHeight = 2.0,
    this.horizontalPadding = 22.0,
    this.keepScreenAwake = true,
    this.horizontalScroll = false,
    this.openLastBook = false,
    this.lastBookId,
  });

  final ReaderThemeMode themeMode;

  /// سطوع الشاشة داخل القارئ من 0.05 إلى 1.0
  final double brightness;

  /// ترك السطوع كما ضبطه المستخدم في الجهاز
  final bool useSystemBrightness;
  final double fontSize;
  final double lineHeight;
  final double horizontalPadding;
  final bool keepScreenAwake;
  final bool horizontalScroll;

  /// فتح آخر كتاب تلقائياً عند دخول التطبيق
  final bool openLastBook;
  final String? lastBookId;

  ReaderSettingsModel copyWith({
    bool? openLastBook,
    String? lastBookId,
    ReaderThemeMode? themeMode,
    double? brightness,
    bool? useSystemBrightness,
    double? fontSize,
    double? lineHeight,
    double? horizontalPadding,
    bool? keepScreenAwake,
    bool? horizontalScroll,
  }) {
    return ReaderSettingsModel(
      themeMode: themeMode ?? this.themeMode,
      brightness: (brightness ?? this.brightness).clamp(0.05, 1.0),
      useSystemBrightness: useSystemBrightness ?? this.useSystemBrightness,
      fontSize: (fontSize ?? this.fontSize).clamp(14.0, 34.0),
      lineHeight: (lineHeight ?? this.lineHeight).clamp(1.5, 2.8),
      horizontalPadding: (horizontalPadding ?? this.horizontalPadding).clamp(12.0, 48.0),
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      horizontalScroll: horizontalScroll ?? this.horizontalScroll,
      openLastBook: openLastBook ?? this.openLastBook,
      lastBookId: lastBookId ?? this.lastBookId,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'brightness': brightness,
        'useSystemBrightness': useSystemBrightness,
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'horizontalPadding': horizontalPadding,
        'keepScreenAwake': keepScreenAwake,
        'horizontalScroll': horizontalScroll,
        'openLastBook': openLastBook,
        'lastBookId': lastBookId,
      };

  factory ReaderSettingsModel.fromJson(Map<String, dynamic> json) {
    return ReaderSettingsModel(
      themeMode: ReaderThemeMode.values.firstWhere(
        (m) => m.name == json['themeMode'],
        orElse: () => ReaderThemeMode.day,
      ),
      brightness: ((json['brightness'] as num?)?.toDouble() ?? 1.0).clamp(0.05, 1.0),
      useSystemBrightness: (json['useSystemBrightness'] as bool?) ?? true,
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 20.0).clamp(14.0, 34.0),
      lineHeight: ((json['lineHeight'] as num?)?.toDouble() ?? 2.0).clamp(1.5, 2.8),
      horizontalPadding:
          ((json['horizontalPadding'] as num?)?.toDouble() ?? 22.0).clamp(12.0, 48.0),
      keepScreenAwake: (json['keepScreenAwake'] as bool?) ?? true,
      horizontalScroll: (json['horizontalScroll'] as bool?) ?? false,
      openLastBook: (json['openLastBook'] as bool?) ?? false,
      lastBookId: json['lastBookId'] as String?,
    );
  }
}
