/// منطق خطة حفظ المتن: ورد يومي يُحفظ ثم يُراجع في يومين دراسيين تاليين.
///
/// الورد: {from, to, counts: [حفظ، مراجعة أولى، مراجعة ثانية], done: [يوم إتمام كلٍّ]}
/// الأيام بصيغة yyyy-MM-dd فترتيبها النصي هو الزمني.
library;

typedef Portion = Map<String, dynamic>;

int planPhases(Map<String, dynamic> plan) => plan['review'] == false ? 1 : 3;

List<Portion> planPortions(Map<String, dynamic> plan) => [
      for (final p in (plan['portions'] as List<dynamic>?) ?? const [])
        {
          'from': (p as Map)['from'] as int,
          'to': p['to'] as int,
          'counts': [...p['counts'] as List<dynamic>],
          'done': [...p['done'] as List<dynamic>],
        },
    ];

/// المرحلة التالية غير المكتملة، أو null إن اكتمل الورد
int? nextPhase(Portion p, int reps, int phases) {
  final counts = p['counts'] as List;
  for (var i = 0; i < phases; i++) {
    if ((counts[i] as int) < reps) return i;
  }
  return null;
}

int portionTotal(Portion p) =>
    (p['counts'] as List).fold(0, (sum, c) => sum + (c as int));

/// أوراد الخطة ومعها ورد اليوم الجديد إن حان وقته
List<Portion> portionsForToday(Map<String, dynamic> plan, String today) {
  final portions = planPortions(plan);
  final reps = plan['reps'] as int;
  final total = plan['total'] as int?;
  if (portions.isNotEmpty) {
    final last = portions.last;
    final memorisedOn = (last['done'] as List)[0] as String?;
    if ((last['counts'] as List)[0] as int < reps ||
        memorisedOn == null ||
        memorisedOn.compareTo(today) >= 0) {
      return portions;
    }
  }
  // من يحفظ بعض المتن من قبل يبدأ من موضعه
  final from = portions.isEmpty
      ? (plan['startAt'] as int? ?? 1)
      : (portions.last['to'] as int) + 1;
  if (total != null && from > total) return portions;
  var to = from + (plan['daily'] as int) - 1;
  if (total != null && to > total) to = total;
  return [
    ...portions,
    {
      'from': from,
      'to': to,
      'counts': [0, 0, 0],
      'done': [null, null, null],
    },
  ];
}

/// المطلوب اليوم: (رقم الورد، المرحلة). المراجعة لا تحين إلا في يوم لاحق.
List<(int, int)> dueToday(Map<String, dynamic> plan, String today) {
  final portions = portionsForToday(plan, today);
  final reps = plan['reps'] as int;
  final due = <(int, int)>[];
  for (var i = portions.length - 1; i >= 0; i--) {
    final phase = nextPhase(portions[i], reps, planPhases(plan));
    if (phase == null) continue;
    if (phase > 0) {
      final before = (portions[i]['done'] as List)[phase - 1] as String?;
      if (before == null || before.compareTo(today) >= 0) continue;
    }
    due.add((i, phase));
  }
  // المراجعة الأولى فالثانية ثم الحفظ الجديد
  int order((int, int) task) => task.$2 == 0 ? 3 : task.$2;
  return due..sort((a, b) => order(a).compareTo(order(b)));
}

/// تكرار واحد. يُرجع الأوراد بعد التحديث.
List<Portion> tapPortion(
  Map<String, dynamic> plan,
  int index,
  int phase,
  String today,
) {
  final portions = portionsForToday(plan, today);
  final counts = portions[index]['counts'] as List;
  final reps = plan['reps'] as int;
  if ((counts[phase] as int) >= reps) return portions;
  counts[phase] = (counts[phase] as int) + 1;
  if (counts[phase] == reps) (portions[index]['done'] as List)[phase] = today;
  return portions;
}
