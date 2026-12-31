import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../features/design/design_export.dart';
import '../../features/design/design_project.dart';
import '../../features/writing/pdf_exporter.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import 'design_widgets.dart';

String _safeName(String title) =>
    title.replaceAll(RegExp(r'[\\/:*?"<>|\n]'), ' ').trim();

/// تصدير التصميم: PDF أو صور صفحات أو حزمة المشروع
Future<void> exportDesign(BuildContext context, DesignProject project) async {
  final app = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final target = await pickOption<String>(context, 'تصدير', const {
    'myBooks': 'PDF إلى مصنفاتي',
    'library': 'PDF إلى المكتبة',
    'device': 'حفظ PDF على الجهاز',
    'png': 'صفحات كصور PNG',
    'jpg': 'صفحات كصور JPG',
    'zip': 'حزمة المشروع (zip)',
  });
  if (target == null || !context.mounted) return;

  var quality = PdfQuality.standard;
  var pages = <int>[];
  if (const ['myBooks', 'library', 'device'].contains(target)) {
    final chosen = await pickOption(context, 'جودة PDF', const {
      PdfQuality.high: 'عالية الجودة',
      PdfQuality.standard: 'مضغوط (أصغر حجماً)',
    });
    if (chosen == null) return;
    quality = chosen;
  } else if (target != 'zip') {
    final chosen = await _pickPages(context, project.pages.length);
    if (chosen == null || chosen.isEmpty) return;
    pages = chosen;
  }
  if (!context.mounted) return;

  Future<void> save(String name, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(fileName: name, bytes: bytes);
    if (uri != null) {
      messenger.showSnackBar(SnackBar(content: Text('حُفظ $name')));
    }
  }

  final progress = ValueNotifier('جارٍ التجهيز...');
  var waiting = true;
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
  void done() {
    if (waiting) navigator.pop();
    waiting = false;
  }

  try {
    final name = _safeName(project.title);
    if (target == 'zip') {
      final bytes = await exportDesignPackage(project, app.writingDir);
      done();
      await save('$name.zip', bytes);
    } else if (target == 'png' || target == 'jpg') {
      final images = await exportDesignImages(
        project,
        app.writingDir,
        pages,
        jpg: target == 'jpg',
      );
      done();
      // صورة واحدة تُحفظ كما هي، وأكثر من صورة في ملف مضغوط
      images.length == 1
          ? await save(
              '$name-${images.keys.first}',
              Uint8List.fromList(images.values.first),
            )
          : await save('$name-images.zip', zipFiles(images));
    } else {
      final bytes = await exportDesignPdf(
        project,
        app.writingDir,
        quality: quality,
        onProgress: (i, n) => progress.value = 'تصدير الصفحة $i من $n',
      );
      done();
      if (target == 'device') {
        await save('$name.pdf', bytes);
        return;
      }
      final temp = await Directory.systemTemp.createTemp('al_mulim_design');
      final file = File(p.join(temp.path, 'export.pdf'));
      await file.writeAsBytes(bytes);
      await app.addPdfBook(
        sourcePath: file.path,
        title: project.title,
        collection: target == 'library'
            ? BookCollection.library
            : BookCollection.myBooks,
      );
      await temp.delete(recursive: true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'أُضيف PDF إلى ${target == 'library' ? 'المكتبة' : 'مصنفاتي'}.',
          ),
        ),
      );
    }
  } catch (_) {
    done();
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذّر التصدير. تصميمك محفوظ كما هو.')),
    );
  }
}

Future<List<int>?> _pickPages(BuildContext context, int count) {
  final chosen = {for (var i = 0; i < count; i++) i};
  return showDialog<List<int>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('الصفحات المطلوبة'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 6,
            children: [
              for (var i = 0; i < count; i++)
                FilterChip(
                  label: Text('${i + 1}'),
                  selected: chosen.contains(i),
                  onSelected: (v) =>
                      setState(() => v ? chosen.add(i) : chosen.remove(i)),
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
            onPressed: () => Navigator.pop(ctx, chosen.toList()..sort()),
            child: const Text('تصدير'),
          ),
        ],
      ),
    ),
  );
}
