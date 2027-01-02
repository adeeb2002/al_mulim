import 'package:al_mulim/core/utils/page_flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الفائض ينتقل للصفحة التالية دون ضياع حرف', () {
    bool fits(String s) => s.length <= 8;
    final pages = ['واحد اثنان ثلاثة أربعة'];
    reflow(pages, 0, fits);
    expect(pages.join(), 'واحد اثنان ثلاثة أربعة');
    expect(pages.every((p) => fits(p.trimRight())), isTrue);
    expect(pages.length, greaterThan(2));

    // كلمة أطول من الصفحة
    final (head, tail) = splitToFit('مُتَطَاوِلَةٌ', (s) => s.length <= 5);
    expect(head + tail, 'مُتَطَاوِلَةٌ');
    expect(head.length, lessThanOrEqualTo(5));
  });
}
