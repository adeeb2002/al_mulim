/// أدوات معالجة النص العربي مع الحفاظ الكامل على التشكيل والحركات دون كسر أو حذف
abstract final class ArabicTextUtils {
  static final RegExp _diacriticsPattern = RegExp(
    r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7\u06E8\u06EA-\u06ED]',
  );

  /// إزالة التشكيل مؤقتاً لأغراض البحث فقط (النص الأصلي المحفوظ يبقى بالتشكيل الكامل)
  static String normalizeForSearch(String input) {
    return input
        .replaceAll(_diacriticsPattern, '')
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .toLowerCase()
        .trim();
  }

  /// نص البحث دون تشكيل مع [origin] لموضع كل حرف منه في النص الأصلي
  static ({String text, List<int> origin}) foldWithOffsets(String input) {
    final text = StringBuffer();
    final origin = <int>[];
    for (var i = 0; i < input.length; i++) {
      final char = input[i].replaceAll(_diacriticsPattern, '');
      if (char.isEmpty) continue;
      text.write(char.replaceAll(RegExp(r'[أإآٱ]'), 'ا'));
      origin.add(i);
    }
    return (text: text.toString(), origin: origin);
  }

  /// مطابقة بحث عربية ذكية تتجاوز اختلاف التشكيل والهمزات
  static bool matchesSearch(String source, String query) {
    if (query.trim().isEmpty) return true;
    return normalizeForSearch(source).contains(normalizeForSearch(query));
  }

  /// تنظيف فواصل الأسطر غير الطبيعية عند اللصق مع الإبقاء التام على الحركات وعلامات الترقيم
  static String preserveTashkeelText(String raw) {
    return raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  /// تقسيم النص إلى صفحات مريحة للقراءة مع احترام الفقرات والأسطر
  static List<String> paginateText(String text, {int charsPerPage = 1100}) {
    final clean = preserveTashkeelText(text).trim();
    if (clean.isEmpty) return [''];
    if (charsPerPage < 200) charsPerPage = 200;

    final paragraphs = clean.split('\n');
    final pages = <String>[];
    final buffer = StringBuffer();

    void flush() {
      final value = buffer.toString().trim();
      if (value.isNotEmpty) pages.add(value);
      buffer.clear();
    }

    for (final p in paragraphs) {
      if (p.trim().isEmpty) {
        if (buffer.isNotEmpty) buffer.writeln();
        continue;
      }

      if (buffer.length + p.length + 1 <= charsPerPage) {
        if (buffer.isNotEmpty) buffer.writeln();
        buffer.write(p);
      } else {
        if (buffer.isNotEmpty) flush();
        if (p.length <= charsPerPage) {
          buffer.write(p);
        } else {
          // تقسيم الفقرة الطويلة عند حدود الكلمات دون قطع أي حركة تشكيل عن حرفها
          final words = p.split(' ');
          for (final word in words) {
            if (buffer.isNotEmpty &&
                buffer.length + word.length + 1 > charsPerPage) {
              flush();
            }
            if (buffer.isNotEmpty) buffer.write(' ');
            buffer.write(word);
          }
        }
      }
    }
    flush();

    return pages.isEmpty ? [''] : pages;
  }

  static final RegExp _whitespace = RegExp(r'\s+');

  /// بداية كل صفحة محسوبة بعدد الأحرف غير الفراغية، فلا تتأثر بطريقة التقسيم
  static List<int> pageStartOffsets(List<String> pages) {
    final starts = <int>[];
    var total = 0;
    for (final page in pages) {
      starts.add(total);
      total += page.replaceAll(_whitespace, '').length;
    }
    return starts;
  }

  /// رقم الصفحة (من 1) التي يقع فيها الموضع
  static int pageForOffset(List<int> starts, int offset) {
    var page = 1;
    for (var i = 1; i < starts.length && starts[i] <= offset; i++) {
      page = i + 1;
    }
    return page;
  }

  /// حساب عدد الكلمات في النص العربي
  static int wordCount(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}
