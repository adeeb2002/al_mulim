import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../features/writing/embeds.dart';
import '../../features/writing/page_renderer.dart';
import '../../features/writing/writing_document.dart';
import '../../features/writing/writing_features.dart';
import '../../features/writing/writing_fonts.dart';
import '../../state/app_state.dart';
import '../../widgets/controller_scope.dart';
import 'comments_sheet.dart';
import 'editor_embeds.dart';
import 'editor_toolbar.dart';
import 'export_document.dart';
import 'find_replace_bar.dart';
import 'page_preview_screen.dart';
import 'page_setup_sheet.dart';
import 'table_editor.dart';

/// محرر المستند: يحفظ تلقائياً، ويعود إلى موضع المؤشر والتمرير والتكبير
class DocumentEditorScreen extends StatefulWidget {
  const DocumentEditorScreen({super.key, required this.documentId});

  final String documentId;

  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen>
    with WidgetsBindingObserver {
  static const _saveDelay = Duration(milliseconds: 600);

  late final AppState _app;
  late final QuillController _controller;
  late final ScrollController _scroll;
  late final TextEditingController _title;
  late PageSetup _setup;
  late List<DocComment> _comments;
  final _focus = FocusNode();
  StreamSubscription<DocChange>? _changes;
  Timer? _debounce;

  /// لا نكتب فوق المخزَّن إلا إن عدّل المستخدم شيئاً
  bool _dirty = false;
  bool _finding = false;
  bool _closing = false;
  double _zoom = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _app = context.read<AppState>();
    final doc = _app.findDocument(widget.documentId)!;
    final position = _app.documentPosition(doc.id);
    final document = Document.fromJson(doc.ops);
    final offset = ((position['offset'] as num?)?.toInt() ?? 0)
        .clamp(0, document.length - 1);
    _controller = QuillController(
      document: document,
      selection: TextSelection.collapsed(offset: offset),
    )..readOnly = position['readOnly'] == true;
    _scroll = ScrollController(
      initialScrollOffset: (position['scroll'] as num?)?.toDouble() ?? 0,
    )..addListener(_markPosition);
    _zoom = (position['zoom'] as num?)?.toDouble() ?? 1;
    _title = TextEditingController(text: doc.title);
    _setup = doc.setup;
    _comments = doc.comments;
    _changes = _controller.document.changes.listen((_) => _edited());
    _controller.addListener(_markPosition);
    unawaited(_savePosition());
  }

  Timer? _positionDebounce;

  void _markPosition() {
    _positionDebounce?.cancel();
    _positionDebounce = Timer(_saveDelay, _savePosition);
  }

  Future<void> _savePosition() => _app.saveWritingSession(
        openId: _closing ? null : widget.documentId,
        documentId: widget.documentId,
        position: {
          'offset': _controller.selection.baseOffset,
          'scroll': _scroll.hasClients ? _scroll.offset : 0,
          'zoom': _zoom,
          'readOnly': _controller.readOnly,
        },
      );

  void _edited() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(_saveDelay, _flush);
  }

  Future<void> _flush() async {
    _debounce?.cancel();
    if (!_dirty) return;
    _dirty = false;
    await _app.saveDocument(
      widget.documentId,
      title: _title.text.trim().isEmpty ? 'مستند بلا عنوان' : _title.text.trim(),
      ops: _controller.document.toDelta().toJson(),
      setup: _setup,
      comments: _comments,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    unawaited(_flush());
    unawaited(_savePosition());
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    final navigator = Navigator.of(context);
    _positionDebounce?.cancel();
    await _flush();
    await _savePosition();
    navigator.pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _positionDebounce?.cancel();
    _changes?.cancel();
    _controller.dispose();
    _scroll.dispose();
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// يضع العنصر في سطر مستقل
  void _insertBlock(Embeddable embed) {
    final selection = _controller.selection;
    var at = selection.start;
    _controller.replaceText(at, selection.end - at, '',
        TextSelection.collapsed(offset: at));
    var text = _controller.document.toPlainText();
    if (at > 0 && text[at - 1] != '\n') {
      _controller.replaceText(at, 0, '\n', TextSelection.collapsed(offset: ++at));
    }
    _controller.replaceText(at, 0, embed, TextSelection.collapsed(offset: at + 1));
    text = _controller.document.toPlainText();
    if (text[at + 1] != '\n') {
      _controller.replaceText(at + 1, 0, '\n', null);
    }
    _controller.updateSelection(
      TextSelection.collapsed(offset: at + 2),
      ChangeSource.local,
    );
  }

  Future<void> _insertImage() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFile(type: FileType.image);
      if (picked?.path == null) return;
      final name = await _app.importWritingImage(picked!.path!);
      if (mounted) _insertBlock(BlockEmbed.image(name));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر إدراج الصورة.')),
      );
    }
  }

  /// الإشارات المرجعية في المستند مع موضع كل منها
  List<(Bookmark, int)> _bookmarks() {
    final found = <(Bookmark, int)>[];
    var offset = 0;
    for (final op in _controller.document.toDelta().toList()) {
      final data = op.data;
      if (data is Map && data['bookmark'] != null) {
        found.add((Bookmark.parse(data['bookmark']), offset));
      }
      offset += op.length ?? 0;
    }
    return found;
  }

  void _goTo(int offset) {
    _focus.requestFocus();
    _controller.updateSelection(
      TextSelection.collapsed(
        offset: offset.clamp(0, _controller.document.length - 1),
      ),
      ChangeSource.local,
    );
  }

  void _openLink(String url) {
    if (url.startsWith(bookmarkLinkPrefix)) {
      final id = url.substring(bookmarkLinkPrefix.length);
      for (final (mark, offset) in _bookmarks()) {
        if (mark.id == id) return _goTo(offset);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الإشارة المرجعية لم تعد موجودة.')),
      );
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null) unawaited(launchUrl(uri).then((_) {}, onError: (_) {}));
  }

  Future<void> _addBookmark() async {
    final field = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [field],
        child: AlertDialog(
          title: const Text('إشارة مرجعية'),
          content: TextField(
            controller: field,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'اسمها'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, field.text.trim()),
              child: const Text('إدراج'),
            ),
          ],
        ),
      ),
    );
    if (name == null || name.isEmpty) return;
    final id = 'bm_${DateTime.now().microsecondsSinceEpoch}';
    _insertBlock(BlockEmbed('bookmark', Bookmark(id, name).data));
  }

  Future<void> _insertTable() async {
    final table = await Navigator.of(context).push<TableData>(
      MaterialPageRoute(
        builder: (_) => TableEditorScreen(table: TableData.blank(3, 3)),
      ),
    );
    if (table != null) _insertBlock(BlockEmbed('table', table.data));
  }

  Future<void> _openComments() {
    final selection = _controller.selection;
    final text = _controller.document.toPlainText();
    return showCommentsSheet(
      context,
      comments: _comments,
      quote: selection.isCollapsed
          ? ''
          : text.substring(selection.start, selection.end),
      offset: selection.start,
      readOnly: _controller.readOnly,
      onChanged: (next) {
        _comments = next;
        _edited();
      },
      onOpen: (c) => _goTo(c.locate(_controller.document.toPlainText())),
    );
  }

  Future<void> _editLink() async {
    if (_controller.selection.isCollapsed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حدّد النص الذي تريد ربطه أولاً.')),
      );
      return;
    }
    final current =
        _controller.getSelectionStyle().attributes['link']?.value as String?;
    final field = TextEditingController(
      text: current != null && current.startsWith(bookmarkLinkPrefix)
          ? ''
          : current,
    );
    final marks = _bookmarks();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [field],
        child: AlertDialog(
          title: const Text('رابط'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: field,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(hintText: 'https://'),
                ),
                if (marks.isNotEmpty) const Text('أو إلى إشارة في المستند:'),
                for (final (mark, _) in marks)
                  ListTile(
                    leading: const Icon(Icons.bookmark_rounded),
                    title: Text(mark.name),
                    onTap: () => Navigator.pop(
                      ctx,
                      '$bookmarkLinkPrefix${mark.id}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('إزالة الرابط'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, field.text.trim()),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (url == null) return;
    _controller.formatSelection(
      Attribute.fromKeyValue('link', url.isEmpty ? null : url),
    );
  }

  WritingDocument _current() => _app.findDocument(widget.documentId)!;

  DefaultStyles _styles() {
    DefaultTextBlockStyle block(
      double size,
      FontWeight weight,
      double height, [
      int heading = 0,
    ]) =>
        DefaultTextBlockStyle(
          TextStyle(
            fontFamily: AppConstants.fontFamily,
            fontFamilyFallback: writingFontFallback,
            fontSize: size,
            fontWeight: weight,
            height: height,
            color: (heading == 0
                    ? null
                    : parseColor(_setup.headingColors[heading - 1])) ??
                AppConstants.inkColor,
          ),
          const HorizontalSpacing(0, 0),
          VerticalSpacing(_setup.spacingBefore, _setup.paragraphSpacing),
          const VerticalSpacing(0, 0),
          null,
        );
    final body = block(16, FontWeight.w400, _setup.lineHeight);
    return DefaultStyles(
      paragraph: body,
      align: body,
      indent: body,
      h1: block(24, FontWeight.w700, _setup.lineHeight, 1),
      h2: block(20, FontWeight.w700, _setup.lineHeight, 2),
      h3: block(18, FontWeight.w700, _setup.lineHeight, 3),
      lists: DefaultListBlockStyle(
        body.style,
        body.horizontalSpacing,
        body.verticalSpacing,
        body.lineSpacing,
        null,
        null,
      ),
      lineHeightTight: block(16, FontWeight.w400, 1.15),
      lineHeightOneAndHalf: block(16, FontWeight.w400, 1.5),
      lineHeightDouble: block(16, FontWeight.w400, 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final has = appState.hasFeature;
    final reading = _controller.readOnly;
    final zoom = has(WritingFeature.zoom) ? _zoom : 1.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: AppConstants.pureWhite,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'رجوع',
            onPressed: _close,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                readOnly: reading,
                onChanged: (_) => _edited(),
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  hintText: 'عنوان المستند',
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
              Text(
                appState.documentStatus(widget.documentId),
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 11,
                  color: AppConstants.mutedInkColor,
                ),
              ),
            ],
          ),
          actions: [
            if (has(WritingFeature.readMode))
              IconButton(
                tooltip: reading ? 'وضع التحرير' : 'وضع القراءة',
                icon: Icon(
                    reading ? Icons.edit_outlined : Icons.menu_book_outlined),
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    _controller.readOnly = !reading;
                    _finding = false;
                  });
                  _markPosition();
                },
              ),
            PopupMenuButton<String>(
              tooltip: 'خيارات',
              onSelected: (value) async {
                await _flush();
                if (!context.mounted) return;
                switch (value) {
                  case 'comments':
                    await _openComments();
                  case 'setup':
                    await showPageSetupSheet(context, _setup, (next) {
                      setState(() => _setup = next);
                      _edited();
                    });
                  case 'preview':
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PagePreviewScreen(
                          document: _current(),
                          imagesDir: _app.writingDir,
                        ),
                      ),
                    );
                  case 'export':
                    await exportDocument(context, _current());
                }
              },
              itemBuilder: (_) => [
                if (!reading)
                  const PopupMenuItem(
                      value: 'setup', child: Text('إعداد الصفحة')),
                if (has(WritingFeature.comments))
                  const PopupMenuItem(
                      value: 'comments', child: Text('التعليقات')),
                if (has(WritingFeature.preview))
                  const PopupMenuItem(
                      value: 'preview', child: Text('معاينة الصفحات')),
                if (has(WritingFeature.pdfExport) ||
                    has(WritingFeature.fileImportExport))
                  const PopupMenuItem(value: 'export', child: Text('تصدير')),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (!reading)
                EditorToolbar(
                  controller: _controller,
                  has: has,
                  onFind: () => setState(() => _finding = !_finding),
                  onInsertImage: _insertImage,
                  onInsertEmbed: (type) =>
                      _insertBlock(BlockEmbed(type, 'true')),
                  onLink: _editLink,
                  onInsertTable: _insertTable,
                  onBookmark: _addBookmark,
                  onComments: _openComments,
                ),
              if (_finding && !reading && has(WritingFeature.findReplace))
                FindReplaceBar(
                  controller: _controller,
                  onClose: () => setState(() => _finding = false),
                ),
              const Divider(height: 1),
              Expanded(
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(zoom)),
                  child: QuillEditor(
                    controller: _controller,
                    focusNode: _focus,
                    scrollController: _scroll,
                    config: QuillEditorConfig(
                      padding: const EdgeInsets.all(18),
                      expands: true,
                      placeholder: 'ابدأ الكتابة هنا...',
                      customStyles: _styles(),
                      onLaunchUrl: _openLink,
                      embedBuilders: [
                        ImageEmbed(_app.writingDir),
                        const TableEmbed(),
                        const BookmarkEmbed(),
                        const DividerEmbed(),
                        const PageBreakEmbed(),
                      ],
                    ),
                  ),
                ),
              ),
              if (has(WritingFeature.zoom))
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Text('${(_zoom * 100).round()}%'),
                      Expanded(
                        child: Slider(
                          value: _zoom,
                          min: 0.7,
                          max: 2,
                          divisions: 13,
                          onChanged: (v) => setState(() => _zoom = v),
                          onChangeEnd: (_) => _markPosition(),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
