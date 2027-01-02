/// انسياب النص بين الصفحات: ما لا تسعه الصفحة ينتقل إلى التي تليها.
library;

final RegExp _break = RegExp(r'\s');
final RegExp _mark = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]');

/// (ما تسعه الصفحة، الفائض). لا يضيع حرف: مجموعهما هو النص الأصلي.
(String, String) splitToFit(String text, bool Function(String) fits) {
  if (fits(text)) return (text, '');

  /// أطول بداية مناسبة من مواضع القطع المسموحة
  int longest(List<int> cuts) {
    var low = 0;
    var high = cuts.length - 1;
    var best = 0;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      if (fits(text.substring(0, cuts[middle]).trimRight())) {
        best = cuts[middle];
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return best;
  }

  var cut = longest([
    for (var i = 1; i < text.length; i++)
      if (_break.hasMatch(text[i - 1])) i,
  ]);
  // كلمة أطول من الصفحة تُقطع دون فصل حركة عن حرفها
  if (cut == 0) {
    cut = longest([
      for (var i = 1; i < text.length; i++)
        if (!_mark.hasMatch(text[i])) i,
    ]);
  }
  if (cut == 0) return (text, '');
  return (text.substring(0, cut), text.substring(cut));
}

/// يعيد توزيع الصفحات بدءاً من [from]
void reflow(List<String> pages, int from, bool Function(String) fits) {
  for (var i = from; i < pages.length; i++) {
    final (head, tail) = splitToFit(pages[i], fits);
    if (tail.isEmpty) return;
    pages[i] = head;
    if (i + 1 == pages.length) {
      pages.add(tail);
    } else {
      pages[i + 1] = '$tail${pages[i + 1]}';
    }
  }
}
