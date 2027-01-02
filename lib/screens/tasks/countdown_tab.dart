import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../services/screen_service.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';
import '../../widgets/day_refresh.dart';
import '../../widgets/hijri_date_picker.dart';
import '../../widgets/tashkeel_text_field.dart';

const _pinnedKey = 'countdown_widget_id';

/// يحدّث ما يقرؤه ودجت الشاشة الرئيسية (null = لا عداد)
Future<void> _writeWidget(Map<String, dynamic>? item) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_pinnedKey, item?['id'] as String? ?? '');
  await prefs.setString('countdown_widget_title', item?['title'] as String? ?? '');
  await prefs.setString('countdown_widget_date', item?['target'] as String? ?? '');
  await ScreenService.updateCountdownWidget();
}

String remainingLabel(DateTime target, {DateTime? now}) {
  final days = DateFormatter.daysUntil(target, now: now);
  if (days == 0) return 'اليوم الموعود';
  if (days < 0) return 'مضى ${DateFormatter.formatDaysCount(-days)}';
  return 'بقي ${DateFormatter.formatDaysCount(days)}';
}

/// تبويب «المؤقت»: عدادات تنازلية لأيام مقصودة
class CountdownTab extends StatefulWidget {
  const CountdownTab({super.key});

  static Future<void> showEditor(
    BuildContext context, [
    Map<String, dynamic>? existing,
  ]) async {
    final title = TextEditingController(text: existing?['title'] as String?);
    var hijri = existing?['hijri'] as bool? ?? true;
    var target = DateTime.tryParse(existing?['target'] as String? ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [title],
        child: StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: Text(existing == null ? 'عداد جديد' : 'تعديل العداد'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('هجري')),
                      ButtonSegment(value: false, label: Text('ميلادي')),
                    ],
                    selected: {hijri},
                    onSelectionChanged: (v) => setState(() => hijri = v.first),
                  ),
                  const SizedBox(height: 12),
                  TashkeelTextField(
                    controller: title,
                    labelText: 'عنوان اليوم المطلوب',
                    hintText: 'مثال: أول رمضان',
                    fontSize: 16,
                    lineHeight: 1.65,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      target == null
                          ? 'اختر التاريخ المستهدف'
                          : hijri
                              ? DateFormatter.formatHijri(target!)
                              : DateFormatter.formatGregorian(target!),
                    ),
                    onPressed: () async {
                      final now = DateTime.now();
                      final picked = hijri
                          ? await showHijriDatePicker(ctx, target ?? now)
                          : await showDatePicker(
                              context: ctx,
                              initialDate: target ?? now,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2076),
                            );
                      if (picked != null) setState(() => target = picked);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (title.text.trim().isEmpty || target == null) return;
                  Navigator.pop(ctx, true);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;

    final data = {
      'id': ?existing?['id'],
      'title': title.text.trim(),
      'target': DateFormatter.dayKey(target!),
      'hijri': hijri,
    };
    final id = await context.read<AppState>().saveItem('countdown', data);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_pinnedKey) == id) await _writeWidget({...data, 'id': id});
  }

  @override
  State<CountdownTab> createState() => _CountdownTabState();
}

class _CountdownTabState extends State<CountdownTab> with DayRefresh {
  static const _font = TextStyle(fontFamily: AppConstants.fontFamily);

  Future<void> _pin(Map<String, dynamic> item) async {
    final messenger = ScaffoldMessenger.of(context);
    await _writeWidget(item);
    final ok = await ScreenService.pinCountdownWidget();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'يعرض ودجت الشاشة الرئيسية الآن «${item['title']}».'
              : 'أضف ودجت التطبيق يدوياً من شاشة هاتفك الرئيسية.',
        ),
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final ok = await confirmAction(
      context,
      title: 'حذف العداد',
      message: 'هل تريد حذف «${item['title']}»؟',
    );
    if (!ok || !mounted) return;
    await context.read<AppState>().deleteItem(item['id'] as String);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_pinnedKey) == item['id']) await _writeWidget(null);
  }

  @override
  Widget build(BuildContext context) {
    final items = context.watch<AppState>().itemsOf('countdown')
      ..sort((a, b) => '${a['target']}'.compareTo('${b['target']}'));
    if (items.isEmpty) {
      return Center(
        child: Text(
          'لا توجد عدادات بعد',
          style: _font.copyWith(color: AppConstants.mutedInkColor),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final target =
            DateTime.tryParse(item['target'] as String? ?? '') ?? DateTime.now();
        final hijri = item['hijri'] as bool? ?? true;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item['title']}',
                  style: _font.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  remainingLabel(target),
                  style: _font.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppConstants.primaryDark,
                  ),
                ),
                Text(
                  hijri
                      ? DateFormatter.formatHijri(target)
                      : DateFormatter.formatGregorian(target),
                  style: _font.copyWith(color: AppConstants.mutedInkColor),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.add_to_home_screen_rounded),
                      tooltip: 'ودجت على الشاشة الرئيسية',
                      onPressed: () => _pin(item),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'تعديل',
                      onPressed: () => CountdownTab.showEditor(context, item),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      color: AppConstants.dangerColor,
                      tooltip: 'حذف',
                      onPressed: () => _delete(item),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
