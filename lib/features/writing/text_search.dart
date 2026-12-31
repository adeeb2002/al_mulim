import '../../core/utils/arabic_text_utils.dart';

/// مواضع المطابقة (بداية، نهاية) في النص الأصلي مع تجاهل التشكيل والهمزات
List<(int, int)> findMatches(String text, String query) {
  final needle = ArabicTextUtils.foldWithOffsets(query).text;
  if (needle.isEmpty) return const [];
  final (text: haystack, :origin) = ArabicTextUtils.foldWithOffsets(text);
  final matches = <(int, int)>[];
  var at = haystack.indexOf(needle);
  while (at != -1) {
    final last = origin[at + needle.length - 1];
    // تشمل المطابقة حركات حرفها الأخير
    var end = last + 1;
    while (end < text.length &&
        ArabicTextUtils.foldWithOffsets(text[end]).text.isEmpty) {
      end++;
    }
    matches.add((origin[at], end));
    at = haystack.indexOf(needle, at + needle.length);
  }
  return matches;
}
