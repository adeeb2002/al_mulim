import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/quran_data.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/quran_wird_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/tashkeel_text_field.dart';

/// قسم متابعة القرآن الكريم:
/// - تحديد وإدخال الورد اليومي المطلوب يدوياً بمرونة تامة
/// - دعم المتابعة في كلا الاتجاهين (من الفاتحة إلى الناس / من الناس إلى الفاتحة)
class QuranTrackerScreen extends StatefulWidget {
  const QuranTrackerScreen({super.key});

  @override
  State<QuranTrackerScreen> createState() => _QuranTrackerScreenState();
}

class _QuranTrackerScreenState extends State<QuranTrackerScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _syncedControllers = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _syncFromState(QuranTrackerState q) {
    if (_syncedControllers) return;
    _syncedControllers = true;
    _amountController.text = '${q.dailyTarget}';
    _noteController.text = q.customWirdNote;
  }

  String _nextWirdPreview(QuranTrackerState q) {
    final forward = q.direction == QuranDirection.fromFatihaToNas;
    final amount = q.dailyTarget;
    switch (q.unit) {
      case WirdUnit.pages:
        final end = (forward ? q.currentPage + amount - 1 : q.currentPage - amount + 1)
            .clamp(1, QuranData.totalPages);
        return 'من صفحة ${q.currentPage} إلى صفحة $end (سورة ${QuranData.surahAtPage(q.currentPage).name})';
      case WirdUnit.surahs:
        final start = QuranData.byNumber(q.currentSurah);
        final endNum = (forward
                ? q.currentSurah + amount - 1
                : q.currentSurah - amount + 1)
            .clamp(1, 114);
        final end = QuranData.byNumber(endNum);
        return 'من سورة ${start.name} إلى سورة ${end.name}';
      case WirdUnit.juz:
        final end = (forward ? q.currentJuz + amount - 1 : q.currentJuz - amount + 1)
            .clamp(1, 30);
        return 'من الجزء ${q.currentJuz} إلى الجزء $end';
      case WirdUnit.ayahs:
        final start = QuranData.readingIndex(
          q.currentSurah,
          q.currentAyah,
          reverse: !forward,
        );
        final startPos = QuranData.fromReadingIndex(start, reverse: !forward);
        final endPos = QuranData.fromReadingIndex(
          start + amount - 1,
          reverse: !forward,
        );
        return 'من ${startPos.surah.name} (${startPos.ayah}) إلى ${endPos.surah.name} (${endPos.ayah})';
    }
  }

  Future<void> _saveDailyGoal(AppState appState) async {
    final parsed = int.tryParse(_amountController.text.trim());
    if (parsed == null || parsed < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل عدداً صحيحاً للورد اليومي (1 فأكثر).')),
      );
      return;
    }
    await appState.updateQuranConfig(
      dailyTarget: parsed,
      customWirdNote: _noteController.text.trim(),
    );
    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ إعدادات الورد اليومي.')),
      );
    }
  }

  Future<void> _showJumpPositionDialog(
    AppState appState,
    QuranTrackerState q,
  ) async {
    int selectedSurah = q.currentSurah;
    // آخر ما عدّله المستخدم يحدد الموضع: رقم الصفحة أم السورة والآية
    bool pageEdited = false;
    final pageCtrl = TextEditingController(text: '${q.currentPage}');
    final ayahCtrl = TextEditingController(text: '${q.currentAyah}');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final surah = QuranData.byNumber(selectedSurah);
          return ControllerScope(
            controllers: [pageCtrl, ayahCtrl],
            child: AlertDialog(
            title: const Text('تحديد موضع القراءة الحالي'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: selectedSurah,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'السورة'),
                    items: [
                      for (final s in QuranData.surahs)
                        DropdownMenuItem(
                          value: s.number,
                          child: Text(
                            '${s.number}. سورة ${s.name} (ص ${s.startPage})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      final chosen = QuranData.byNumber(v);
                      setDlgState(() {
                        pageEdited = false;
                        selectedSurah = v;
                        pageCtrl.text = '${chosen.startPage}';
                        ayahCtrl.text = '1';
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pageCtrl,
                          onChanged: (_) => pageEdited = true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'الصفحة (1-604)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: ayahCtrl,
                          onChanged: (_) => pageEdited = false,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: 'الآية (1-${surah.ayahCount})',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('اعتماد الموضع'),
              ),
            ],
          ),
          );
        },
      ),
    );

    if (saved == true) {
      final page = int.tryParse(pageCtrl.text.trim()) ?? q.currentPage;
      final ayah = int.tryParse(ayahCtrl.text.trim()) ?? 1;
      if (pageEdited) {
        await appState.updateQuranConfig(
          currentPage: page.clamp(1, QuranData.totalPages),
        );
      } else {
        await appState.updateQuranConfig(
          currentSurah: selectedSurah,
          currentAyah: ayah,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final q = appState.quranState;
    _syncFromState(q);

    final percent = (q.overallProgress * 100).round();
    final currentSurah = QuranData.byNumber(q.currentSurah);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        // بطاقة التقدم الحالي
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppConstants.primaryLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppConstants.primaryColor.withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppConstants.primaryColor,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'موضعك الحالي: سورة ${currentSurah.name}',
                          style: const TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: AppConstants.primaryDark,
                          ),
                        ),
                        Text(
                          'صفحة ${q.currentPage} • الجزء ${q.currentJuz} • الآية ${q.currentAyah}',
                          style: const TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 13,
                            color: AppConstants.mutedInkColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showJumpPositionDialog(appState, q),
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    color: AppConstants.primaryColor,
                    tooltip: 'تعديل الموضع يدوياً',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: q.overallProgress,
                  minHeight: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.85),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppConstants.primaryColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'التقدم: $percent% (${q.direction.label})',
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppConstants.primaryDark,
                    ),
                  ),
                  if (q.completedKhatmahs > 0)
                    Text(
                      'الختمات: ${q.completedKhatmahs}',
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.goldAccent,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppConstants.pureWhite,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'الورد القادم:',
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.mutedInkColor,
                      ),
                    ),
                    Text(
                      _nextWirdPreview(q),
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: AppConstants.inkColor,
                      ),
                    ),
                    if (q.customWirdNote.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        q.customWirdNote,
                        style: const TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 12.5,
                          color: AppConstants.mutedInkColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () async {
                  HapticFeedback.mediumImpact();
                  final msg = await appState.completeDailyQuranWird();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(msg)),
                    );
                  }
                },
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  'تسجيل إتمام ورد اليوم (${q.dailyTarget} ${q.unit.pluralLabel})',
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // اختيار اتجاه المتابعة (من الفاتحة إلى الناس / من الناس إلى الفاتحة)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اتجاه المتابعة',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final dir in QuranDirection.values) ...[
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            final isForward =
                                dir == QuranDirection.fromFatihaToNas;
                            appState.updateQuranConfig(
                              direction: dir,
                              currentSurah: q.logs.isEmpty
                                  ? (isForward ? 1 : QuranData.totalSurahs)
                                  : null,
                            );
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: q.direction == dir
                                  ? AppConstants.primaryLight
                                  : AppConstants.surfaceSubtle,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: q.direction == dir
                                    ? AppConstants.primaryColor
                                    : AppConstants.borderColor,
                                width: q.direction == dir ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  dir == QuranDirection.fromFatihaToNas
                                      ? Icons.arrow_downward_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 20,
                                  color: q.direction == dir
                                      ? AppConstants.primaryColor
                                      : AppConstants.mutedInkColor,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  dir.label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: AppConstants.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: q.direction == dir
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: q.direction == dir
                                        ? AppConstants.primaryDark
                                        : AppConstants.inkColor,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (dir == QuranDirection.fromFatihaToNas)
                        const SizedBox(width: 10),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),

        // تحديد وإدخال الورد اليومي المطلوب يدوياً
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تحديد الورد اليومي يدوياً',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final unit in WirdUnit.values)
                      ChoiceChip(
                        selected: q.unit == unit,
                        label: Text(unit.pluralLabel),
                        onSelected: (_) =>
                            appState.updateQuranConfig(unit: unit),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: 'مقدار الورد (${q.unit.pluralLabel})',
                          hintText: 'مثال: 5',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: () => _saveDailyGoal(appState),
                      child: const Text('حفظ'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TashkeelTextField(
                  controller: _noteController,
                  labelText: 'ملاحظة أو وصف مخصص للورد (اختياري)',
                  hintText: 'مثال: قراءة وتدبر بعد صلاة الفجر',
                  fontSize: 14.5,
                  lineHeight: 1.65,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),

        // سجل الأوراد المنجزة
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'سجل الأوراد (${q.logs.length})',
              style: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (q.logs.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'مسح سجل الأوراد',
                    message:
                        'سيُحذف سجل الأوراد المنجزة. موضع قراءتك لن يتغير.',
                  );
                  if (ok) await appState.clearQuranLogs();
                },
                child: const Text('مسح السجل'),
              ),
          ],
        ),
        if (q.logs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'لم يُسجَّل ورد بعد. ابدأ بإتمام وردك الأول أعلاه.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 13.5,
                color: AppConstants.mutedInkColor,
              ),
            ),
          )
        else
          for (final log in q.logs.take(15))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(
                  Icons.check_circle_rounded,
                  color: AppConstants.primaryColor,
                ),
                title: Text(
                  log.summary,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${log.direction.label} • ${DateFormatter.formatDateTimeShort(log.completedAt)}',
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 11.5,
                    color: AppConstants.mutedInkColor,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
