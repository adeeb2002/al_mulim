import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../services/screen_service.dart';
import '../../widgets/confirm_dialog.dart';
import '../../state/app_state.dart';
import '../../widgets/tashkeel_text_field.dart';
import 'matn_plan_screen.dart';

/// قسم عداد تكرار المتون بأسلوب السبحة الإلكترونية:
/// - إدخال اسم/نص المتن وتحديد عدد مرات التكرار المستهدف يدوياً
/// - زر تفعيل الاهتزاز (خفيف عند كل ضغطة، أقوى عند إتمام الهدف)
/// - تصفير يدوي في أي وقت + تصفير تلقائي فور الوصول للعدد المطلوب
/// - سجل الجلسات المنتهية في أسفل الواجهة
class MatnCounterScreen extends StatefulWidget {
  const MatnCounterScreen({super.key});

  @override
  State<MatnCounterScreen> createState() => _MatnCounterScreenState();
}

class _MatnCounterScreenState extends State<MatnCounterScreen> {
  final TextEditingController _matnController = TextEditingController();
  final TextEditingController _targetController = TextEditingController();
  bool _synced = false;
  bool _pressed = false;

  @override
  void dispose() {
    _matnController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  Future<void> _strongCompletionHaptic() async {
    if (await ScreenService.vibrateCompletion()) return;
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 110));
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 110));
    await HapticFeedback.vibrate();
  }

  Future<void> _onTapCount(AppState appState) async {
    final completed = await appState.incrementMatnCounter();
    if (appState.counterState.hapticsEnabled) {
      if (completed) {
        unawaited(_strongCompletionHaptic());
      } else {
        unawaited(HapticFeedback.lightImpact());
      }
    }

    if (completed && mounted) {
      final name = appState.counterState.matnText.trim().isEmpty
          ? 'متن علمي'
          : appState.counterState.matnText.trim();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'أحسنت! أتممت ${appState.counterState.targetCount} مرة من «$name» — تم التصفير تلقائياً وحفظ الجلسة في السجل.',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final state = appState.counterState;

    if (!_synced) {
      _synced = true;
      _matnController.text = state.matnText;
      _targetController.text = '${state.targetCount}';
    }

    final progress = state.targetCount > 0
        ? (state.currentCount / state.targetCount).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      children: [
        // خطط حفظ المتون
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () => showNewMatnForm(context),
              icon: const Icon(Icons.bookmark_add_outlined, size: 19),
              label: const Text('حفظ متن جديد'),
            ),
            for (final plan in appState.itemsOf('matn'))
              ActionChip(
                label: Text('${plan['title']}'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        MatnPlanScreen(planId: plan['id'] as String),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        // إدخال اسم أو نص المتن + تحديد الهدف يدوياً
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TashkeelTextField(
                  controller: _matnController,
                  labelText: 'اسم أو نص المتن المراد تكراره',
                  hintText: 'اكتب أو الصق البيت أو الفقرة مع التشكيل...',
                  minLines: 1,
                  maxLines: 3,
                  fontSize: 16.5,
                  lineHeight: 1.9,
                  onChanged: (v) => appState.updateMatnText(v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _targetController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'العدد المستهدف',
                          hintText: 'مثال: 30',
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v.trim());
                          if (parsed != null && parsed >= 1) {
                            appState.updateMatnTarget(parsed);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    // زر تفعيل/تعطيل الاهتزاز (Haptics)
                    Tooltip(
                      message: state.hapticsEnabled
                          ? 'الاهتزاز مفعّل'
                          : 'الاهتزاز معطّل',
                      child: InkWell(
                        onTap: () async {
                          await appState.toggleMatnHaptics();
                          if (appState.counterState.hapticsEnabled) {
                            unawaited(HapticFeedback.lightImpact());
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: state.hapticsEnabled
                                ? AppConstants.primaryLight
                                : AppConstants.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: state.hapticsEnabled
                                  ? AppConstants.primaryColor
                                  : AppConstants.borderColor,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                state.hapticsEnabled
                                    ? Icons.vibration_rounded
                                    : Icons.mobile_off_rounded,
                                size: 20,
                                color: state.hapticsEnabled
                                    ? AppConstants.primaryColor
                                    : AppConstants.mutedInkColor,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                state.hapticsEnabled ? 'اهتزاز' : 'صامت',
                                style: TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: state.hapticsEnabled
                                      ? AppConstants.primaryDark
                                      : AppConstants.mutedInkColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 22),

        // منطقة السبحة الإلكترونية الكبيرة للضغط المريح
        Center(
          child: GestureDetector(
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: () => _onTapCount(appState),
            child: AnimatedScale(
              scale: _pressed ? 0.95 : 1.0,
              duration: const Duration(milliseconds: 90),
              child: SizedBox(
                width: 236,
                height: 236,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // حلقة التقدم الدائرية
                    SizedBox(
                      width: 236,
                      height: 236,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 12,
                        strokeCap: StrokeCap.round,
                        backgroundColor: AppConstants.primaryLight,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppConstants.primaryColor,
                        ),
                      ),
                    ),
                    // زر العد الدائري
                    Container(
                      width: 196,
                      height: 196,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppConstants.pureWhite,
                        border: Border.all(
                          color: AppConstants.borderColor,
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppConstants.primaryColor
                                .withValues(alpha: 0.12),
                            blurRadius: 22,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${state.currentCount}',
                            style: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 54,
                              fontWeight: FontWeight.w700,
                              color: AppConstants.primaryDark,
                              height: 1.15,
                            ),
                          ),
                          Text(
                            'من ${state.targetCount}',
                            style: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'اضغط للعد',
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 12,
                              color: AppConstants.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 18),

        // زر التصفير اليدوي
        Center(
          child: OutlinedButton.icon(
            onPressed: state.currentCount == 0
                ? null
                : () async {
                    final ok = await confirmAction(
                      context,
                      title: 'تصفير العداد',
                      message:
                          'سيعود العداد من ${state.currentCount} إلى الصفر. هل تريد المتابعة؟',
                      confirmLabel: 'تصفير',
                    );
                    if (!ok) return;
                    if (state.hapticsEnabled) {
                      unawaited(HapticFeedback.selectionClick());
                    }
                    await appState.resetMatnCounter();
                  },
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('تصفير العداد يدوياً'),
          ),
        ),

        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 8),

        // سجل الجلسات المنتهية في أسفل الواجهة
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'سجل الجلسات المنتهية (${state.sessions.length})',
              style: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (state.sessions.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'مسح سجل الجلسات',
                    message: 'ستُحذف كل الجلسات المسجلة نهائياً.',
                  );
                  if (ok) await appState.clearMatnSessions();
                },
                child: const Text('مسح الكل'),
              ),
          ],
        ),
        const SizedBox(height: 6),

        if (state.sessions.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppConstants.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppConstants.borderColor),
            ),
            child: const Text(
              'لا توجد جلسات منتهية بعد. فور إتمام العدد المستهدف يُصفَّر العداد تلقائياً وتُحفظ الجلسة هنا.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 13.5,
                color: AppConstants.mutedInkColor,
              ),
            ),
          )
        else
          for (final s in state.sessions)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppConstants.primaryLight,
                  child: Text(
                    '${s.targetCount}',
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppConstants.primaryDark,
                    ),
                  ),
                ),
                title: Text(
                  s.matnText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  DateFormatter.formatDateTimeShort(s.completedAt),
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 11.5,
                    color: AppConstants.mutedInkColor,
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: AppConstants.mutedInkColor,
                  tooltip: 'حذف الجلسة',
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'حذف الجلسة',
                      message: 'هل تريد حذف هذه الجلسة من السجل؟',
                    );
                    if (ok) await appState.deleteMatnSession(s.id);
                  },
                ),
              ),
            ),
      ],
    );
  }
}
