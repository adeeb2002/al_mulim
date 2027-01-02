import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/studio_doc.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import 'pages_editor_screen.dart';
import 'studio_embeds.dart';
import 'studio_pdf_renderer.dart';
import 'studio_sheets.dart';
import 'writing_theme.dart';

const _ordinals = [
  'الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع',
  'الثامن', 'التاسع', 'العاشر', 'الحادي عشر', 'الثاني عشر', 'الثالث عشر',
  'الرابع عشر', 'الخامس عشر',
];

/// محرر المستندات بأسلوب Word — يعمل 100% دون إنترنت مع حفظ تلقائي فوري
/// واستكمال من آخر نقطة، وشريط تنسيق يطبَّق على التحديد فقط.
class WritingEditorScreen extends StatefulWidget {
  const WritingEditorScreen({super.key, required this.draftId});

  final String draftId;

  @override
  State<WritingEditorScreen> createState() => _WritingEditorScreenState();
}

class _WritingEditorScreenState extends State<WritingEditorScreen>
    with WidgetsBindingObserver {
  late final AppState _appState = context.read<AppState>();
  late final QuillController _controller;
  late final ScrollController _scrollController;
  late String _title;
  late Map<String, dynamic> _settings;
  late List<Map<String, dynamic>> _comments;
  StreamSubscription<dynamic>? _changes;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _readingMode = false;
  double _zoom = 1.0;

  /// ناسخ التنسيق (Format Painter)
  Map<String, Attribute>? _copiedStyle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final draft = _appState.findItem(widget.draftId) ?? const {};
    _title = '${draft['title'] ?? 'بلا عنوان'}';
    _settings = {
      ...defaultStudioSettings,
      ...?(draft['settings'] as Map?)?.cast<String, dynamic>(),
    };
    _comments = [
      for (final c in (draft['comments'] as List?) ?? const [])
        if (c is Map) Map<String, dynamic>.from(c),
    ];
    _zoom = ((_settings['zoom'] as num?)?.toDouble() ?? 1.0).clamp(0.6, 2.0);
    _readingMode = draft['readingMode'] == true;
    final savedScroll = (draft['scrollOffset'] as num?)?.toDouble() ?? 0.0;
    _scrollController = ScrollController(initialScrollOffset: savedScroll);

    Document document;
    try {
      document = Document.fromJson(
        jsonDecode('${draft['delta']}') as List<dynamic>,
      );
    } catch (_) {
      document = Document();
    }
    _controller = QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _changes = _controller.document.changes.listen((_) {
      _dirty = true;
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(seconds: 2), _save);
    });

    // حفظ آخر مستند مفتوح لاستكماله تلقائياً عند إعادة فتح التطبيق
    unawaited(_appState.saveWritingSession({
      'lastTab': 0,
      'lastDocId': widget.draftId,
    }));
  }

  String get _delta => jsonEncode(_controller.document.toDelta().toJson());
  List<dynamic> get _ops => _controller.document.toDelta().toJson();

  Future<void> _save({bool force = false}) async {
    _saveTimer?.cancel();
    if ((!_dirty && !force) || _appState.findItem(widget.draftId) == null) return;
    _dirty = false;
    final scroll =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    await _appState.saveItem('writing', {
      'id': widget.draftId,
      'delta': _delta,
      'settings': {..._settings, 'zoom': _zoom},
      'comments': _comments,
      'scrollOffset': scroll,
      'readingMode': _readingMode,
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_save(force: true));
    _changes?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// يطبّق تنسيق الحجم على النص المحدد فقط (لا يؤثر على باقي المستند)
  void _adjustSelectionFontSize(double delta) {
    final sel = _controller.selection;
    if (!sel.isValid || sel.isCollapsed) {
      _message('حدّد النص أولاً لتغيير حجم خطه.');
      return;
    }
    final attrs = _controller.getSelectionStyle().attributes;
    final currentRaw = attrs[Attribute.size.key]?.value;
    final current = double.tryParse('$currentRaw') ??
        (_settings['size'] as num).toDouble();
    final next = (current + delta).clamp(10, 72).round();
    _controller.formatSelection(Attribute.fromKeyValue(Attribute.size.key, '$next'));
    _dirty = true;
  }

  Future<void> _pickSelectionFontSize() async {
    final sel = _controller.selection;
    if (!sel.isValid || sel.isCollapsed) {
      _message('حدّد النص أولاً لتغيير حجم خطه.');
      return;
    }
    final attrs = _controller.getSelectionStyle().attributes;
    var size = double.tryParse('${attrs[Attribute.size.key]?.value}') ??
        (_settings['size'] as num).toDouble();
    final chosen = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('حجم الخط للتحديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${size.round()} pt',
                style: TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: size.clamp(12, 40),
                  fontWeight: FontWeight.w700,
                ),
              ),
              Slider(
                min: 10,
                max: 64,
                divisions: 54,
                value: size.clamp(10, 64),
                onChanged: (v) => setState(() => size = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, size),
              child: const Text('تطبيق'),
            ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      _controller.formatSelection(
        Attribute.fromKeyValue(Attribute.size.key, '${chosen.round()}'),
      );
      _dirty = true;
    }
  }

  void _clearSelectionFormatting() {
    final sel = _controller.selection;
    if (!sel.isValid || sel.isCollapsed) {
      _message('حدّد النص أولاً لمسح تنسيقه.');
      return;
    }
    for (final key in <Attribute>[
      Attribute.bold,
      Attribute.italic,
      Attribute.underline,
      Attribute.strikeThrough,
      Attribute.color,
      Attribute.background,
      Attribute.size,
      Attribute.font,
    ]) {
      _controller.formatSelection(Attribute.clone(key, null));
    }
    _dirty = true;
  }

  void _toggleFormatPainter() {
    final sel = _controller.selection;
    if (_copiedStyle == null) {
      if (!sel.isValid || sel.isCollapsed) {
        _message('حدّد نصاً منسقاً أولاً لنسخ تنسيقه.');
        return;
      }
      setState(() {
        _copiedStyle = Map<String, Attribute>.from(
          _controller.getSelectionStyle().attributes,
        );
      });
      _message('نُسخ التنسيق. حدّد نصاً آخر ثم اضغط على الناسخ لتطبيقه.');
    } else {
      if (!sel.isValid || sel.isCollapsed) {
        setState(() => _copiedStyle = null);
        _message('أُلغي ناسخ التنسيق.');
        return;
      }
      for (final attr in _copiedStyle!.values) {
        _controller.formatSelection(attr);
      }
      setState(() => _copiedStyle = null);
      _dirty = true;
      _message('طُبّق التنسيق على التحديد.');
    }
  }

  Future<void> _pickSelectionColor({required bool background}) async {
    final sel = _controller.selection;
    if (!sel.isValid || sel.isCollapsed) {
      _message('حدّد النص أولاً لتلوينه.');
      return;
    }
    final picked = await pickStudioColor(
      context,
      title: background ? 'تظليل النص المحدد' : 'لون النص المحدد',
      colors: background ? studioHighlightColors : studioTextColors,
    );
    if (picked == null) return;
    final key = background ? Attribute.background : Attribute.color;
    if (picked == Colors.transparent) {
      _controller.formatSelection(Attribute.clone(key, null));
    } else {
      _controller.formatSelection(
        Attribute.fromKeyValue(key.key, colorToHex(picked)),
      );
    }
    _dirty = true;
  }

  void _stepMargin(double delta) {
    final current = (_settings['margin'] as num).toDouble();
    final next = (current + delta).clamp(0.5, 5.0);
    setState(() => _settings['margin'] = double.parse(next.toStringAsFixed(1)));
    _dirty = true;
    unawaited(_save(force: true));
  }

  /// «الباب الثالث: » بحسب ما سبقه من أبواب
  void _insertNumbered(String word, Attribute header) {
    final count = parseDelta(_ops)
        .where((b) => b.attrs['header'] != null && b.text.startsWith('$word '))
        .length;
    final ordinal =
        count < _ordinals.length ? _ordinals[count] : '${count + 1}';
    final plain = _controller.document.toPlainText();
    final at = _controller.selection.isValid
        ? _controller.selection.start
        : plain.length - 1;
    final lead = at > 0 && plain[at - 1] != '\n' ? '\n' : '';
    final text = '$word $ordinal: ';
    insertText(_controller, '$lead$text');
    _controller.formatText(at + lead.length, text.length, header);
  }

  Future<void> _insert(String what) async {
    switch (what) {
      case 'bab':
        _insertNumbered('الباب', Attribute.h1);
      case 'fasl':
        _insertNumbered('الفصل', Attribute.h2);
      case 'masala':
        _insertNumbered('مسألة', Attribute.h3);
      case 'pageBreak':
        insertEmbed(_controller, 'pageBreak', '{}');
      case 'divider':
        final style = await showModalBottomSheet<String>(
          context: context,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final entry in vectorDividerStyles.entries)
                  ListTile(
                    title: VectorDivider(style: entry.key),
                    subtitle: Text(entry.value, textAlign: TextAlign.center),
                    onTap: () => Navigator.pop(ctx, entry.key),
                  ),
              ],
            ),
          ),
        );
        if (style != null) {
          insertEmbed(
            _controller,
            'divider',
            jsonEncode({'style': style, 'color': AppConstants.primaryColor.toARGB32()}),
          );
        }
      case 'footnote':
        final text = await askText(context, 'نص الحاشية');
        if (text != null && text.isNotEmpty) {
          insertEmbed(_controller, 'footnote', text, block: false);
        }
      case 'table':
        final data = await askTable(context);
        if (data != null) insertEmbed(_controller, 'table', data);
      case 'bookmark':
        final label = await askText(context, 'اسم الإشارة المرجعية');
        if (label != null && label.isNotEmpty) {
          insertEmbed(
            _controller,
            'link',
            jsonEncode({'kind': 'bookmark', 'label': label, 'url': ''}),
          );
        }
      case 'link':
        final url = await askText(context, 'الرابط الخارجي (URL)', hint: 'https://...');
        if (url != null && url.isNotEmpty) {
          final label = await askText(context, 'عنوان الرابط', initial: url);
          insertEmbed(
            _controller,
            'link',
            jsonEncode({
              'kind': 'link',
              'label': (label ?? url).isEmpty ? url : label,
              'url': url,
            }),
          );
        }
      case 'figure':
        final data = await pickFigure();
        if (data != null) insertEmbed(_controller, 'figure', data);
      default:
        final text = await askText(context, what, lines: 8);
        if (text != null && text.isNotEmpty) {
          insertEmbed(
            _controller,
            'box',
            jsonEncode({'kind': what, 'text': text}),
          );
        }
    }
  }

  void _showCommentsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.55,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'ملاحظات وتعليقات جانبية (لا تظهر في التصدير)',
                          style: TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_comment_outlined),
                        onPressed: () async {
                          final note = await askText(ctx, 'ملاحظة جانبية جديدة');
                          if (note == null || note.isEmpty) return;
                          setSheetState(() {
                            _comments.add({
                              'text': note,
                              'at': DateTime.now().toIso8601String(),
                            });
                          });
                          _dirty = true;
                          await _save(force: true);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _comments.isEmpty
                      ? const Center(child: Text('لا ملاحظات جانبية بعد.'))
                      : ListView.builder(
                          itemCount: _comments.length,
                          itemBuilder: (_, i) => ListTile(
                            leading: const Icon(Icons.sticky_note_2_outlined),
                            title: Text('${_comments[i]['text']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () async {
                                final ok = await confirmAction(
                                  ctx,
                                  title: 'حذف الملاحظة',
                                  message: 'هل تريد حذف هذه الملاحظة الجانبية؟',
                                );
                                if (!ok) return;
                                setSheetState(() => _comments.removeAt(i));
                                _dirty = true;
                                await _save(force: true);
                              },
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportPdf({required bool highQuality}) async {
    _message('جارٍ تجهيز ملف PDF محلياً…');
    final bytes = await exportDocumentToPdf(
      title: _title,
      ops: _ops,
      settings: _settings,
      highQuality: highQuality,
    );
    if (!mounted) return;
    final path = await FilePicker.saveFile(
      fileName: '$_fileName.pdf',
      bytes: bytes,
    );
    if (path != null && mounted) _message('حُفظ ملف PDF على جهازك.');
  }

  Future<void> _sendToDesign() async {
    final plain = studioText(_ops);
    final chunks = plain.isEmpty
        ? ['']
        : plain.split(RegExp(r'\n--- صفحة جديدة ---\n'));
    final id = await _appState.saveItem('pages', {
      'title': _title,
      'pages': chunks,
      'style': {
        'font': const {
          'NotoNaskhArabic',
          'Amiri',
          'ArefRuqaa',
          'ReemKufi',
        }.contains(_settings['font'])
            ? _settings['font']
            : 'NotoNaskhArabic',
        'size': (_settings['size'] as num).toDouble(),
      },
    });
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PagesEditorScreen(itemId: id)),
    );
  }

  Future<void> _sendToMyBooks() async {
    final content = studioText(_ops);
    if (content.isEmpty) {
      _message('المستند فارغ.');
      return;
    }
    final draft = _appState.findItem(widget.draftId);
    final existing = _appState.findBook('${draft?['bookId']}');
    if (existing != null) {
      await _appState.updateTextBook(
        id: existing.id,
        title: _title,
        content: content,
        author: existing.author,
        category: existing.category,
        coverColorValue: existing.coverColorValue,
      );
    } else {
      final added = await _appState.addTextBook(
        title: _title,
        content: content,
        author: '${_settings['author'] ?? ''}',
        collection: BookCollection.myBooks,
      );
      await _appState.saveItem('writing', {
        'id': widget.draftId,
        'bookId': added.id,
      });
    }
    _message(existing == null ? 'أُضيف إلى مصنفاتي.' : 'حُدّث في مصنفاتي.');
  }

  Uint8List _docx() => buildDocx(
        title: _title,
        ops: _ops,
        settings: _settings,
        readImage: (path) {
          final file = File(path);
          return file.existsSync() ? file.readAsBytesSync() : null;
        },
      );

  String get _fileName => _title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();

  Future<void> _menu(String action) async {
    await _save(force: true);
    if (!mounted) return;
    try {
      switch (action) {
        case 'find':
          showFindReplace(context, _controller);
        case 'comments':
          _showCommentsSheet();
        case 'settings':
          final next = await editPageSettings(context, _settings);
          if (next != null && mounted) {
            setState(() => _settings = next);
            _dirty = true;
            await _save(force: true);
          }
        case 'preview':
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => StudioPreview(
                title: _title,
                ops: _ops,
                settings: _settings,
              ),
            ),
          );
        case 'pdf':
          await _exportPdf(highQuality: true);
        case 'pdf_std':
          await _exportPdf(highQuality: false);
        case 'to_design':
          await _sendToDesign();
        case 'to_my_books':
          await _sendToMyBooks();
        case 'json_backup':
          final payload = jsonEncode({
            'title': _title,
            'delta': _ops,
            'settings': _settings,
            'comments': _comments,
          });
          final path = await FilePicker.saveFile(
            fileName: '$_fileName.json',
            bytes: utf8.encode(payload),
          );
          if (path != null && mounted) _message('حُفظت النسخة الاحتياطية (JSON).');
        case 'stats':
          final stats = studioStats(_ops, _settings);
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('إحصاء المستند'),
              content: Text(
                'الكلمات: ${stats.words}\n'
                'الأسطر (تقديرياً): ${stats.lines}\n'
                'الصفحات (تقديرياً): ${stats.pages}',
              ),
            ),
          );
        case 'save':
          final path = await FilePicker.saveFile(
            fileName: '$_fileName.docx',
            bytes: _docx(),
          );
          if (path != null && mounted) _message('حُفظ ملف Word.');
        case 'share':
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile.fromData(_docx())],
              fileNameOverrides: ['$_fileName.docx'],
            ),
          );
        case 'text':
          await SharePlus.instance.share(
            ShareParams(
              files: [
                XFile.fromData(
                  utf8.encode(studioText(_ops)),
                  mimeType: 'text/plain',
                ),
              ],
              fileNameOverrides: ['$_fileName.txt'],
            ),
          );
        case 'copy':
          await copyStudioText(_delta);
          if (mounted) _message('نُسخ النص مع ترقيمه وعناوينه.');
      }
    } catch (e) {
      if (mounted) _message('تعذّر تنفيذ العملية. يرجى المحاولة مجدداً.');
    }
  }

  PopupMenuButton<String> _popup(
    IconData icon,
    String tooltip,
    Map<String, String> items,
    ValueChanged<String> onSelected,
  ) =>
      PopupMenuButton<String>(
        icon: Icon(icon),
        tooltip: tooltip,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final e in items.entries)
            PopupMenuItem(value: e.key, child: Text(e.value)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final margin = (_settings['margin'] as num).toDouble();
    final syncLabel = context.select<AppState, String>((s) => s.syncStatusLabel);
    final baseFont = '${_settings['font'] ?? AppConstants.fontFamily}';
    final effectiveFont = bundledArabicFonts.containsKey(baseFont)
        ? baseFont
        : AppConstants.fontFamily;
    final style = TextStyle(
      fontFamily: effectiveFont,
      fontSize: (_settings['size'] as num).toDouble() * _zoom,
      height: (_settings['lineSpacing'] as num).toDouble(),
      letterSpacing: (_settings['letterSpacing'] as num).toDouble(),
      color: AppConstants.inkColor,
    );

    return Scaffold(
      backgroundColor: AppConstants.pureWhite,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              syncLabel,
              style: const TextStyle(
                fontFamily: AppConstants.fontFamily,
                fontSize: 10.5,
                color: AppConstants.mutedInkColor,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _readingMode ? 'وضع التحرير' : 'وضع القراءة',
            icon: Icon(
              _readingMode ? Icons.edit_outlined : Icons.chrome_reader_mode_outlined,
            ),
            onPressed: () => setState(() => _readingMode = !_readingMode),
          ),
          IconButton(
            tooltip: 'فواصل وعبارات',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => showPhrases(context, _controller),
          ),
          _popup(
            Icons.add_box_outlined,
            'إدراج',
            {
              'bab': 'باب مرقّم',
              'fasl': 'فصل مرقّم',
              'masala': 'مسألة مرقّمة',
              'divider': 'فاصل زخرفي',
              'pageBreak': 'فاصل صفحة',
              'footnote': 'حاشية',
              'table': 'جدول',
              'bookmark': 'إشارة مرجعية',
              'link': 'رابط خارجي',
              'figure': 'صورة',
              for (final kind in boxKinds) kind: 'صندوق $kind',
            },
            _insert,
          ),
          _popup(
            Icons.more_vert_rounded,
            'المزيد',
            const {
              'find': 'بحث واستبدال',
              'comments': 'ملاحظات جانبية',
              'stats': 'إحصاء الكلمات والصفحات',
              'settings': 'إعدادات الصفحة',
              'preview': 'معاينة الصفحات',
              'pdf': 'تصدير PDF (جودة عالية)',
              'pdf_std': 'تصدير PDF (قياسي)',
              'to_design': 'نقل إلى قسم التصميم',
              'to_my_books': 'نقل/ربط إلى مصنفاتي',
              'save': 'تصدير Word (.docx)',
              'share': 'مشاركة ملف Word',
              'json_backup': 'حفظ نسخة احتياطية (JSON)',
              'text': 'مشاركة ملفاً نصياً',
              'copy': 'نسخ النص',
            },
            _menu,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // شريط التحكم السريع بالهوامش والتكبير (يُخفى في وضع القراءة)
            if (!_readingMode)
              Container(
                color: AppConstants.surfaceSubtle,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تنقيص الهامش',
                        icon: const Icon(Icons.close_fullscreen_rounded, size: 18),
                        onPressed: () => _stepMargin(-0.5),
                      ),
                      Text(
                        'هامش ${margin.toStringAsFixed(1)} سم',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'زيادة الهامش',
                        icon: const Icon(Icons.open_in_full_rounded, size: 18),
                        onPressed: () => _stepMargin(0.5),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تصغير العرض',
                        icon: const Icon(Icons.zoom_out_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _zoom = (_zoom - 0.1).clamp(0.6, 2.0)),
                      ),
                      Text(
                        '${(_zoom * 100).round()}%',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تكبير العرض',
                        icon: const Icon(Icons.zoom_in_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _zoom = (_zoom + 0.1).clamp(0.6, 2.0)),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تصغير خط التحديد (A-)',
                        icon: const Icon(Icons.text_decrease_rounded, size: 18),
                        onPressed: () => _adjustSelectionFontSize(-2),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'حجم الخط للتحديد',
                        icon: const Icon(Icons.format_size_rounded, size: 18),
                        onPressed: _pickSelectionFontSize,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تكبير خط التحديد (A+)',
                        icon: const Icon(Icons.text_increase_rounded, size: 18),
                        onPressed: () => _adjustSelectionFontSize(2),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'لون التحديد',
                        icon: const Icon(Icons.format_color_text_rounded, size: 18),
                        onPressed: () => _pickSelectionColor(background: false),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'تظليل التحديد',
                        icon: const Icon(Icons.format_color_fill_rounded, size: 18),
                        onPressed: () => _pickSelectionColor(background: true),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'ناسخ التنسيق',
                        isSelected: _copiedStyle != null,
                        icon: const Icon(Icons.format_paint_rounded, size: 18),
                        onPressed: _toggleFormatPainter,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'مسح تنسيق التحديد',
                        icon: const Icon(Icons.format_clear_rounded, size: 18),
                        onPressed: _clearSelectionFormatting,
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: DefaultTextStyle(
                style: style,
                child: QuillEditor.basic(
                  controller: _controller,
                  scrollController: _scrollController,
                  config: QuillEditorConfig(
                    placeholder: 'اكتب هنا…',
                    padding: EdgeInsets.symmetric(
                      horizontal:
                          MediaQuery.sizeOf(context).width * margin / 21 / 1.5,
                      vertical: 14,
                    ),
                    embedBuilders: studioEmbedBuilders,
                    customStyles: DefaultStyles(
                      paragraph: DefaultTextBlockStyle(
                        style,
                        HorizontalSpacing.zero,
                        const VerticalSpacing(3, 3),
                        VerticalSpacing.zero,
                        null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!_readingMode) ...[
              const Divider(height: 1),
              Row(
                children: [
                  _popup(
                    Icons.format_align_center_rounded,
                    'المحاذاة',
                    const {
                      'left': 'يمين',
                      'center': 'وسط',
                      'right': 'يسار',
                      'justify': 'ضبط الطرفين',
                    },
                    (v) => _controller.formatSelection(
                      Attribute.fromKeyValue(Attribute.align.key, v),
                    ),
                  ),
                  Expanded(
                    child: QuillSimpleToolbar(
                      controller: _controller,
                      config: const QuillSimpleToolbarConfig(
                        multiRowsDisplay: false,
                        showDirection: false,
                        showAlignmentButtons: false,
                        showCodeBlock: false,
                        showInlineCode: false,
                        showLink: false,
                        showSearchButton: false,
                        showSubscript: false,
                        showSuperscript: false,
                        showListCheck: false,
                        showLineHeightButton: true,
                        buttonOptions: QuillSimpleToolbarButtonOptions(
                          fontFamily: QuillToolbarFontFamilyButtonOptions(
                            items: {
                              'نسخ': 'NotoNaskhArabic',
                              'أميري': 'Amiri',
                              'رقعة': 'ArefRuqaa',
                              'كوفي': 'ReemKufi',
                              'الأصل': 'Clear',
                            },
                          ),
                          fontSize: QuillToolbarFontSizeButtonOptions(
                            items: {
                              '12': '12', '14': '14', '16': '16', '18': '18',
                              '20': '20', '22': '22', '24': '24', '28': '28',
                              '32': '32', 'الأصل': '0',
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
