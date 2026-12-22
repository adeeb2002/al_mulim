import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';

/// محرر نصوص عربي داعم للتشكيل الكامل دون تداخل أو كسر في الحركات عند النسخ واللصق
class TashkeelTextField extends StatelessWidget {
  const TashkeelTextField({
    super.key,
    required this.controller,
    this.hintText,
    this.labelText,
    this.minLines = 1,
    this.maxLines,
    this.expands = false,
    this.fontSize = 18.0,
    this.lineHeight = 2.05,
    this.textColor = AppConstants.inkColor,
    this.fillColor,
    this.borderless = false,
    this.autofocus = false,
    this.onChanged,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String? hintText;
  final String? labelText;
  final int? minLines;
  final int? maxLines;
  final bool expands;
  final double fontSize;
  final double lineHeight;
  final Color textColor;
  final Color? fillColor;
  final bool borderless;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    // إعدادات StrutStyle و TextStyle تضمن بقاء الحركات (الفتحة/الضمة/الكسرة/الشدة/التنوين)
    // فوق وتحت الحروف بمساحة تنفس واضحة دون قص أو تداخل.
    final textStyle = TextStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: fontSize,
      height: lineHeight,
      color: textColor,
      leadingDistribution: TextLeadingDistribution.even,
      // عدم تحديد letterSpacing نهائياً لمنع تقطع الحروف العربية أو انزياح التشكيل
    );

    final strutStyle = StrutStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: fontSize,
      height: lineHeight,
      forceStrutHeight: false,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: TextField(
        controller: controller,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
        autofocus: autofocus,
        expands: expands,
        minLines: expands ? null : minLines,
        maxLines: expands ? null : maxLines,
        keyboardType: TextInputType.multiline,
        textInputAction: textInputAction,
        // تعطيل التصحيح التلقائي حتى لا يبدّل الكلمات المشكولة أو يحذف حركاتها عند اللصق
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        style: textStyle,
        strutStyle: strutStyle,
        cursorColor: AppConstants.primaryColor,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hintText,
          labelText: labelText,
          alignLabelWithHint: true,
          filled: fillColor != null || !borderless,
          fillColor: fillColor ??
              (borderless ? Colors.transparent : AppConstants.surfaceSubtle),
          border: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppConstants.borderColor),
                ),
          enabledBorder: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppConstants.borderColor),
                ),
          focusedBorder: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppConstants.primaryColor,
                    width: 1.4,
                  ),
                ),
          contentPadding: borderless
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }
}
