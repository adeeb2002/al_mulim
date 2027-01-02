import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/heart_exercise_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';
import '../../widgets/day_refresh.dart';
import '../../widgets/tashkeel_text_field.dart';

/// قسم الرياضات القلبية: الجارية والإنجازات
class HeartExercisesScreen extends StatefulWidget {
  const HeartExercisesScreen({super.key});

  @override
  State<HeartExercisesScreen> createState() => _HeartExercisesScreenState();
}

class _HeartExercisesScreenState extends State<HeartExercisesScreen>
    with DayRefresh {
  static const TextStyle _font = TextStyle(
    fontFamily: AppConstants.fontFamily,
  );

  Future<void> _showAddDialog() async {
    final titleCtrl = TextEditingController();
    final daysCtrl = TextEditingController(text: '40');
    final startCtrl = TextEditingController();
    final result = await showDialog<({String title, int days, int start})>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [titleCtrl, daysCtrl, startCtrl],
        child: AlertDialog(
          title: const Text('رياضة قلبية جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TashkeelTextField(
                  controller: titleCtrl,
                  labelText: 'العمل',
                  hintText: 'مثال: حضور الأذان في المسجد',
                  fontSize: 16,
                  lineHeight: 1.65,
                  autofocus: true,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: daysCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'المدة المستهدفة بالأيام',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: startCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'موضع البدء (اختياري)',
                    hintText: 'مثال: 10 إن كنت أتممتها من قبل',
                  ),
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
                final days = int.tryParse(daysCtrl.text) ?? 0;
                if (titleCtrl.text.trim().isEmpty || days < 1) return;
                final start = int.tryParse(startCtrl.text) ?? 0;
                if (start >= days) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('موضع البدء يجب أن يكون أقل من المدة المستهدفة.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  ctx,
                  (title: titleCtrl.text, days: days, start: start),
                );
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      await context
          .read<AppState>()
          .addHeartExercise(
            result.title,
            result.days,
            startDays: result.start,
          );
    }
  }

  Future<void> _markToday(HeartExerciseModel exercise) async {
    final appState = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final completed = await appState.markHeartToday(exercise.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            completed
                ? 'مبارك! أتممت «${exercise.title}» ونُقلت إلى الإنجازات.'
                : 'سُجّل إنجاز اليوم.',
          ),
          duration: const Duration(seconds: 4),
          persist: false,
          action: SnackBarAction(
            label: 'تراجع',
            textColor: Colors.white,
            onPressed: () => appState.unmarkHeartToday(exercise.id),
          ),
        ),
      );
  }

  Future<void> _delete(HeartExerciseModel exercise) async {
    final ok = await confirmAction(
      context,
      title: 'حذف الرياضة',
      message:
          'سيُحذف «${exercise.title}» وما سُجّل فيه (${exercise.doneDays} من ${exercise.targetDays}).',
    );
    if (ok && mounted) {
      await context.read<AppState>().deleteHeartExercise(exercise.id);
    }
  }

  /// تصفير العداد بعد التأكيد مع رسالة ترفع الهمة
  Future<void> _notDone(HeartExerciseModel exercise) async {
    final appState = context.read<AppState>();
    final ok = await confirmAction(
      context,
      title: 'لم أقم به',
      message: 'سيُصفَّر عدّاد «${exercise.title}» ويبدأ من جديد.',
      confirmLabel: 'تصفير',
    );
    if (!ok) return;
    await appState.resetHeartExercise(exercise.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(
          'ارفع الهمة فلعلك اليوم ترتفع درجات في الجنة.',
          textAlign: TextAlign.center,
          style: _font.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إن شاء الله'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final active = appState.activeHeartExercises;
    final done = appState.completedHeartExercises;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(
          children: [
            TabBar(
              labelColor: AppConstants.primaryColor,
              indicatorColor: AppConstants.primaryColor,
              labelStyle: _font.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
              tabs: [
                const Tab(text: 'الرياضات الجارية'),
                Tab(text: 'الإنجازات (${done.length})'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _list(
                    active,
                    Icons.favorite_border_rounded,
                    'لا توجد رياضات جارية',
                    'أضف عملاً تواظب عليه وحدد مدته بالأيام.',
                  ),
                  _list(
                    done,
                    Icons.emoji_events_outlined,
                    'لا إنجازات بعد',
                    'تنتقل الرياضة إلى هنا عند إتمام مدتها.',
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showAddDialog,
          icon: const Icon(Icons.add_rounded),
          label: const Text('رياضة قلبية جديدة'),
        ),
      ),
    );
  }

  Widget _list(
    List<HeartExerciseModel> items,
    IconData icon,
    String emptyTitle,
    String emptyText,
  ) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppConstants.primaryColor),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                style: _font.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                emptyText,
                textAlign: TextAlign.center,
                style: _font.copyWith(
                  fontSize: 13.5,
                  color: AppConstants.mutedInkColor,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
      itemCount: items.length,
      itemBuilder: (_, i) => _card(items[i]),
    );
  }

  Widget _card(HeartExerciseModel e) {
    final today = e.doneDates.contains(DateFormatter.dayKey(DateTime.now()));
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  e.isCompleted
                      ? Icons.emoji_events_rounded
                      : Icons.favorite_rounded,
                  size: 20,
                  color: e.isCompleted
                      ? AppConstants.goldAccent
                      : AppConstants.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    e.title,
                    style: _font.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!e.isCompleted)
                  TextButton(
                    onPressed: () => _notDone(e),
                    child: const Text('لم أقم به اليوم'),
                  ),
                IconButton(
                  onPressed: () => _delete(e),
                  icon: const Icon(Icons.delete_outline_rounded),
                  color: AppConstants.dangerColor,
                  tooltip: 'حذف الرياضة',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: e.progress,
                minHeight: 9,
                color: e.isCompleted
                    ? AppConstants.goldAccent
                    : AppConstants.primaryColor,
                backgroundColor: AppConstants.primaryLight,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${e.doneDays} / ${e.targetDays} يوماً',
                  style: _font.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppConstants.primaryDark,
                  ),
                ),
                Text(
                  e.isCompleted
                      ? 'أُنجزت في ${DateFormatter.formatGregorian(e.completedAt!)}'
                      : 'المتبقي: ${e.remainingDays}',
                  style: _font.copyWith(
                    fontSize: 12.5,
                    color: AppConstants.mutedInkColor,
                  ),
                ),
              ],
            ),
            if (e.missedDays(DateTime.now()) case final missed
                when missed.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'فاتك تسجيل ${missed.length} يوم. هل نسيت وضع الإنجاز أم لم تقم به؟',
                style: _font.copyWith(
                  fontSize: 13.5,
                  color: AppConstants.goldAccent,
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => context
                        .read<AppState>()
                        .catchUpHeartExercise(e.id),
                    child: const Text('نسيت تسجيله'),
                  ),
                  TextButton(
                    onPressed: () => _notDone(e),
                    child: const Text('لم أقم به'),
                  ),
                ],
              ),
            ],
            if (!e.isCompleted) ...[
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: today ? null : () => _markToday(e),
                icon: const Icon(Icons.check_rounded, size: 19),
                label: Text(
                  today ? 'سُجّل إنجاز اليوم' : 'تسجيل إنجاز اليوم',
                ),
              ),
              if (today)
                TextButton(
                  onPressed: () =>
                      context.read<AppState>().unmarkHeartToday(e.id),
                  child: const Text('إلغاء تسجيل اليوم'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
