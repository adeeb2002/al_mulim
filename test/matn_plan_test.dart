import 'package:al_mulim/core/utils/matn_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الورد يُحفظ ثم يُراجع في يومين تاليين فيبلغ 99', () {
    final plan = <String, dynamic>{
      'daily': 3,
      'reps': 33,
      'total': 5,
      'review': true,
      'portions': <dynamic>[],
    };
    void finish(int index, int phase, String day) {
      for (var i = 0; i < 40; i++) {
        plan['portions'] = tapPortion(plan, index, phase, day);
      }
    }

    expect(dueToday(plan, '2026-01-01'), [(0, 0)]);
    finish(0, 0, '2026-01-01');
    expect(dueToday(plan, '2026-01-01'), isEmpty);
    expect(dueToday(plan, '2026-01-02'), [(0, 1), (1, 0)]);
    finish(1, 0, '2026-01-02');
    finish(0, 1, '2026-01-02');
    expect(dueToday(plan, '2026-01-03'), [(1, 1), (0, 2)]);
    finish(0, 2, '2026-01-03');

    final portions = planPortions(plan);
    expect(portionTotal(portions.first), 99);
    // آخر ورد يقف عند عدد أبيات المتن
    expect(portions.last['to'], 5);
    expect(portions.length, 2);
  });

  test('البدء من موضع متقدّم', () {
    final plan = {'daily': 3, 'reps': 1, 'startAt': 20, 'total': 21};
    final first = portionsForToday(plan, '2026-01-01').single;
    expect((first['from'], first['to']), (20, 21));
  });
}
