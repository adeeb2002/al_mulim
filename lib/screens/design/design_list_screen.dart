import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../features/design/design_export.dart';
import '../../features/design/design_project.dart';
import '../../features/design/design_templates.dart';
import '../../features/writing/writing_features.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import 'design_editor_screen.dart';
import 'design_widgets.dart';

/// تبويب «التصميم»: قائمة المشاريع
class DesignListScreen extends StatefulWidget {
  const DesignListScreen({super.key});

  @override
  State<DesignListScreen> createState() => _DesignListScreenState();
}

class _DesignListScreenState extends State<DesignListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      final id = app.openDesignId;
      if (id != null && app.findDesign(id) != null) _open(id);
    });
  }

  void _open(String id) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DesignEditorScreen(designId: id),
        ),
      );

  Future<void> _create() async {
    final app = context.read<AppState>();
    final size = await pickOption(context, 'مقاس التصميم', {
      for (final name in designSizes.keys) name: name,
    });
    if (size == null) return;
    final (width, height) = designSizes[size]!;
    final now = DateTime.now();
    final project = DesignProject(
      id: '',
      title: 'تصميم بلا عنوان',
      width: width,
      height: height,
      createdAt: now,
      updatedAt: now,
    );
    if (app.hasFeature(WritingFeature.templates)) {
      project.pages[0] = buildTemplate('cover', project, app.brandKit);
    }
    final added = await app.addDesign(project);
    if (mounted) _open(added.id);
  }

  Future<void> _fromDocument() async {
    final app = context.read<AppState>();
    final docs = app.documents;
    if (docs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مستندات بعد.')),
      );
      return;
    }
    final id = await pickOption(context, 'اختر المستند', {
      for (final d in docs) d.id: d.title,
    });
    if (id == null) return;
    final doc = app.findDocument(id)!;
    final now = DateTime.now();
    final project = DesignProject(
      id: '',
      title: doc.title,
      width: doc.setup.width,
      height: doc.setup.height,
      margin: doc.setup.margin,
      createdAt: now,
      updatedAt: now,
    );
    final pages = await pagesFromDocument(doc, project, app.writingDir);
    project.pages
      ..clear()
      ..addAll(pages);
    final added = await app.addDesign(project);
    if (mounted) _open(added.id);
  }

  Future<void> _import() async {
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (picked?.path == null) return;
      final project = await importDesignPackage(
        await File(picked!.path!).readAsBytes(),
        app.writingDir,
      );
      final added = await app.addDesign(project);
      if (mounted) _open(added.id);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر استيراد الحزمة.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final designs = app.designs;
    return Scaffold(
      backgroundColor: AppConstants.pureWhite,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'design',
        onPressed: _create,
        icon: const Icon(Icons.add_rounded),
        label: const Text('تصميم جديد'),
      ),
      body: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'التصاميم (${designs.length})',
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'تصميم من مستند',
                icon: const Icon(Icons.description_outlined),
                onPressed: _fromDocument,
              ),
              IconButton(
                tooltip: 'استيراد حزمة',
                icon: const Icon(Icons.unarchive_outlined),
                onPressed: _import,
              ),
            ],
          ),
          Expanded(
            child: designs.isEmpty
                ? const Center(child: Text('لا توجد تصاميم بعد.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    itemCount: designs.length,
                    itemBuilder: (_, i) {
                      final d = designs[i];
                      return Card(
                        child: ListTile(
                          title: Text(d.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${d.pages.length} صفحة · '
                            '${DateFormatter.formatDateTimeShort(d.updatedAt)} · '
                            '${app.designStatus(d.id)}',
                          ),
                          onTap: () => _open(d.id),
                          trailing: IconButton(
                            tooltip: 'حذف التصميم',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              final ok = await confirmAction(
                                context,
                                title: 'حذف التصميم',
                                message:
                                    'سيُحذف «${d.title}» من كل أجهزتك نهائياً.',
                              );
                              if (ok) await app.deleteDesign(d.id);
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
