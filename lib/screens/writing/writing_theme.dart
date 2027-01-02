/// ثوابت وأدوات مساعدة مشتركة بين «المستندات» و«التصميم»:
/// خطوط مضمّنة محلياً، ألوان، فواصل زخرفية متجهة (لتجنب المربعات الفارغة □)،
/// وأنماط نصوص قابلة للحفظ محلياً.
library;

import 'package:flutter/material.dart';

/// الخطوط العربية المضمّنة محلياً داخل التطبيق (تعمل 100% دون إنترنت)
const Map<String, String> bundledArabicFonts = {
  'NotoNaskhArabic': 'النسخ (Noto)',
  'Amiri': 'الأميري (تراثي)',
  'ArefRuqaa': 'الرقعة',
  'ReemKufi': 'الكوفي',
};

/// ألوان النصوص الأساسية + ألوان الهوية الإسلامية
const List<Color> studioTextColors = [
  Color(0xFF1A2220), // حبر داكن
  Color(0xFF1B5E4A), // أخضر المُلِمّ
  Color(0xFF124234), // أخضر عميق
  Color(0xFF8B1E1E), // عنابي
  Color(0xFF1F5C99), // أزرق علمي
  Color(0xFF8A6D1D), // ذهبي داكن
  Color(0xFF5C4327), // بني تراثي
  Color(0xFF4A3B5C), // بنفسجي هادئ
  Color(0xFF5D6A65), // رمادي
  Color(0xFFFFFFFF), // أبيض
];

/// ألوان التظليل الخلفي للنص
const List<Color> studioHighlightColors = [
  Color(0xFFFFF59D), // أصفر هادئ
  Color(0xFFC8E6C9), // أخضر فاتح
  Color(0xFFBBDEFB), // أزرق فاتح
  Color(0xFFFFE0B2), // برتقالي فاتح
  Color(0xFFF8BBD0), // وردي فاتح
  Color(0xFFE1BEE7), // بنفسجي فاتح
  Color(0xFFE0F2F1), // نعناعي
];

/// ألوان الورق والخلفيات للتصميم
const List<int> studioPaperColors = [
  0xFFFFFFFF, // أبيض نقي
  0xFFFBF5E6, // كريمي دافئ
  0xFFEEF6F2, // أخضر شاحب
  0xFFFCEFEF, // وردي شاحب
  0xFFEFF3FA, // أزرق شاحب
  0xFFF5F0E6, // رق قديم
  0xFF123D30, // داكن فاخر
  0xFF1C2422, // ليلي
];

/// نصوص بديلة آمنة لمحارف الزخرفة الخاصة (تمنع ظهور مربعات فارغة □)
const Map<String, String> safeHonorificMap = {
  '\uFDFA': 'صلى الله عليه وسلم',
  '\uFD40': 'رحمه الله',
  '\uFD41': 'رضي الله عنه',
  '\uFD42': 'رضي الله عنها',
  '\uFD43': 'رضي الله عنهم',
  '\uFD44': 'رضي الله عنهما',
  '\uFD47': 'عليه السلام',
  '\uFD4F': 'رحمهم الله',
};

/// أنماط الفواصل الزخرفية المرسومة متجهياً (لا تعتمد على محارف Unicode قد تكون ناقصة)
const Map<String, String> vectorDividerStyles = {
  'diamond': 'معيّن إسلامي',
  'double': 'خط مزدوج',
  'ornament': 'زخرفة ثلاثية',
  'wave': 'خط متموج',
  'simple': 'خط بسيط',
  'dots': 'نقاط متدرجة',
};

/// فاصل زخرفي مرسوم بـ CustomPainter — يضمن عدم ظهور مربعات فارغة على أي جهاز
class VectorDivider extends StatelessWidget {
  const VectorDivider({
    super.key,
    this.style = 'diamond',
    this.color = const Color(0xFF1B5E4A),
    this.height = 24,
    this.strokeWidth = 1.4,
  });

  final String style;
  final Color color;
  final double height;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _VectorDividerPainter(
          style: style,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _VectorDividerPainter extends CustomPainter {
  const _VectorDividerPainter({
    required this.style,
    required this.color,
    required this.strokeWidth,
  });

  final String style;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final cx = size.width / 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (style) {
      case 'double':
        canvas
          ..drawLine(Offset(12, cy - 2.5), Offset(size.width - 12, cy - 2.5), paint)
          ..drawLine(Offset(12, cy + 2.5), Offset(size.width - 12, cy + 2.5), paint);
      case 'dots':
        for (var i = -3; i <= 3; i++) {
          final r = i == 0 ? 3.5 : (3.2 - i.abs() * 0.6).clamp(1.2, 3.5);
          canvas.drawCircle(Offset(cx + i * 16, cy), r, fill);
        }
      case 'ornament':
        canvas
          ..drawLine(Offset(12, cy), Offset(cx - 26, cy), paint)
          ..drawLine(Offset(cx + 26, cy), Offset(size.width - 12, cy), paint);
        for (final dx in const [-16.0, 0.0, 16.0]) {
          final r = dx == 0 ? 5.5 : 3.2;
          final path = Path()
            ..moveTo(cx + dx, cy - r)
            ..lineTo(cx + dx + r, cy)
            ..lineTo(cx + dx, cy + r)
            ..lineTo(cx + dx - r, cy)
            ..close();
          canvas.drawPath(path, dx == 0 ? fill : paint);
        }
      case 'wave':
        final path = Path()..moveTo(12, cy);
        const step = 16.0;
        for (var x = 12.0; x < size.width - 12; x += step) {
          path.quadraticBezierTo(x + step / 4, cy - 4, x + step / 2, cy);
          path.quadraticBezierTo(x + step * 3 / 4, cy + 4, x + step, cy);
        }
        canvas.drawPath(path, paint);
      case 'simple':
        canvas.drawLine(Offset(12, cy), Offset(size.width - 12, cy), paint);
      default: // diamond
        canvas
          ..drawLine(Offset(12, cy), Offset(cx - 14, cy), paint)
          ..drawLine(Offset(cx + 14, cy), Offset(size.width - 12, cy), paint);
        final path = Path()
          ..moveTo(cx, cy - 6)
          ..lineTo(cx + 6, cy)
          ..lineTo(cx, cy + 6)
          ..lineTo(cx - 6, cy)
          ..close();
        canvas.drawPath(path, fill);
        canvas
          ..drawCircle(Offset(cx - 11, cy), 1.8, fill)
          ..drawCircle(Offset(cx + 11, cy), 1.8, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _VectorDividerPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// تحويل رمز اللون إلى نص hex صالح لـ Quill (#RRGGBB)
String colorToHex(Color c) {
  final r = ((c.r * 255).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  final g = ((c.g * 255).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  final b = ((c.b * 255).round() & 0xFF).toRadixString(16).padLeft(2, '0');
  return '#$r$g$b'.toUpperCase();
}

/// نافذة اختيار لون بسيطة
Future<Color?> pickStudioColor(
  BuildContext context, {
  required String title,
  required List<Color> colors,
  bool allowClear = true,
}) {
  return showDialog<Color?>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final color in colors)
            InkWell(
              onTap: () => Navigator.pop(ctx, color),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black26),
                ),
              ),
            ),
        ],
      ),
      actions: [
        if (allowClear)
          TextButton(
            onPressed: () => Navigator.pop(ctx, Colors.transparent),
            child: const Text('إزالة اللون'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إلغاء'),
        ),
      ],
    ),
  );
}
