import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../models/matn_session_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';
import '../../widgets/tashkeel_text_field.dart';

/// أوراد الحفظ: تسلسل اليوم (المراجعة ثم الحفظ الجديد) وسجل التكرار المتراكم
class MatnWirdsSection extends StatelessWidget {
  const MatnWirdsSection({
    super.key,
    required this.appState,
    required this.onSelected,
  });

  final AppState appState;

  /// ليُحدَّث حقل المتن بعد اختيار ورد
  final VoidCallback onSelected;

  Future<void> _add(BuildContext context) async {
    final text = TextEditingController();
    String? path;
    var isPdf = false;
    final messenger = ScaffoldMessenger.of(context);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [text],
        child: StatefulBuilder(
          builder: (ctx, setDialog) {
            Future<void> pick(bool pdf) async {
              try {
                final picked = await FilePicker.pickFile(
                  type: pdf ? FileType.custom : FileType.image,
                  allowedExtensions: pdf ? const ['pdf'] : null,
                );
                if (picked?.path == null) return;
                setDialog(() {
                  path = picked!.path;
                  isPdf = pdf;
                });
              } catch (_) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('تعذّر اختيار الملف.')),
                );
              }
            }

            return AlertDialog(
              title: const Text('متن جديد'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TashkeelTextField(
                      controller: text,
                      labelText: 'اسم المتن أو نصه',
                      minLines: 2,
                      maxLines: 5,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => pick(false),
                          icon: const Icon(Icons.image_outlined),
                          label: const Text('صورة'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => pick(true),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('PDF'),
                        ),
                      ],
                    ),
                    if (path != null)
                      Text(isPdf ? 'أُرفق ملف PDF' : 'أُرفقت صورة'),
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
                  child: const Text('حفظ المتن'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (ok != true || (text.text.trim().isEmpty && path == null)) return;
    try {
      await appState.addMatnWird(
        text: text.text,
        sourcePath: path,
        isPdf: isPdf,
      );
      onSelected();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ المرفق.')),
      );
    }
  }

  void _showAttachment(BuildContext context, MatnWird wird) {
    final file = appState.matnFile(wird.attachment!);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('الورد ${wird.number}')),
          body: !File(file.path).existsSync()
              ? const Center(child: Text('المرفق غير موجود على هذا الجهاز.'))
              : wird.isPdf
                  ? PdfViewer.file(file.path)
                  : InteractiveViewer(
                      maxScale: 5,
                      child: Center(child: Image.file(file)),
                    ),
        ),
      ),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: AppConstants.fontFamily,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = appState.counterState;
    final today = state.todaySequence(DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _title('ورد اليوم')),
            TextButton.icon(
              onPressed: () => _add(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('متن جديد'),
            ),
          ],
        ),
        if (today.isEmpty)
          const Text('احفظ متناً جديداً ليبدأ تسلسل الحفظ والمراجعة.')
        else ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('مراجعة كل الأوراد السابقة'),
            subtitle: const Text('وإلا فآخر وردين'),
            value: state.reviewAll,
            onChanged: appState.setMatnReviewAll,
          ),
          for (final (wird, isReview) in today)
            Card(
              color: state.activeWirdId == wird.id
                  ? AppConstants.primaryLight
                  : null,
              child: ListTile(
                title: Text(
                  '${isReview ? 'مراجعة' : 'الحفظ الجديد'}: الورد ${wird.number}',
                ),
                subtitle: Text(
                  [
                    if (wird.text.isNotEmpty) wird.text,
                    if (wird.doneOn(DateTime.now())) 'تم تكراره اليوم',
                  ].join('\n'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () async {
                  await appState.selectMatnWird(wird.id);
                  onSelected();
                },
                trailing: wird.attachment == null
                    ? null
                    : IconButton(
                        tooltip: 'فتح المرفق',
                        icon: Icon(
                          wird.isPdf
                              ? Icons.picture_as_pdf_outlined
                              : Icons.image_outlined,
                        ),
                        onPressed: () => _showAttachment(context, wird),
                      ),
              ),
            ),
          _title('سجل التكرار'),
          for (final wird in state.wirds)
            ExpansionTile(
              key: ValueKey(wird.id),
              title: Text('الورد ${wird.number}: تم تكراره ${wird.total} مرة'),
              subtitle: wird.text.isEmpty
                  ? null
                  : Text(wird.text,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
              children: [
                for (final (i, r) in wird.repetitions.indexed)
                  ListTile(
                    dense: true,
                    title: Text(
                      '${i == 0 ? 'الحفظ' : 'مراجعة $i'}: ${r.count} مرة',
                    ),
                    trailing: Text(DateFormatter.formatDateTimeShort(r.at)),
                  ),
                TextButton(
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'حذف الورد',
                      message:
                          'سيُحذف الورد ${wird.number} وسجل تكراره نهائياً.',
                    );
                    if (ok) await appState.deleteMatnWird(wird.id);
                  },
                  child: const Text('حذف الورد'),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
