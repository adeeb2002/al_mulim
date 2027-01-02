import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/studio_doc.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import 'pages_editor_screen.dart';
import 'studio_embeds.dart';
import 'writing_editor_screen.dart';

List<Map<String, dynamic>> _outline(List<(String, int)> lines) => [
      for (final (text, level) in lines) ...[
        {'insert': text},
        {
          'insert': '\n',
          if (level > 0) 'attributes': {'header': level},
        },
        {'insert': '\n'},
      ],
    ];

/// قوالب البداية
final Map<String, List<Map<String, dynamic>>> studioTemplates = {
  'مستند فارغ': [
    {'insert': '\n'},
  ],
  'مقدمة كتاب': _outline(const [
    ('بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ', 0),
    ('مقدمة', 1),
    ('الحمد لله رب العالمين، والصلاة والسلام على رسول الله، أما بعد:', 0),
    ('سبب التأليف', 2),
    ('منهج الكتاب', 2),
    ('خطة الكتاب', 2),
  ]),
  'شرح متن': _outline(const [
    ('شرح المتن', 1),
    ('— تمهيد —', 0),
    ('قال المصنف:', 2),
    ('قال الشارح:', 2),
    ('فوائد', 2),
  ]),
  'تعليقات وحواشٍ': _outline(const [
    ('تعليقات على الكتاب', 1),
    ('الموضع:', 2),
    ('التعليق:', 0),
  ]),
  'خطبة': _outline(const [
    ('خطبة', 1),
    ('الحمد لله نحمده ونستعينه ونستغفره، أما بعد:', 0),
    ('الخطبة الأولى', 2),
    ('الخطبة الثانية', 2),
    ('الدعاء', 2),
  ]),
  'درس علمي': _outline(const [
    ('عنوان الدرس', 1),
    ('— تمهيد —', 0),
    ('مسائل الدرس', 2),
    ('فوائد', 2),
    ('أسئلة للمراجعة', 2),
  ]),
  'بحث علمي': _outline(const [
    ('عنوان البحث', 1),
    ('المقدمة', 2),
    ('المبحث الأول', 2),
    ('المبحث الثاني', 2),
    ('الخاتمة والنتائج', 2),
    ('المصادر والمراجع', 2),
  ]),
  'رسالة': _outline(const [
    ('بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ', 0),
    ('إلى الأخ الكريم:', 0),
    ('السلام عليكم ورحمة الله وبركاته، وبعد:', 0),
    ('والله يحفظكم ويرعاكم.', 0),
  ]),
  'تلخيص كتاب': _outline(const [
    ('تلخيص كتاب', 1),
    ('بيانات الكتاب', 2),
    ('أهم المسائل', 2),
    ('الفوائد المنتقاة', 2),
  ]),
  'فهرس وأبواب': _outline(const [
    ('فهرس الكتاب', 1),
    ('الباب الأول: ', 1),
    ('الفصل الأول: ', 2),
    ('الباب الثاني: ', 1),
    ('الخاتمة', 1),
  ]),
};

/// قسم «الكتابة»: المستندات، ووضع الصفحات المصمَّمة، مع مؤشر حالة المزامنة
/// وشريط استكمال سريع لآخر عمل.
class WritingScreen extends StatelessWidget {
  const WritingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final session = appState.writingSession;
    final lastTab = (session['lastTab'] as int?) == 1 ? 1 : 0;
    final lastDoc = appState.findItem(session['lastDocId'] as String?);
    final lastDesign = appState.findItem(session['lastDesignId'] as String?);
    final resumeItem = lastTab == 1 ? (lastDesign ?? lastDoc) : (lastDoc ?? lastDesign);
    final resumeIsDesign =
        resumeItem != null && resumeItem['kind'] == 'pages';

    return DefaultTabController(
      length: 2,
      initialIndex: lastTab,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppConstants.surfaceSubtle,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Icon(
                  switch (appState.syncStatusLabel) {
                    'تم الحفظ سحابياً' => Icons.cloud_done_outlined,
                    'بانتظار المزامنة' => Icons.cloud_upload_outlined,
                    'جارٍ المزامنة…' => Icons.sync_rounded,
                    _ => Icons.save_outlined,
                  },
                  size: 16,
                  color: AppConstants.primaryColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    appState.syncStatusLabel,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 12,
                      color: AppConstants.mutedInkColor,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات المزامنة والاستيراد',
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  onSelected: (v) async {
                    if (v == 'wifi') {
                      await appState.setGeneralWifiOnly(!appState.generalWifiOnly);
                    } else if (v == 'import_json') {
                      final picked = await FilePicker.pickFile(
                        type: FileType.custom,
                        allowedExtensions: const ['json'],
                      );
                      final path = picked?.path;
                      if (path == null) return;
                      try {
                        final raw = await File(path).readAsString();
                        final map = jsonDecode(raw) as Map<String, dynamic>;
                        final id = await appState.saveItem('writing', {
                          'title': '${map['title'] ?? 'مستند مستورد'}',
                          'delta': jsonEncode(map['delta'] ?? [{'insert': '\n'}]),
                          if (map['settings'] is Map) 'settings': map['settings'],
                          if (map['comments'] is List) 'comments': map['comments'],
                        });
                        if (context.mounted) {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => WritingEditorScreen(draftId: id),
                            ),
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تعذّر قراءة ملف النسخة الاحتياطية.'),
                            ),
                          );
                        }
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(
                      value: 'wifi',
                      checked: appState.generalWifiOnly,
                      child: const Text('مزامنة عبر Wi-Fi فقط'),
                    ),
                    const PopupMenuItem(
                      value: 'import_json',
                      child: Text('استيراد نسخة احتياطية (JSON)'),
                    ),
                  ],
                ),
                if (resumeItem != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(
                      'استكمال: ${resumeItem['title']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => resumeIsDesign
                              ? PagesEditorScreen(
                                  itemId: resumeItem['id'] as String,
                                )
                              : WritingEditorScreen(
                                  draftId: resumeItem['id'] as String,
                                ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const TabBar(
            labelColor: AppConstants.primaryColor,
            indicatorColor: AppConstants.primaryColor,
            tabs: [Tab(text: 'المستندات'), Tab(text: 'الصفحات المصمَّمة')],
          ),
          const Expanded(
            // لا سحب بين التبويبين حتى يكون الانتقال باختيارك
            child: TabBarView(
              physics: NeverScrollableScrollPhysics(),
              children: [_DocumentsTab(), _PagesTab()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PagesTab extends StatelessWidget {
  const _PagesTab();

  Future<void> _open(BuildContext context, String id) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PagesEditorScreen(itemId: id),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final items = appState.itemsOf('pages');
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: items.isEmpty
          ? const Center(
              child: Text('صفحات متجاورة بتصميم حرّ. ابدأ بتصميم جديد.'),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
              children: [
                for (final item in items)
                  Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.auto_awesome_mosaic_outlined,
                        color: AppConstants.primaryColor,
                      ),
                      title: Text('${item['title']}'),
                      subtitle: Text(
                        'عدد الصفحات: ${(item['pages'] as List?)?.length ?? 1}',
                      ),
                      onTap: () => _open(context, item['id'] as String),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          switch (action) {
                            case 'to_doc':
                              final pages = (item['pages'] as List?)
                                      ?.map((p) => '$p')
                                      .join('\n') ??
                                  '';
                              final id = await appState.saveItem('writing', {
                                'title': '${item['title']}',
                                'delta': jsonEncode([
                                  {'insert': '$pages\n'},
                                ]),
                              });
                              if (context.mounted) {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        WritingEditorScreen(draftId: id),
                                  ),
                                );
                              }
                            case 'to_book':
                              final content = (item['pages'] as List?)
                                      ?.map((p) => '$p')
                                      .where((s) => s.trim().isNotEmpty)
                                      .join('\n\n') ??
                                  '';
                              if (content.isEmpty) return;
                              await appState.addTextBook(
                                title: '${item['title']}',
                                content: content,
                                collection: BookCollection.myBooks,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('أُضيف إلى مصنفاتي.'),
                                  ),
                                );
                              }
                            case 'delete':
                              final ok = await confirmAction(
                                context,
                                title: 'حذف التصميم',
                                message: 'هل تريد حذف «${item['title']}»؟',
                              );
                              if (ok) {
                                await appState.deleteItem(item['id'] as String);
                              }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'to_doc',
                            child: Text('تحويل إلى مستند'),
                          ),
                          PopupMenuItem(
                            value: 'to_book',
                            child: Text('نقل إلى مصنفاتي'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('حذف'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'pages',
        onPressed: () async {
          final title = await askText(context, 'عنوان التصميم', lines: 2);
          if (title == null || !context.mounted) return;
          final id = await appState.saveItem('pages', {
            'title': title.isEmpty ? 'تصميم' : title,
            'pages': [''],
          });
          if (context.mounted) await _open(context, id);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('تصميم جديد'),
      ),
    );
  }
}

class _DocumentsTab extends StatelessWidget {
  const _DocumentsTab();

  Future<void> _open(BuildContext context, String id) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WritingEditorScreen(draftId: id),
        ),
      );

  Future<void> _create(BuildContext context) async {
    final template = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final name in studioTemplates.keys)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(name),
                onTap: () => Navigator.pop(ctx, name),
              ),
          ],
        ),
      ),
    );
    if (template == null || !context.mounted) return;
    final title = await askText(
      context,
      'عنوان المستند',
      initial: template == 'مستند فارغ' ? '' : template,
      lines: 2,
    );
    if (title == null || !context.mounted) return;
    final id = await context.read<AppState>().saveItem('writing', {
      'title': title.isEmpty ? 'بلا عنوان' : title,
      'delta': jsonEncode(studioTemplates[template]),
    });
    if (context.mounted) await _open(context, id);
  }

  /// ينسخ المستند كتاباً في «مصنفاتي»، ويحدّث النسخة نفسها في المرات التالية
  Future<void> _toMyBooks(
    BuildContext context,
    Map<String, dynamic> draft,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final appState = context.read<AppState>();
    final content =
        studioText(jsonDecode('${draft['delta']}') as List<dynamic>);
    if (content.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('المستند فارغ.')));
      return;
    }
    final title = '${draft['title']}';
    final book = appState.findBook('${draft['bookId']}');
    if (book != null) {
      await appState.updateTextBook(
        id: book.id,
        title: title,
        content: content,
        author: book.author,
        category: book.category,
        coverColorValue: book.coverColorValue,
      );
    } else {
      final added = await appState.addTextBook(
        title: title,
        content: content,
        author: '${(draft['settings'] as Map?)?['author'] ?? ''}',
        collection: BookCollection.myBooks,
      );
      await appState.saveItem('writing', {
        'id': draft['id'],
        'bookId': added.id,
      });
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          book == null ? 'أُضيف إلى مصنفاتي.' : 'حُدّثت نسخته في مصنفاتي.',
        ),
      ),
    );
  }

  Future<void> _action(
    BuildContext context,
    String action,
    Map<String, dynamic> draft,
  ) async {
    final appState = context.read<AppState>();
    switch (action) {
      case 'rename':
        final title = await askText(
          context,
          'إعادة تسمية',
          initial: '${draft['title']}',
          lines: 2,
        );
        if (title != null && title.isNotEmpty) {
          await appState.saveItem('writing', {
            'id': draft['id'],
            'title': title,
          });
        }
      case 'copy':
        await appState.saveItem('writing', {
          'title': '${draft['title']} (نسخة)',
          'delta': draft['delta'],
          'settings': draft['settings'],
        });
      case 'book':
        await _toMyBooks(context, draft);
      case 'to_design':
        final content =
            studioText(jsonDecode('${draft['delta']}') as List<dynamic>);
        final chunks = content.isEmpty
            ? ['']
            : content.split(RegExp(r'\n--- صفحة جديدة ---\n'));
        final id = await appState.saveItem('pages', {
          'title': '${draft['title']}',
          'pages': chunks,
        });
        if (context.mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PagesEditorScreen(itemId: id),
            ),
          );
        }
      case 'delete':
        final ok = await confirmAction(
          context,
          title: 'حذف المستند',
          message: 'هل تريد حذف «${draft['title']}» نهائياً؟',
        );
        if (ok) await appState.deleteItem(draft['id'] as String);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drafts = context.watch<AppState>().itemsOf('writing');
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: drafts.isEmpty
          ? const Center(child: Text('لا مستندات بعد. ابدأ بمستند جديد.'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
              itemCount: drafts.length,
              itemBuilder: (_, i) {
                final draft = drafts[i];
                final updated = DateTime.tryParse('${draft['updatedAt']}');
                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.description_outlined,
                      color: AppConstants.primaryColor,
                    ),
                    title: Text('${draft['title']}'),
                    subtitle: updated == null
                        ? null
                        : Text(
                            'آخر حفظ: ${DateFormatter.formatGregorian(updated.toLocal())}',
                          ),
                    onTap: () => _open(context, draft['id'] as String),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) => _action(context, a, draft),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'rename',
                          child: Text('إعادة تسمية'),
                        ),
                        PopupMenuItem(value: 'copy', child: Text('نسخ')),
                        PopupMenuItem(
                          value: 'book',
                          child: Text('نقل/ربط إلى مصنفاتي'),
                        ),
                        PopupMenuItem(
                          value: 'to_design',
                          child: Text('تحويل إلى تصميم'),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('حذف')),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'documents',
        onPressed: () => _create(context),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('مستند جديد'),
      ),
    );
  }
}
