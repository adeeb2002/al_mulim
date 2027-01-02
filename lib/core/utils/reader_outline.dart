/// قراءة بنية نص الكتاب: العناوين والحواشي.
library;

typedef Heading = ({int page, int level, String title});

final RegExp _markHeading = RegExp(r'^(#{1,2}) +(.+)$');
// «— تمهيد —» عنوان فرعي، أما «— 12 —» ففاصل ترقيم
final RegExp _dashHeading = RegExp(r'^\s*—\s*([^—\d٠-٩]+?)\s*—\s*$');
final RegExp _bulletHeading = RegExp(r'^\s*•\s*(.{1,60}):\s*$');
const String _notesTitle = '## الحواشي';
final RegExp _note = RegExp(r'^\((\d+)\) (.*)$');

/// مستوى السطر إن كان عنواناً ونصه المعروض
({int level, String title})? headingOf(String line) {
  final mark = _markHeading.firstMatch(line);
  if (mark != null) return (level: mark[1]!.length, title: mark[2]!);
  if (_dashHeading.hasMatch(line)) return (level: 2, title: line.trim());
  if (_bulletHeading.hasMatch(line)) return (level: 3, title: line.trim());
  return null;
}

/// فهرس العناوين الرئيسة والفرعية مع صفحاتها (من 1)
List<Heading> outlineOf(List<String> pages) => [
      for (var i = 0; i < pages.length; i++)
        for (final line in pages[i].split('\n'))
          if (headingOf(line) case final h? when h.level < 3)
            (page: i + 1, level: h.level, title: h.title.replaceAll('—', '').trim()),
    ];

/// مسار الموضع: «الباب › الفصل»
String breadcrumbOf(List<Heading> outline, int page) {
  String? chapter;
  String? section;
  for (final h in outline) {
    if (h.page > page) break;
    if (h.level == 1) {
      chapter = h.title;
      section = null;
    } else {
      section = h.title;
    }
  }
  final path = [?chapter, ?section];
  return path.isEmpty ? 'مقدمة' : path.join(' › ');
}

/// يفصل قسم «## الحواشي» الأخير لتُعرض كل حاشية أسفل صفحتها.
/// يبقى النص كما هو إن لم تكن كل حاشية مشاراً إليها، حتى لا يختفي شيء.
(String, Map<int, String>) splitFootnotes(String text) {
  final at = text.lastIndexOf(_notesTitle);
  if (at < 0) return (text, const {});
  final body = text.substring(0, at);
  final notes = <int, String>{};
  for (final line in text.substring(at + _notesTitle.length).split('\n')) {
    if (line.trim().isEmpty) continue;
    final m = _note.firstMatch(line.trim());
    if (m == null) return (text, const {});
    notes[int.parse(m[1]!)] = m[2]!;
  }
  if (notes.keys.any((n) => !body.contains('($n)'))) return (text, const {});
  return (body.trimRight(), notes);
}

/// أرقام الحواشي المشار إليها في الصفحة
List<int> notesOnPage(String page, Map<int, String> notes) => [
      for (final n in notes.keys)
        if (page.contains('($n)')) n,
    ];

/// دلالة المقطع في نص الكتاب
enum Tone { quran, hadith, number }

/// نمط يتجاوز التشكيل بين الحروف واختلاف الألف
String _loose(String phrase) => phrase
    .split('')
    .map((c) => switch (c) {
          ' ' => r'\s+',
          'ا' => r'[اأإآٱ][\u064B-\u065F\u0670]*',
          _ => '$c[\u064B-\u065F\u0670\u0640]*',
        })
    .join();

final RegExp _quran = RegExp(
  r'[\uFD3E\uFD3F][^\uFD3E\uFD3F]*[\uFD3E\uFD3F]|\{[^{}]*\}',
);

// shortcut: كلام النبي ﷺ يُعرف بقرينة تسبقه في السطر نفسه ثم علامتَي تنصيص،
// فما خلا من إحداهما لا يُلوَّن
final RegExp _hadith = RegExp(
  '(?:\uFDFA|${[
    'قال رسول الله',
    'قال النبي',
    'يقول رسول الله',
    'سمعت رسول الله',
    'صلى الله عليه وسلم',
  ].map(_loose).join('|')})'
  r'[^\n«“"(]{0,80}(«[^»]*»|“[^”]*”|"[^"\n]*"|\(\([^\n]*?\)\))',
);

final RegExp _numbered = RegExp(
  r'^[ \t]*(\(?[0-9٠-٩]{1,3}\)?[ \t]*[-–.):ـ])',
  multiLine: true,
);

List<(int, int, Tone)> tonesOf(String text) => [
      for (final m in _quran.allMatches(text)) (m.start, m.end, Tone.quran),
      for (final m in _hadith.allMatches(text))
        (m.end - m[1]!.length, m.end, Tone.hadith),
      for (final m in _numbered.allMatches(text))
        (m.end - m[1]!.length, m.end, Tone.number),
    ];

final RegExp _space = RegExp(r'\s');

int inkLength(String s) => s.replaceAll(_space, '').length;

/// موضع التظليل المحفوظ داخل الصفحة: أقرب ورود لنصه إلى موضعه
/// (عدد الأحرف غير الفراغية قبله من أول الكتاب)
(int, int)? locateMark(String page, int pageStart, String text, int at) {
  if (text.isEmpty) return null;
  (int, int)? best;
  var distance = 1 << 30;
  for (final m in text.allMatches(page)) {
    final d = (pageStart + inkLength(page.substring(0, m.start)) - at).abs();
    if (d < distance) {
      distance = d;
      best = (m.start, m.end);
    }
  }
  return best;
}
