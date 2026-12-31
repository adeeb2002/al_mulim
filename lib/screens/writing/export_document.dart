import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../features/writing/docx_exporter.dart';
import '../../features/writing/pdf_exporter.dart';
import '../../features/writing/writing_document.dart';
import '../../features/writing/writing_features.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';

enum _Target { library, myBooks, device, docx, txt, json }

String _safeName(String title) =>
    title.replaceAll(RegExp(r'[\\/:*?"<>|\n]'), ' ').trim();

/// تصدير المستند: PDF إلى المكتبة أو مصنفاتي أو الجهاز، أو نص ونسخة احتياطية
Future<void> exportDocument(BuildContext context, WritingDocument doc) async {
  final appState = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  var quality = PdfQuality.standard;

  final target = await showModalBottomSheet<_Target>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (appState.hasFeature(WritingFeature.pdfExport)) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final q in PdfQuality.values)
                      ChoiceChip(
                        label: Text('جودة ${q.label}'),
                        selected: quality == q,
                        onSelected: (_) => setSheet(() => quality = q),
                      ),
                  ],
                ),
                for (final (value, icon, label) in const [
                  (_Target.myBooks, Icons.auto_stories_outlined, 'PDF إلى مصنفاتي'),
                  (_Target.library, Icons.local_library_outlined, 'PDF إلى المكتبة'),
                  (_Target.device, Icons.save_alt_rounded, 'حفظ PDF على الجهاز'),
                ])
                  ListTile(
                    leading: Icon(icon),
                    title: Text(label),
                    onTap: () => Navigator.pop(ctx, value),
                  ),
              ],
              if (appState.hasFeature(WritingFeature.fileImportExport)) ...[
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('حفظ Word (DOCX)'),
                  onTap: () => Navigator.pop(ctx, _Target.docx),
                ),
                ListTile(
                  leading: const Icon(Icons.text_snippet_outlined),
                  title: const Text('حفظ نص (TXT)'),
                  onTap: () => Navigator.pop(ctx, _Target.txt),
                ),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('نسخة احتياطية (JSON)'),
                  subtitle: const Text('بالتنسيق كاملاً، دون ملفات الصور'),
                  onTap: () => Navigator.pop(ctx, _Target.json),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
  if (target == null || !context.mounted) return;

  Future<void> save(String ext, List<int> bytes, String done) async {
    final uri = await FilePicker.saveFile(
      fileName: '${_safeName(doc.title)}.$ext',
      bytes: Uint8List.fromList(bytes),
    );
    if (uri != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  final progress = ValueNotifier<String>('جارٍ التجهيز...');
  var dialogOpen = false;
  try {
    if (target == _Target.docx) {
      await save('docx', await exportDocx(doc, appState.writingDir),
          'حُفظ ملف Word.');
      return;
    }
    if (target == _Target.txt) {
      await save('txt', utf8.encode(doc.plainText), 'حُفظ الملف النصي.');
      return;
    }
    if (target == _Target.json) {
      await save('json', utf8.encode(jsonEncode(doc.toJson())),
          'حُفظت النسخة الاحتياطية.');
      return;
    }

    dialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: progress,
                  builder: (_, text, _) => Text(text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final bytes = await exportPdf(
      doc,
      appState.writingDir,
      quality: quality,
      onProgress: (done, total) =>
          progress.value = 'تصدير الصفحة $done من $total',
    );
    navigator.pop();
    dialogOpen = false;

    if (target == _Target.device) {
      await save('pdf', bytes, 'حُفظ ملف PDF.');
      return;
    }
    final temp = await Directory.systemTemp.createTemp('al_mulim_export');
    final file = File(p.join(temp.path, 'export.pdf'));
    await file.writeAsBytes(bytes);
    await appState.addPdfBook(
      sourcePath: file.path,
      title: doc.title,
      collection: target == _Target.library
          ? BookCollection.library
          : BookCollection.myBooks,
    );
    await temp.delete(recursive: true);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'أُضيف PDF إلى ${target == _Target.library ? 'المكتبة' : 'مصنفاتي'}.',
        ),
      ),
    );
  } catch (_) {
    if (dialogOpen) navigator.pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذّر التصدير. مستندك محفوظ كما هو.')),
    );
  }
}
