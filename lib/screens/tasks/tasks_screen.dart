import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/task_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/day_refresh.dart';
import '../../widgets/tashkeel_text_field.dart';
import 'countdown_tab.dart';

/// قسم مهام طالب العلم:
/// - إضافة مهمة جديدة مع تحديد مستوى الأولوية وتاريخ بداية المهمة
/// - عداد الأيام المنقضية منذ تاريخ البداية بشكل مستمر
/// - مربع إنجاز يومي لكل مهمة
/// - عند الإنهاء تُنقل إلى «المنتهى منها»، ويمكن استرجاعها أو حذفها نهائياً
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with DayRefresh {

  Future<void> _showAddTaskSheet(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    TaskPriority priority = TaskPriority.high;
    DateTime startDate = DateTime.now();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return ControllerScope(
            controllers: [titleCtrl, detailsCtrl],
            child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'إضافة مهمة علمية جديدة',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TashkeelTextField(
                    controller: titleCtrl,
                    labelText: 'عنوان المهمة',
                    hintText: 'مثال: إنهاء شرح كتاب الطهارة',
                    fontSize: 16,
                    lineHeight: 1.65,
                    autofocus: true,
                  ),
                  const SizedBox(height: 10),
                  TashkeelTextField(
                    controller: detailsCtrl,
                    labelText: 'تفاصيل إضافية (اختياري)',
                    minLines: 2,
                    maxLines: 4,
                    fontSize: 15,
                    lineHeight: 1.75,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'مستوى الأولوية',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.mutedInkColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final p in TaskPriority.values) ...[
                        Expanded(
                          child: InkWell(
                            onTap: () => setSheetState(() => priority = p),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: priority == p
                                    ? p.backgroundColor
                                    : AppConstants.surfaceSubtle,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: priority == p
                                      ? p.color
                                      : AppConstants.borderColor,
                                  width: priority == p ? 1.5 : 1,
                                ),
                              ),
                              child: Text(
                                p.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: priority == p
                                      ? p.color
                                      : AppConstants.inkColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (p != TaskPriority.low) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setSheetState(() => startDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppConstants.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppConstants.borderColor),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_outlined,
                            size: 20,
                            color: AppConstants.primaryColor,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'تاريخ بداية المهمة',
                                  style: TextStyle(
                                    fontFamily: AppConstants.fontFamily,
                                    fontSize: 11.5,
                                    color: AppConstants.mutedInkColor,
                                  ),
                                ),
                                Text(
                                  '${DateFormatter.formatHijri(startDate, includeWeekday: false)}  |  ${DateFormatter.formatGregorian(startDate)}',
                                  style: const TextStyle(
                                    fontFamily: AppConstants.fontFamily,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.edit_calendar_outlined, size: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed: () {
                      if (titleCtrl.text.trim().isEmpty) return;
                      Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.add_task_rounded),
                    label: const Text('إضافة المهمة'),
                  ),
                ],
              ),
            ),
          ),
          );
        },
      ),
    );

    if (saved == true && context.mounted) {
      await context.read<AppState>().addTask(
            title: titleCtrl.text,
            details: detailsCtrl.text,
            priority: priority,
            startDate: startDate,
          );
    }
  }

  Future<void> _finishTask(
    BuildContext context,
    AppState appState,
    TaskModel task,
  ) async {
    final days = DateFormatter.daysSince(task.startDate);
    final ok = await confirmAction(
      context,
      title: 'إنهاء المهمة',
      message:
          'هل تريد نقل «${task.title}» إلى المنتهى منها؟\n\nالمدة: ${DateFormatter.formatDaysCount(days)}، وأُنجزت ${task.doneDates.length} مرة.',
      confirmLabel: 'إنهاء ونقل',
    );
    if (ok) await appState.finishTask(task.id);
  }

  Widget _finishedList(BuildContext context, AppState appState) {
    final finished = appState.finishedTasks;
    if (finished.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد مهام منتهى منها بعد',
          style: TextStyle(
            fontFamily: AppConstants.fontFamily,
            color: AppConstants.mutedInkColor,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
      itemCount: finished.length,
      itemBuilder: (context, index) {
        final task = finished[index];
        final days = DateFormatter.daysSince(
          task.startDate,
          now: task.finishedAt,
        );
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const Icon(
              Icons.task_alt_rounded,
              color: AppConstants.primaryColor,
            ),
            title: Text(task.title),
            subtitle: Text(
              'استمرت ${days == 0 ? 'أقل من يوم' : DateFormatter.formatDaysCount(days)} • أُنجزت ${task.doneDates.length} مرة\nانتهت في ${DateFormatter.formatGregorian(task.finishedAt!)}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.restore_rounded),
                  tooltip: 'إرجاع إلى الجارية',
                  onPressed: () => appState.restoreTask(task.id),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  color: AppConstants.dangerColor,
                  tooltip: 'حذف نهائي',
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'حذف نهائي',
                      message: 'سيُحذف «${task.title}» من السجل نهائياً.',
                    );
                    if (ok) await appState.deleteTask(task.id);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final tasks = appState.tasks;

    final today = DateFormatter.dayKey(DateTime.now());
    bool isDone(TaskModel t) => t.doneDates.contains(today);
    // المكتملة اليوم تنزل إلى أسفل القائمة
    final ordered = [
      ...tasks.where((t) => !isDone(t)),
      ...tasks.where(isDone),
    ];
    final firstDone = ordered.indexWhere(isDone);
    final Widget active = tasks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppConstants.primaryLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.task_alt_rounded,
                        size: 34,
                        color: AppConstants.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'لا توجد مهام قائمة حالياً',
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أضف مهمتك العلمية وحدد أولويتها وتاريخ بدايتها، وعلّم إنجازها كل يوم.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 13.5,
                        color: AppConstants.mutedInkColor,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
              itemCount: ordered.length,
              itemBuilder: (context, index) {
                final task = ordered[index];
                final done = isDone(task);
                final days = DateFormatter.daysSince(task.startDate);
                final card = Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 30,
                              height: 26,
                              child: Checkbox(
                                value: done,
                                activeColor: AppConstants.primaryColor,
                                semanticLabel: 'أنجزتها اليوم',
                                onChanged: (v) => appState.setTaskDoneToday(
                                  task.id,
                                  v ?? false,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: task.priority.backgroundColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: task.priority.color
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                task.priority.label,
                                style: TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: task.priority.color,
                                  height: 1.35,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                task.title,
                                style: TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: done
                                      ? AppConstants.mutedInkColor
                                      : null,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  _finishTask(context, appState, task),
                              icon: const Icon(Icons.delete_outline_rounded),
                              color: AppConstants.dangerColor,
                              tooltip: 'إنهاء المهمة',
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        if (task.details.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            task.details,
                            style: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 13.8,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppConstants.surfaceSubtle,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                size: 17,
                                color: AppConstants.primaryColor,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'مضى عليها: ${DateFormatter.formatDaysCount(days)}',
                                style: const TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppConstants.primaryDark,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'منذ ${DateFormatter.formatGregorian(task.startDate)}',
                                style: const TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 11.5,
                                  color: AppConstants.mutedInkColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                if (index != firstDone) return card;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                      child: Text(
                        'المكتمل (${ordered.length - firstDone})',
                        style: const TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.mutedInkColor,
                        ),
                      ),
                    ),
                    card,
                  ],
                );
              },
            );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: Column(
          children: [
            TabBar(
              labelColor: AppConstants.primaryColor,
              indicatorColor: AppConstants.primaryColor,
              labelStyle: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
              tabs: [
                const Tab(text: 'المهام الجارية'),
                Tab(text: 'المنتهى منه (${appState.finishedTasks.length})'),
                const Tab(text: 'المؤقت'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  active,
                  _finishedList(context, appState),
                  const CountdownTab(),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: Builder(
          builder: (context) {
            final tabs = DefaultTabController.of(context);
            return ListenableBuilder(
              listenable: tabs,
              builder: (context, _) {
                final timer = tabs.index == 2;
                return FloatingActionButton.extended(
                  onPressed: () => timer
                      ? CountdownTab.showEditor(context)
                      : _showAddTaskSheet(context),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(timer ? 'عداد جديد' : 'مهمة جديدة'),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
