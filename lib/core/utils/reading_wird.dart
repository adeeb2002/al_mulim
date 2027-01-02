/// حساب ورد القراءة: {daily, total?, start, pausedOn?, pausedDays}
/// التواريخ بصيغة yyyy-MM-dd.
library;

DateTime _day(String key) {
  final d = DateTime.parse(key);
  return DateTime.utc(d.year, d.month, d.day);
}

int _between(String from, String to) => _day(to).difference(_day(from)).inDays;

/// الأيام المحتسبة منذ البدء (يوم البدء منها)، دون أيام الإيقاف
int wirdActiveDays(Map<String, dynamic> wird, String today) {
  final end = wird['pausedOn'] as String? ?? today;
  final days =
      _between(wird['start'] as String, end) - (wird['pausedDays'] as int? ?? 0) + 1;
  return days < 1 ? 1 : days;
}

/// الصفحة التي تتوقف عندها القراءة اليوم
int wirdStopPage(Map<String, dynamic> wird, String today) {
  final startPage = (wird['startPage'] as int? ?? 1).clamp(1, 1000000);
  final page = startPage + (wird['daily'] as int) * wirdActiveDays(wird, today) - 1;
  final total = wird['total'] as int?;
  return total != null && page > total ? total : page;
}

/// تاريخ الانتهاء المتوقع، أو null إن لم يُعرف عدد الصفحات
DateTime? wirdFinishDate(Map<String, dynamic> wird, String today) {
  final total = wird['total'] as int?;
  if (total == null) return null;
  final startPage = (wird['startPage'] as int? ?? 1).clamp(1, total);
  final remaining = total - startPage + 1;
  final daily = wird['daily'] as int;
  final pausedOn = wird['pausedOn'] as String?;
  final paused = (wird['pausedDays'] as int? ?? 0) +
      (pausedOn == null ? 0 : _between(pausedOn, today));
  return _day(wird['start'] as String)
      .add(Duration(days: (remaining + daily - 1) ~/ daily - 1 + paused));
}

/// الحقول التي تتغير عند الإيقاف أو الاستئناف
Map<String, dynamic> toggleWirdPause(Map<String, dynamic> wird, String today) {
  final pausedOn = wird['pausedOn'] as String?;
  if (pausedOn == null) return {'pausedOn': today};
  return {
    'pausedOn': null,
    'pausedDays': (wird['pausedDays'] as int? ?? 0) + _between(pausedOn, today),
  };
}
