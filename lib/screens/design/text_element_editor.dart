import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';

import '../../features/writing/writing_features.dart';
import '../../features/writing/writing_fonts.dart';
import '../../state/app_state.dart';
import '../writing/editor_toolbar.dart';
import 'design_widgets.dart';

/// محرر نص الإطار بأدوات المستندات نفسها: التنسيق على التحديد وحده.
/// يعيد عمليات Delta عند الخروج.
class TextElementEditor extends StatefulWidget {
  const TextElementEditor({super.key, required this.ops});

  final List<dynamic> ops;

  @override
  State<TextElementEditor> createState() => _TextElementEditorState();
}

class _TextElementEditorState extends State<TextElementEditor> {
  late final QuillController _controller = QuillController(
    document: widget.ops.isEmpty ? Document() : Document.fromJson(widget.ops),
    selection: const TextSelection.collapsed(offset: 0),
  );
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// ما له مقابل من عناصر التصميم لا يُدرج داخل إطار النص
  static const _excluded = {
    WritingFeature.images,
    WritingFeature.tables,
    WritingFeature.dividers,
    WritingFeature.pageBreak,
    WritingFeature.comments,
    WritingFeature.bookmarks,
    WritingFeature.links,
    WritingFeature.findReplace,
  };

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _done() =>
      Navigator.pop(context, _controller.document.toDelta().toJson());

  Future<void> _styles() async {
    final app = context.read<AppState>();
    final saved = app.textStylesKit;
    final choice = await pickOption<String>(context, 'أنماط النص', {
      '': '+ حفظ تنسيق التحديد نمطاً',
      for (final name in saved.keys) name: 'تطبيق «$name»',
      for (final name in saved.keys) '-$name': 'حذف «$name»',
    });
    if (choice == null || !mounted) return;
    if (choice.isEmpty) {
      final name = await askText(context, 'اسم النمط');
      if (name == null || name.isEmpty || name.startsWith('-')) return;
      await app.saveTextStyle(name, {
        for (final a in _controller.getSelectionStyle().attributes.values)
          if (a.scope == AttributeScope.inline) a.key: a.value,
      });
    } else if (saved[choice] case final style?) {
      for (final e in style.entries) {
        final attribute = Attribute.fromKeyValue(e.key, e.value);
        if (attribute != null) _controller.formatSelection(attribute);
      }
    } else {
      await app.saveTextStyle(choice.substring(1), null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('نص الإطار'),
          actions: [
            IconButton(
              tooltip: 'أنماط محفوظة',
              icon: const Icon(Icons.style_outlined),
              onPressed: _styles,
            ),
            TextButton(onPressed: _done, child: const Text('تم')),
          ],
        ),
        body: Column(
          children: [
            EditorToolbar(
              controller: _controller,
              has: (f) => !_excluded.contains(f) && app.hasFeature(f),
              onFind: () {},
              onInsertImage: () {},
              onInsertEmbed: (_) {},
              onLink: () {},
              onInsertTable: () {},
              onBookmark: () {},
              onComments: () {},
            ),
            const Divider(height: 1),
            Expanded(
              child: QuillEditor(
                controller: _controller,
                focusNode: _focus,
                scrollController: _scroll,
                config: QuillEditorConfig(
                  padding: const EdgeInsets.all(16),
                  autoFocus: true,
                  expands: true,
                  customStyleBuilder: (attribute) => attribute.key == 'font'
                      ? TextStyle(
                          fontFamily: attribute.value as String?,
                          fontFamilyFallback: writingFontFallback,
                        )
                      : const TextStyle(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
