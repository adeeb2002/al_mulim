import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../models/reader_settings_model.dart';

/// لوحة إعدادات القراءة المستوحاة من تطبيق (Moon+ Reader)
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.settings,
    required this.isTextBook,
    required this.onChanged,
  });

  final ReaderSettingsModel settings;
  final bool isTextBook;
  final ValueChanged<ReaderSettingsModel> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = settings.themeMode.isDark;
    final bg = isDark ? const Color(0xFF1F2429) : AppConstants.pureWhite;
    final fg = isDark ? const Color(0xFFE5EAE7) : AppConstants.inkColor;
    final muted = isDark ? const Color(0xFF9AA5A0) : AppConstants.mutedInkColor;
    final border = isDark ? const Color(0xFF343C44) : AppConstants.borderColor;

    return Material(
      color: bg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: muted.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'إعدادات القراءة',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 16),

                // أوضاع القراءة المريحة للعين
                Text(
                  'وضع القراءة المريح للعين',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final mode in ReaderThemeMode.values)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: InkWell(
                            onTap: () =>
                                onChanged(settings.copyWith(themeMode: mode)),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: mode.backgroundColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: settings.themeMode == mode
                                      ? AppConstants.primaryColor
                                      : border,
                                  width: settings.themeMode == mode ? 2.2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'أ',
                                    style: TextStyle(
                                      fontFamily: AppConstants.fontFamily,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: mode.textColor,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    mode.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: AppConstants.fontFamily,
                                      fontSize: 10.5,
                                      fontWeight: settings.themeMode == mode
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: mode.textColor,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 18),

                // التحكم في السطوع داخل القارئ
                Row(
                  children: [
                    Icon(Icons.brightness_6_outlined, size: 20, color: muted),
                    const SizedBox(width: 8),
                    Text(
                      'السطوع',
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      settings.useSystemBrightness
                          ? 'سطوع الجهاز'
                          : '${(settings.brightness * 100).round()}%',
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 13,
                        color: muted,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.brightness,
                  min: 0.05,
                  max: 1.0,
                  activeColor: AppConstants.primaryColor,
                  onChanged: (v) => onChanged(
                    settings.copyWith(
                      brightness: v,
                      useSystemBrightness: false,
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: settings.useSystemBrightness,
                  activeTrackColor: AppConstants.primaryColor,
                  title: Text(
                    'استخدام سطوع الجهاز',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 14.5,
                      color: fg,
                    ),
                  ),
                  onChanged: (v) =>
                      onChanged(settings.copyWith(useSystemBrightness: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: settings.keepScreenAwake,
                  activeTrackColor: AppConstants.primaryColor,
                  title: Text(
                    'إبقاء الشاشة مضاءة أثناء القراءة',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 14.5,
                      color: fg,
                    ),
                  ),
                  onChanged: (v) =>
                      onChanged(settings.copyWith(keepScreenAwake: v)),
                ),

                if (isTextBook) ...[
                  const SizedBox(height: 8),
                  // حجم خط النسخ للكتب النصية
                  Row(
                    children: [
                      Icon(Icons.text_fields_rounded, size: 20, color: muted),
                      const SizedBox(width: 8),
                      Text(
                        'حجم الخط',
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${settings.fontSize.round()}',
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 13,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.fontSize,
                    min: 14,
                    max: 34,
                    divisions: 20,
                    activeColor: AppConstants.primaryColor,
                    onChanged: (v) =>
                        onChanged(settings.copyWith(fontSize: v)),
                  ),

                  // تباعد الأسطر للحفاظ على وضوح التشكيل
                  Row(
                    children: [
                      Icon(Icons.format_line_spacing_rounded,
                          size: 20, color: muted),
                      const SizedBox(width: 8),
                      Text(
                        'تباعد الأسطر',
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        settings.lineHeight.toStringAsFixed(1),
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 13,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.lineHeight,
                    min: 1.5,
                    max: 2.8,
                    divisions: 13,
                    activeColor: AppConstants.primaryColor,
                    onChanged: (v) =>
                        onChanged(settings.copyWith(lineHeight: v)),
                  ),

                  // الهوامش الجانبية
                  Row(
                    children: [
                      Icon(Icons.padding_rounded, size: 20, color: muted),
                      const SizedBox(width: 8),
                      Text(
                        'الهوامش الجانبية',
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${settings.horizontalPadding.round()}',
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 13,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.horizontalPadding,
                    min: 12,
                    max: 48,
                    divisions: 12,
                    activeColor: AppConstants.primaryColor,
                    onChanged: (v) =>
                        onChanged(settings.copyWith(horizontalPadding: v)),
                  ),
                ],

                const SizedBox(height: 6),
                Divider(color: border),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: settings.horizontalScroll,
                  activeTrackColor: AppConstants.primaryColor,
                  title: Text(
                    isTextBook ? 'تقليب الصفحات أفقياً' : 'تمرير الصفحات أفقياً',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  subtitle: Text(
                    isTextBook
                        ? 'اسحب يميناً ويساراً كصفحات الكتاب'
                        : 'ترتيب صفحات PDF جنباً إلى جنب',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 12,
                      color: muted,
                    ),
                  ),
                  onChanged: (v) =>
                      onChanged(settings.copyWith(horizontalScroll: v)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
