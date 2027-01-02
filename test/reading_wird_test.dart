import 'package:al_mulim/core/utils/reading_wird.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الورد يتراكم يومياً ويقف أثناء الإيقاف ولا يتجاوز الكتاب', () {
    final wird = <String, dynamic>{
      'daily': 10,
      'total': 45,
      'start': '2026-03-27',
    };
    expect(wirdStopPage(wird, '2026-03-27'), 10);
    expect(wirdStopPage(wird, '2026-03-29'), 30);
    expect(wirdStopPage(wird, '2026-05-01'), 45);
    expect(wirdFinishDate(wird, '2026-03-27'), DateTime.utc(2026, 3, 31));

    wird.addAll(toggleWirdPause(wird, '2026-03-29'));
    expect(wirdStopPage(wird, '2026-04-04'), 30);
    wird.addAll(toggleWirdPause(wird, '2026-04-04'));
    expect(wirdStopPage(wird, '2026-04-04'), 30);
    expect(wirdStopPage(wird, '2026-04-05'), 40);
    expect(wirdFinishDate(wird, '2026-04-05'), DateTime.utc(2026, 4, 6));
  });
}
