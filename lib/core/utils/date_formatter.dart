import 'package:hijri/hijri_calendar.dart';

/// تنسيق التاريخ الهجري أولاً يليه الميلادي بالعربية الواضحة
abstract final class DateFormatter {
  static const List<String> _arabicWeekdays = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _gregorianMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> _hijriMonths = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  /// إرجاع التاريخ الهجري أولاً
  static String formatHijri(DateTime date, {bool includeWeekday = true}) {
    final hijri = HijriCalendar.fromDate(date);
    final monthName = _hijriMonths[(hijri.hMonth - 1).clamp(0, 11)];
    final core = '${hijri.hDay} $monthName ${hijri.hYear} هـ';
    if (!includeWeekday) return core;
    final weekday = _arabicWeekdays[(date.weekday - 1).clamp(0, 6)];
    return '$weekday، $core';
  }

  /// إرجاع التاريخ الميلادي
  static String formatGregorian(DateTime date) {
    final monthName = _gregorianMonths[(date.month - 1).clamp(0, 11)];
    return '${date.day} $monthName ${date.year} م';
  }

  /// تنسيق الوقت والتاريخ معاً لسجل الجلسات والملاحظات
  static String formatDateTimeShort(DateTime date) {
    final h = date.hour;
    final period = h >= 12 ? 'م' : 'ص';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    return '${formatHijri(date, includeWeekday: false)} • ${formatGregorian(date)}  $hour12:$minute $period';
  }

  /// تنسيق صيغة الأيام بالعربية السليمة (يوم / يومان / أيام / يوماً)
  static String formatDaysCount(int days) {
    if (days <= 0) return 'اليوم الأول (أقل من يوم)';
    if (days == 1) return 'يوم واحد';
    if (days == 2) return 'يومان';
    if (days >= 3 && days <= 10) return '$days أيام';
    return '$days يوماً';
  }

  /// مفتاح اليوم المحلي yyyy-MM-dd
  static String dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// عدد الأيام من اليوم إلى التاريخ (سالب إن مضى)، دون أثر للتوقيت الصيفي
  static int daysUntil(DateTime target, {DateTime? now}) {
    final current = now ?? DateTime.now();
    return DateTime.utc(target.year, target.month, target.day)
        .difference(DateTime.utc(current.year, current.month, current.day))
        .inDays;
  }

  /// حساب عدد الأيام المنقضية منذ تاريخ البداية (بتصفير الوقت للدقة)
  static int daysSince(DateTime startDate, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final startOnly = DateTime(startDate.year, startDate.month, startDate.day);
    final todayOnly = DateTime(current.year, current.month, current.day);
    final diff = todayOnly.difference(startOnly).inDays;
    return diff < 0 ? 0 : diff;
  }
}
