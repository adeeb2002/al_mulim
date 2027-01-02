import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/matn_plan.dart';
import '../../services/screen_service.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';
import '../../widgets/day_refresh.dart';
import '../../widgets/tashkeel_text_field.dart';

const _font = TextStyle(fontFamily: AppConstants.fontFamily);
const _phaseNames = ['الحفظ', 'المراجعة الأولى', 'المراجعة الثانية'];

Future<({String path, String type})?> _pickAttachment(
  BuildContext context,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_rounded),
            title: const Text('إرفاق ملف PDF'),
            onTap: () => Navigator.pop(ctx, 'pdf'),
          ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('إرفاق صورة للمتن'),
            onTap: () => Navigator.pop(ctx, 'image'),
          ),
        ],
      ),
    ),
  );
  if (choice == null) return null;
  final picked = choice == 'image'
      ? await FilePicker.pickFile(type: FileType.image)
      : await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
        );
  final path = picked?.path;
  if (path == null) return null;
  return (path: path, type: choice);
}

/// يُنسخ الملف إلى مجلد التطبيق ويبقى على هذا الجهاز
Future<void> _attachFile(
  AppState appState,
  String planId,
  String source,
  String type,
) async {
  final path = await appState.keepFile(source, 'matn_$planId');
  await appState.saveItem('matn', {
    'id': planId,
    'pdfPath': path,
    'attachmentType': type,
  });
}

/// نموذج إعدادات خطة حفظ متن جديد
Future<void> showNewMatnForm(BuildContext context) async {
  final name = TextEditingController();
  final total = TextEditingController();
  final daily = TextEditingController(text: '3');
  final reps = TextEditingController(text: '33');
  final startAt = TextEditingController();
  String? attachmentPath;
  String? attachmentType;
  var unit = 'بيت';
  var review = true;

  Widget number(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(labelText: label),
        ),
      );
  int value(TextEditingController c) => int.tryParse(c.text) ?? 0;

  final data = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [name, total, daily, reps, startAt],
      child: StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('حفظ متن جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TashkeelTextField(
                  controller: name,
                  labelText: 'اسم المتن',
                  hintText: 'مثال: الآجرومية',
                  fontSize: 16,
                  lineHeight: 1.65,
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'بيت', label: Text('أبيات')),
                    ButtonSegment(value: 'صفحة', label: Text('صفحات')),
                  ],
                  selected: {unit},
                  onSelectionChanged: (v) => setState(() => unit = v.first),
                ),
                number(total, 'إجمالي الأبيات أو الصفحات'),
                number(startAt, 'البدء من موضع (لمن حفظ ما قبله)'),
                number(daily, 'مقدار الورد اليومي'),
                number(reps, 'عدد مرات التكرار للورد'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('المراجعة اليومية'),
                  subtitle: const Text(
                    'يُراجع ورد الأمس وأول أمس بالعدد نفسه',
                  ),
                  value: review,
                  onChanged: (v) => setState(() => review = v),
                ),
                OutlinedButton.icon(
                  icon: Icon(
                    attachmentType == 'image'
                        ? Icons.image_outlined
                        : Icons.picture_as_pdf_rounded,
                  ),
                  label: Text(
                    attachmentPath == null
                        ? 'إرفاق المتن (PDF أو صورة)'
                        : attachmentType == 'image'
                            ? 'أُرفقت صورة المتن ✓'
                            : 'أُرفق ملف PDF ✓',
                  ),
                  onPressed: () async {
                    final picked = await _pickAttachment(ctx);
                    if (picked != null) {
                      setState(() {
                        attachmentPath = picked.path;
                        attachmentType = picked.type;
                      });
                    }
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
                if (name.text.trim().isEmpty ||
                    value(daily) < 1 ||
                    value(reps) < 1) {
                  return;
                }
                Navigator.pop(ctx, <String, dynamic>{
                  'title': name.text.trim(),
                  'unit': unit,
                  'total': value(total) < 1 ? null : value(total),
                  'daily': value(daily),
                  'reps': value(reps),
                  'review': review,
                  if (value(startAt) > 1) 'startAt': value(startAt),
                  'portions': <dynamic>[],
                });
              },
              child: const Text('حفظ الخطة'),
            ),
          ],
        ),
      ),
    ),
  );
  if (data == null || !context.mounted) return;
  final navigator = Navigator.of(context);
  final appState = context.read<AppState>();
  final id = await appState.saveItem('matn', data);
  if (attachmentPath != null && attachmentType != null) {
    await _attachFile(appState, id, attachmentPath!, attachmentType!);
  }
  navigator.push(MaterialPageRoute(builder: (_) => MatnPlanScreen(planId: id)));
}

class MatnPlanScreen extends StatefulWidget {
  const MatnPlanScreen({super.key, required this.planId});

  final String planId;

  @override
  State<MatnPlanScreen> createState() => _MatnPlanScreenState();
}

class _MatnPlanScreenState extends State<MatnPlanScreen> with DayRefresh {
  /// الورد والمرحلة الجاري تكرارهما
  (int, int)? _selected;

  Future<void> _confirmExit() async {
    final navigator = Navigator.of(context);
    final ok = await confirmAction(
      context,
      title: 'تأكيد الخروج',
      message: 'هل تريد الخروج من خطة هذا المتن؟ تقدمك محفوظ.',
      confirmLabel: 'خروج',
    );
    if (ok) navigator.pop();
  }

  Future<void> _delete(Map<String, dynamic> plan) async {
    final navigator = Navigator.of(context);
    final appState = context.read<AppState>();
    final ok = await confirmAction(
      context,
      title: 'حذف الخطة',
      message: 'ستُحذف خطة «${plan['title']}» وكل ما سُجّل فيها.',
    );
    if (!ok) return;
    navigator.pop();
    await appState.deleteItem(widget.planId);
    await appState.removeFile(plan['pdfPath'] as String?);
  }

  Future<void> _tap(Map<String, dynamic> plan, (int, int) task) async {
    final appState = context.read<AppState>();
    final today = DateFormatter.dayKey(DateTime.now());
    final portions = tapPortion(plan, task.$1, task.$2, today);
    final finished = (portions[task.$1]['counts'] as List)[task.$2] == plan['reps'];
    await appState.saveItem('matn', {'id': widget.planId, 'portions': portions});
    if (!appState.counterState.hapticsEnabled) return;
    if (finished) {
      unawaited(ScreenService.vibrateCompletion());
    } else {
      unawaited(HapticFeedback.lightImpact());
    }
  }

  Widget _matn(Map<String, dynamic> plan) {
    final path = plan['pdfPath'] as String?;
    final isImage = plan['attachmentType'] == 'image' ||
        (path != null &&
            RegExp(r'\.(png|jpe?g|webp|gif|bmp)$', caseSensitive: false)
                .hasMatch(path));
    if (path != null && File(path).existsSync()) {
      if (isImage) {
        return InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: Center(
            child: Image.file(
              File(path),
              key: ValueKey(path),
              fit: BoxFit.contain,
            ),
          ),
        );
      }
      return PdfViewer.file(path, key: ValueKey(path));
    }
    return Center(
      child: OutlinedButton.icon(
        icon: const Icon(Icons.attach_file_rounded),
        label: const Text('إرفاق المتن (PDF أو صورة)'),
        onPressed: () async {
          final appState = context.read<AppState>();
          final picked = await _pickAttachment(context);
          if (picked != null) {
            await _attachFile(
              appState,
              widget.planId,
              picked.path,
              picked.type,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = context.watch<AppState>().findItem(widget.planId);
    if (plan == null) {
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    final today = DateFormatter.dayKey(DateTime.now());
    final reps = plan['reps'] as int;
    final phases = planPhases(plan);
    final portions = portionsForToday(plan, today);
    final due = dueToday(plan, today);
    final current = due.contains(_selected)
        ? _selected
        : (due.isEmpty ? null : due.first);
    final one = plan['unit'] == 'صفحة' ? 'الصفحة' : 'البيت';
    String range(Portion p) => 'من ${p['from']} إلى ${p['to']}';
    final recorded = [
      for (var i = 0; i < portions.length; i++)
        if (portionTotal(portions[i]) > 0) (index: i + 1, portion: portions[i]),
    ];
    final count =
        current == null ? 0 : (portions[current.$1]['counts'] as List)[current.$2] as int;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'رجوع',
            onPressed: _confirmExit,
          ),
          title: Text('${plan['title']}'),
          actions: [
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              color: AppConstants.dangerColor,
              tooltip: 'حذف الخطة',
              onPressed: () => _delete(plan),
            ),
          ],
        ),
        body: Column(
          children: [
            // النصف العلوي: المتن، يُنقَّل ويُقرَّب باليد
            Expanded(child: _matn(plan)),
            const Divider(height: 1),
            // النصف السفلي: العدّاد يميناً والبيانات يساراً
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: current == null
                        ? Center(
                            child: Text(
                              'أتممت ورد اليوم،\nبارك الله فيك.',
                              textAlign: TextAlign.center,
                              style: _font.copyWith(fontSize: 15),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(14),
                            child: Center(
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: Semantics(
                                  button: true,
                                  label: 'تكرار',
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      _selected = current;
                                      _tap(plan, current);
                                    },
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CircularProgressIndicator(
                                          value: count / reps,
                                          strokeWidth: 10,
                                          backgroundColor:
                                              AppConstants.primaryLight,
                                          color: AppConstants.primaryColor,
                                        ),
                                        Center(
                                          child: Text(
                                            '$count\nمن $reps',
                                            textAlign: TextAlign.center,
                                            style: _font.copyWith(
                                              fontSize: 28,
                                              fontWeight: FontWeight.w700,
                                              color: AppConstants.primaryDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(10),
                      children: [
                        Text(
                          'جلسة اليوم',
                          style: _font.copyWith(fontWeight: FontWeight.w700),
                        ),
                        for (var i = 0; i < due.length; i++)
                          InkWell(
                            onTap: () => setState(() => _selected = due[i]),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                '${i + 1}. ${_phaseNames[due[i].$2]}: '
                                'من $one ${portions[due[i].$1]['from']} '
                                'إلى $one ${portions[due[i].$1]['to']}',
                                style: _font.copyWith(
                                  fontSize: 13,
                                  fontWeight: due[i] == current
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: due[i] == current
                                      ? AppConstants.primaryColor
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        const Divider(),
                        Text(
                          'سجل التكرار (${recorded.length})',
                          style: _font.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        if (recorded.isEmpty)
                          Text(
                            'لا يوجد تكرار مسجّل بعد.',
                            style: _font.copyWith(
                              fontSize: 12,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                        for (final entry in recorded.reversed)
                          Builder(builder: (_) {
                            final p = entry.portion;
                            final totalReps = portionTotal(p);
                            final done = nextPhase(p, reps, phases) == null;
                            final stage = done
                                ? 'مكتمل ✓'
                                : _phaseNames[nextPhase(p, reps, phases)!];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2.5),
                              child: Text(
                                'الورد ${entry.index} (${range(p)}): تم تكراره $totalReps مرة — $stage',
                                style: _font.copyWith(
                                  fontSize: 12.5,
                                  color: done
                                      ? AppConstants.primaryDark
                                      : AppConstants.inkColor,
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
