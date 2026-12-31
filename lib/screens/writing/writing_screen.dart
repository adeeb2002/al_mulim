import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/docx_parser.dart';
import '../../features/writing/writing_document.dart';
import '../../features/writing/writing_features.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../design/design_list_screen.dart';
import 'document_editor_screen.dart';
import 'export_document.dart';

/// قسم «الكتابة»: تبويبا «المستندات» و«التصميم»
class WritingScreen extends StatelessWidget {
  const WritingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final enabled = app.hasFeature(WritingFeature.design);
    final design = enabled && app.designTabOpen;
    return Column(
      children: [
        if (enabled)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('المستندات')),
                ButtonSegment(value: true, label: Text('التصميم')),
              ],
              selected: {design},
              onSelectionChanged: (v) => app.setDesignTab(v.first),
            ),
          ),
        Expanded(
          child: design ? const DesignListScreen() : const DocumentListScreen(),
        ),
      ],
    );
  }
}

/// قائمة المستندات، ويعيد فتح ما كان مفتوحاً عند الإغلاق
class DocumentListScreen extends StatefulWidget {
  const DocumentListScreen({super.key});

  @override
  State<DocumentListScreen> createState() => _DocumentListScreenState();
}

class _DocumentListScreenState extends State<DocumentListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      final id = app.openDocumentId;
      if (id != null && app.findDocument(id) != null) _open(id);
    });
  }

  void _open(String id) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DocumentEditorScreen(documentId: id),
        ),
      );

  Future<void> _create() async {
    final doc = await context.read<AppState>().addDocument();
    if (mounted) _open(doc.id);
  }

  Future<void> _import() async {
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'docx', 'json'],
      );
      if (picked?.path == null) return;
      final file = File(picked!.path!);
      final name = p.basenameWithoutExtension(picked.name);
      final ext = p.extension(picked.name).toLowerCase();
      final WritingDocument doc;
      if (ext == '.json') {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final source = WritingDocument.fromJson({...data, 'id': 'import'});
        doc = await app.addDocument(
          title: source.title,
          ops: source.ops,
          setup: source.setup,
          comments: source.comments,
        );
      } else {
        final text = ext == '.docx'
            ? await compute(DocxParser.parse, await file.readAsBytes())
            : await file.readAsString();
        doc = await app.addDocument(
          title: name,
          ops: [
            {'insert': '${ArabicTextUtils.preserveTashkeelText(text)}\n'}
          ],
        );
      }
      if (mounted) _open(doc.id);
    } on DocxException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر استيراد الملف.')),
      );
    }
  }

  void _openFeatures() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Consumer<AppState>(
            builder: (_, app, _) => ListView(
              shrinkWrap: true,
              children: [
                SwitchListTile(
                  title: const Text('مزامنة المستندات عبر الواي فاي فقط'),
                  value: app.documentsWifiOnly,
                  onChanged: app.setDocumentsWifiOnly,
                ),
                const Divider(),
                const ListTile(title: Text('ميزات قسم الكتابة')),
                for (final f in WritingFeature.values)
                  SwitchListTile(
                    title: Text(f.label),
                    value: app.hasFeature(f),
                    onChanged: (v) => app.setFeature(f, v),
                  ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final docs = app.documents;
    return Scaffold(
      backgroundColor: AppConstants.pureWhite,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add_rounded),
        label: const Text('مستند جديد'),
      ),
      body: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'المستندات (${docs.length})',
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (app.hasFeature(WritingFeature.fileImportExport))
                IconButton(
                  tooltip: 'استيراد ملف',
                  icon: const Icon(Icons.file_open_outlined),
                  onPressed: _import,
                ),
              IconButton(
                tooltip: 'ميزات القسم',
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openFeatures,
              ),
            ],
          ),
          Expanded(
            child: docs.isEmpty
                ? const Center(child: Text('لا توجد مستندات بعد.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    itemCount: docs.length,
                    itemBuilder: (_, i) {
                      final doc = docs[i];
                      final excerpt = doc.plainText.trim();
                      return Card(
                        child: ListTile(
                          title: Text(doc.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${excerpt.isEmpty ? 'مستند فارغ' : excerpt}\n'
                            '${DateFormatter.formatDateTimeShort(doc.updatedAt)} · ${app.documentStatus(doc.id)}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _open(doc.id),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) async {
                              if (value == 'export') {
                                await exportDocument(context, doc);
                              } else if (await confirmAction(
                                context,
                                title: 'حذف المستند',
                                message:
                                    'سيُحذف «${doc.title}» من كل أجهزتك نهائياً.',
                              )) {
                                await app.deleteDocument(doc.id);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'export', child: Text('تصدير')),
                              PopupMenuItem(
                                  value: 'delete', child: Text('حذف')),
                            ],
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
