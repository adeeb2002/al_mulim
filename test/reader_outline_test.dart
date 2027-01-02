import 'package:al_mulim/core/utils/reader_outline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الفهرس ومسار الموضع وفصل الحواشي', () {
    final outline = outlineOf([
      'تمهيد بلا عنوان',
      '# الطهارة\n— 3 —',
      '— فصل في المياه —\nنص',
    ]);
    expect(outline.length, 2);
    expect(breadcrumbOf(outline, 1), 'مقدمة');
    expect(breadcrumbOf(outline, 3), 'الطهارة › فصل في المياه');

    final (body, notes) = splitFootnotes('متن (1)\n\n## الحواشي\n(1) شرح');
    expect(body, 'متن (1)');
    expect(notes, {1: 'شرح'});
    expect(notesOnPage(body, notes), [1]);

    // حاشية بلا إشارة: لا يُحذف شيء
    const orphan = 'متن\n## الحواشي\n(1) شرح';
    expect(splitFootnotes(orphan).$1, orphan);
  });

  test('تمييز الآيات وكلام النبي ﷺ والمرقّم، وموضع التظليل', () {
    const text = '1- قَالَ رَسُولُ اللهِ: «إنما الأعمال بالنيات»\nقال ﴿الحمد لله﴾ و«قول عادي»';
    final found = [
      for (final (a, b, tone) in tonesOf(text)) (text.substring(a, b), tone),
    ];
    expect(found, [
      ('﴿الحمد لله﴾', Tone.quran),
      ('«إنما الأعمال بالنيات»', Tone.hadith),
      ('1-', Tone.number),
    ]);
    expect(locateMark('اب اب', 10, 'اب', 12), (3, 5));
  });
}
