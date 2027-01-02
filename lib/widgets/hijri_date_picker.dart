import 'package:flutter/material.dart';
import 'package:hijri/hijri_calendar.dart';

/// اختيار تاريخ هجري (يوم/شهر/سنة) ويُرجع مقابله الميلادي
Future<DateTime?> showHijriDatePicker(BuildContext context, DateTime initial) {
  final start = HijriCalendar.fromDate(initial);
  final thisYear = HijriCalendar.now().hYear;
  var year = start.hYear, month = start.hMonth, day = start.hDay;

  Widget field(String label, int value, int from, int to, ValueChanged<int> set) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$label-$value-$to'),
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (var i = from; i <= to; i++)
            DropdownMenuItem(value: i, child: Text('$i')),
        ],
        onChanged: (v) => set(v!),
      );

  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final length = HijriCalendar().getDaysInMonth(year, month);
        if (day > length) day = length;
        return AlertDialog(
          title: const Text('التاريخ الهجري'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('اليوم', day, 1, length, (v) => setState(() => day = v)),
              field('الشهر', month, 1, 12, (v) => setState(() => month = v)),
              field(
                'السنة',
                year,
                year < thisYear ? year : thisYear,
                thisYear + 15,
                (v) => setState(() => year = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                ctx,
                HijriCalendar().hijriToGregorian(year, month, day),
              ),
              child: const Text('تم'),
            ),
          ],
        );
      },
    ),
  );
}
