import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/local_pdf_exporter.dart';
import '../../core/utils/page_flow.dart';
import '../../core/utils/studio_doc.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import 'studio_embeds.dart';
import 'studio_sheets.dart';
import 'writing_theme.dart';

const Map<String, String> studioFonts = {
  'NotoNaskhArabic': 'نسخ',
  'Amiri': 'أميري',
  'ArefRuqaa': 'رقعة',
  'ReemKufi': 'كوفي',
};

const _inks = [
  0xFF1B201E,
  0xFF0F5B46,
  0xFF8B1E1E,
  0xFF1F5C99,
  0xFF8A6D1D,
  0xFFFFFFFF,
];

/// قسم التصميم للكتب الإلكترونية (بأسلوب Canva — يعمل 100% دون إنترنت)
/// متوافق تماماً مع صفحات النص المتدفقة ومع العناصر الحرة القابلة للسحب والقفل.
class PagesEditorScreen extends StatefulWidget {
  const PagesEditorScreen({super.key, required this.itemId});

  final String itemId;

  @override
  State<PagesEditorScreen> createState() => _PagesEditorScreenState();
}

class _PagesEditorScreenState extends State<PagesEditorScreen>
    with WidgetsBindingObserver {
  late final AppState _appState = context.read<AppState>();
  late PageController _pager;
  final List<TextEditingController> _texts = [];
  final List<FocusNode> _focus = [];
  final List<GlobalKey> _sheets = [];
  final List<List<Map<String, dynamic>>> _elements = [];
  final List<String> _comments = [];
  late Map<String, dynamic> _style;
  late String _title;
  int _current = 0;
  int? _selectedElement;
  bool _showGuides = false;
  bool _snapCenterX = false;
  bool _snapCenterY = false;
  Timer? _saveTimer;

  /// مكدس التراجع والإعادة لتعديلات التصميم
  final List<String> _undoStack = [];
  final List<String> _redoStack = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final item = _appState.findItem(widget.itemId) ?? const {};
    _title = '${item['title'] ?? 'صفحات'}';
    _style = {
      'font': 'Amiri',
      'size': 18.0,
      'color': _inks.first,
      'paper': studioPaperColors.first,
      'align': 'right',
      'bold': false,
      'italic': false,
      'frame': 'single',
      'margin': 30.0,
      'pageSize': 'a4',
      'orientation': 'portrait',
      'pageNumbers': true,
      'excludeCoverNumber': true,
      'lineHeight': 1.8,
      ...?(item['style'] as Map?)?.cast<String, dynamic>(),
    };
    final rawPages = (item['pages'] as List?) ?? const [''];
    final rawElements = (item['elements'] as List?) ?? const [];
    for (var i = 0; i < rawPages.length; i++) {
      final pageEls = i < rawElements.length && rawElements[i] is List
          ? [
              for (final e in rawElements[i] as List)
                if (e is Map) Map<String, dynamic>.from(e),
            ]
          : <Map<String, dynamic>>[];
      _addPage('${rawPages[i]}', elements: pageEls);
    }
    for (final c in (item['comments'] as List?) ?? const []) {
      _comments.add('$c');
    }
    final savedPage =
        ((item['lastPage'] as int?) ?? 0).clamp(0, _texts.length - 1);
    _current = savedPage;
    _pager = PageController(viewportFraction: 0.9, initialPage: savedPage);

    unawaited(_appState.saveWritingSession({
      'lastTab': 1,
      'lastDesignId': widget.itemId,
      'lastDesignPage': _current,
    }));
  }

  Size get _pageSize {
    final spec = StudioPageSize.fromName('${_style['pageSize'] ?? 'a4'}');
    final landscape = _style['orientation'] == 'landscape';
    final pt = spec.sizeFor(landscape: landscape);
    // تحجيم منطقي ثابت مع الحفاظ على نسبة العرض إلى الارتفاع
    final factor = 360 / spec.widthPt;
    return Size(pt.width * factor, pt.height * factor);
  }

  double get _margin =>
      ((_style['margin'] as num?)?.toDouble() ?? 30.0).clamp(10.0, 80.0);

  void _addPage(String text, {List<Map<String, dynamic>>? elements}) {
    _texts.add(TextEditingController(text: text));
    _focus.add(FocusNode());
    _sheets.add(GlobalKey());
    _elements.add(elements ?? []);
  }

  List<String> get _pages => [for (final c in _texts) c.text];

  String _snapshot() => jsonEncode({
        'pages': _pages,
        'elements': _elements,
        'style': _style,
      });

  void _pushUndo() {
    _undoStack.add(_snapshot());
    if (_undoStack.length > 30) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _applySnapshot(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final pages = (map['pages'] as List).cast<String>();
    final els = map['elements'] as List;
    setState(() {
      _style = Map<String, dynamic>.from(map['style'] as Map);
      for (final c in _texts) {
        c.dispose();
      }
      for (final f in _focus) {
        f.dispose();
      }
      _texts.clear();
      _focus.clear();
      _sheets.clear();
      _elements.clear();
      for (var i = 0; i < pages.length; i++) {
        _addPage(
          pages[i],
          elements: [
            for (final e in (els[i] as List))
              Map<String, dynamic>.from(e as Map),
          ],
        );
      }
      _current = _current.clamp(0, _texts.length - 1);
      _selectedElement = null;
    });
    _save();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_snapshot());
    _applySnapshot(_undoStack.removeLast());
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_snapshot());
    _applySnapshot(_redoStack.removeLast());
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
  }

  void _save() {
    _saveTimer?.cancel();
    if (_appState.findItem(widget.itemId) == null) return;
    unawaited(_appState.saveItem('pages', {
      'id': widget.itemId,
      'pages': _pages,
      'elements': _elements,
      'style': _style,
      'comments': _comments,
      'lastPage': _current,
    }));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    _pager.dispose();
    for (final c in _texts) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  TextStyle get _textStyle => TextStyle(
        fontFamily: '${_style['font']}',
        fontSize: (_style['size'] as num).toDouble(),
        height: ((_style['lineHeight'] as num?)?.toDouble() ?? 1.8),
        color: Color(_style['color'] as int),
        fontWeight: _style['bold'] == true ? FontWeight.w700 : FontWeight.w400,
        fontStyle:
            _style['italic'] == true ? FontStyle.italic : FontStyle.normal,
      );

  StrutStyle get _strut =>
      StrutStyle.fromTextStyle(_textStyle, forceStrutHeight: true);

  TextAlign get _align => switch (_style['align']) {
        'center' => TextAlign.center,
        'justify' => TextAlign.justify,
        'left' => TextAlign.left,
        _ => TextAlign.right,
      };

  bool _fits(String text) {
    final page = _pageSize;
    final painter = TextPainter(
      text: TextSpan(text: text, style: _textStyle),
      textDirection: TextDirection.rtl,
      textAlign: _align,
      strutStyle: _strut,
    )..layout(maxWidth: (page.width - 2 * _margin - 4).clamp(50.0, page.width));
    final fits =
        painter.height <= (page.height - 2 * _margin).clamp(50.0, page.height);
    painter.dispose();
    return fits;
  }

  /// يعيد توزيع النص بعد الكتابة أو تغيّر الخط أو الهامش
  void _reflow(int from) {
    final before = _pages;
    final cursor = _texts[from].selection.baseOffset;
    final pages = [...before];
    reflow(pages, from, _fits);
    if (pages.length == before.length && pages[from] == before[from]) return;

    setState(() {
      while (_texts.length < pages.length) {
        _addPage('');
      }
      for (var i = from; i < pages.length; i++) {
        if (_texts[i].text != pages[i]) {
          _texts[i].value = TextEditingValue(
            text: pages[i],
            selection: TextSelection.collapsed(
              offset: i == from && cursor >= 0 && cursor <= pages[i].length
                  ? cursor
                  : pages[i].length,
            ),
          );
        }
      }
    });
    final moved = cursor - pages[from].length;
    if (moved > 0 && from + 1 < pages.length) {
      _texts[from + 1].selection = TextSelection.collapsed(
        offset: moved.clamp(0, _texts[from + 1].text.length),
      );
      _focus[from + 1].requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _pager.animateToPage(
          from + 1,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }
  }

  void _restyle(String key, Object value) {
    _pushUndo();
    setState(() => _style[key] = value);
    _reflow(0);
    _scheduleSave();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<ui.Image?> _capturePage(int index, {double pixelRatio = 2.5}) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedElement = null;
      _showGuides = false;
    });
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _sheets[index].currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    return boundary.toImage(pixelRatio: pixelRatio);
  }

  Future<void> _sharePage() async {
    final image = await _capturePage(_current, pixelRatio: 3);
    if (image == null) return;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png'),
        ],
        fileNameOverrides: ['page_${_current + 1}.png'],
      ),
    );
  }

  Future<void> _exportPdf({bool highQuality = true}) async {
    _message('جارٍ تصدير PDF من التصميم…');
    final spec = StudioPageSize.fromName('${_style['pageSize'] ?? 'a4'}');
    final ptSize = spec.sizeFor(landscape: _style['orientation'] == 'landscape');
    final exported = <PdfExportPage>[];
    final prevPage = _current;

    for (var i = 0; i < _texts.length; i++) {
      if (_pager.hasClients) {
        _pager.jumpToPage(i);
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      final img = await _capturePage(i, pixelRatio: highQuality ? 2.5 : 1.5);
      if (img != null) {
        final page = _pageSize;
        final sx = ptSize.width / page.width;
        final sy = ptSize.height / page.height;
        final links = <PdfLinkRect>[
          for (final el in _elements[i])
            if (el['targetPage'] is int &&
                (el['targetPage'] as int) >= 0 &&
                (el['targetPage'] as int) < _texts.length)
              PdfLinkRect(
                x: ((el['x'] as num?)?.toDouble() ?? 0) * sx,
                y: ptSize.height -
                    (((el['y'] as num?)?.toDouble() ?? 0) + 40) * sy,
                width: ((el['width'] as num?)?.toDouble() ?? 160) * sx,
                height: 40 * sy,
                targetPageIndex: el['targetPage'] as int,
              ),
        ];
        exported.add(
          await PdfExportPage.fromImage(
            img,
            pageWidthPt: ptSize.width,
            pageHeightPt: ptSize.height,
            links: links,
          ),
        );
        img.dispose();
      }
    }
    if (_pager.hasClients) _pager.jumpToPage(prevPage);
    if (exported.isEmpty) {
      if (mounted) _message('تعذّر التقاط الصفحات للتصدير.');
      return;
    }
    final bytes = buildLocalPdf(pages: exported, title: _title);
    if (!mounted) return;
    final path = await FilePicker.saveFile(
      fileName: '$_title.pdf',
      bytes: bytes,
    );
    if (path != null && mounted) _message('حُفظ ملف PDF بنجاح.');
  }

  Future<void> _exportBundleZip() async {
    final archive = Archive();
    final jsonBytes = utf8.encode(
      jsonEncode({
        'title': _title,
        'pages': _pages,
        'elements': _elements,
        'style': _style,
        'comments': _comments,
      }),
    );
    archive.addFile(ArchiveFile('project.json', jsonBytes.length, jsonBytes));
    final zip = Uint8List.fromList(ZipEncoder().encode(archive));
    final path = await FilePicker.saveFile(
      fileName: '$_title.zip',
      bytes: zip,
    );
    if (path != null && mounted) _message('حُفظت حزمة المشروع (.zip).');
  }

  Future<void> _sendToMyBooks() async {
    final content = _pages.where((p) => p.trim().isNotEmpty).join('\n\n');
    if (content.isEmpty) {
      _message('التصميم فارغ.');
      return;
    }
    await _appState.addTextBook(
      title: _title,
      content: content,
      collection: BookCollection.myBooks,
    );
    _message('أُضيف التصميم إلى مصنفاتي.');
  }

  Future<void> _addElement(String type) async {
    _pushUndo();
    switch (type) {
      case 'text':
        final text = await askText(context, 'نص عنصر حر', lines: 3);
        if (text == null || text.isEmpty) return;
        setState(() {
          _elements[_current].add({
            'type': 'text',
            'text': text,
            'x': 60.0,
            'y': 140.0,
            'width': 220.0,
            'font': _style['font'],
            'size': 20.0,
            'color': _style['color'],
            'bg': 0x00000000,
            'border': false,
            'shadow': false,
            'opacity': 1.0,
            'isLocked': false,
          });
          _selectedElement = _elements[_current].length - 1;
        });
      case 'divider':
        setState(() {
          _elements[_current].add({
            'type': 'divider',
            'style': 'diamond',
            'x': 40.0,
            'y': 220.0,
            'width': 280.0,
            'color': AppConstants.primaryColor.toARGB32(),
            'opacity': 1.0,
            'isLocked': false,
          });
          _selectedElement = _elements[_current].length - 1;
        });
      case 'image':
        final picked = await FilePicker.pickFile(type: FileType.image);
        final path = picked?.path;
        if (path == null) return;
        setState(() {
          _elements[_current].add({
            'type': 'image',
            'path': path,
            'x': 80.0,
            'y': 120.0,
            'width': 180.0,
            'opacity': 1.0,
            'isLocked': false,
          });
          _selectedElement = _elements[_current].length - 1;
        });
      case 'cover_tpl':
        setState(() {
          _elements[_current].addAll([
            {
              'type': 'text',
              'text': _title,
              'x': 40.0,
              'y': 140.0,
              'width': 280.0,
              'font': 'Amiri',
              'size': 28.0,
              'color': AppConstants.primaryDark.toARGB32(),
              'bg': 0x151B5E4A,
              'border': true,
              'shadow': false,
              'opacity': 1.0,
              'isLocked': false,
            },
            {
              'type': 'divider',
              'style': 'ornament',
              'x': 60.0,
              'y': 230.0,
              'width': 240.0,
              'color': AppConstants.goldAccent.toARGB32(),
              'opacity': 1.0,
              'isLocked': false,
            },
          ]);
        });
      case 'index_tpl':
        setState(() {
          _elements[_current].addAll([
            {
              'type': 'text',
              'text': 'فهرس الكتاب',
              'x': 60.0,
              'y': 50.0,
              'width': 240.0,
              'font': 'Amiri',
              'size': 26.0,
              'color': AppConstants.primaryDark.toARGB32(),
              'bg': 0x00000000,
              'border': false,
              'shadow': false,
              'opacity': 1.0,
              'isLocked': false,
            },
            {
              'type': 'divider',
              'style': 'diamond',
              'x': 50.0,
              'y': 105.0,
              'width': 260.0,
              'color': AppConstants.goldAccent.toARGB32(),
              'opacity': 1.0,
              'isLocked': false,
            },
            {
              'type': 'text',
              'text': 'الباب الأول ............... ص 2',
              'x': 40.0,
              'y': 150.0,
              'width': 280.0,
              'font': 'NotoNaskhArabic',
              'size': 16.0,
              'color': _inks.first,
              'bg': 0x00000000,
              'border': false,
              'shadow': false,
              'opacity': 1.0,
              'isLocked': false,
              if (_texts.length > 1) 'targetPage': 1,
            },
          ]);
        });
      case 'chapter_tpl':
        setState(() {
          _elements[_current].addAll([
            {
              'type': 'divider',
              'style': 'ornament',
              'x': 50.0,
              'y': 150.0,
              'width': 260.0,
              'color': AppConstants.goldAccent.toARGB32(),
              'opacity': 1.0,
              'isLocked': false,
            },
            {
              'type': 'text',
              'text': 'الفصل الأول',
              'x': 40.0,
              'y': 195.0,
              'width': 280.0,
              'font': 'Amiri',
              'size': 30.0,
              'color': AppConstants.primaryDark.toARGB32(),
              'bg': 0x00000000,
              'border': false,
              'shadow': true,
              'opacity': 1.0,
              'isLocked': false,
            },
            {
              'type': 'divider',
              'style': 'ornament',
              'x': 50.0,
              'y': 265.0,
              'width': 260.0,
              'color': AppConstants.goldAccent.toARGB32(),
              'opacity': 1.0,
              'isLocked': false,
            },
          ]);
        });
      case 'quote_tpl':
        setState(() {
          _elements[_current].add({
            'type': 'text',
            'text': '«العلمُ صيدٌ والكتابةُ قيدُهُ»',
            'x': 40.0,
            'y': 170.0,
            'width': 280.0,
            'font': 'ArefRuqaa',
            'size': 24.0,
            'color': AppConstants.primaryDark.toARGB32(),
            'bg': 0x18B58A3A,
            'border': true,
            'shadow': true,
            'opacity': 1.0,
            'isLocked': false,
          });
        });
    }
    _scheduleSave();
  }

  Future<void> _reorderPages() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('ترتيب الصفحات (اسحب للتحريك)'),
          content: SizedBox(
            width: double.maxFinite,
            height: 280,
            child: ReorderableListView.builder(
              itemCount: _texts.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                setDialogState(() {
                  final t = _texts.removeAt(oldIndex);
                  final f = _focus.removeAt(oldIndex);
                  final s = _sheets.removeAt(oldIndex);
                  final e = _elements.removeAt(oldIndex);
                  _texts.insert(newIndex, t);
                  _focus.insert(newIndex, f);
                  _sheets.insert(newIndex, s);
                  _elements.insert(newIndex, e);
                });
                setState(() {});
                _scheduleSave();
              },
              itemBuilder: (_, i) => ListTile(
                key: ValueKey(_sheets[i]),
                leading: const Icon(Icons.drag_handle_rounded),
                title: Text('صفحة ${i + 1}'),
                subtitle: Text(
                  _texts[i].text.trim().isEmpty
                      ? 'فارغة'
                      : _texts[i].text.trim().split('\n').first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _duplicateCurrentPage() async {
    _pushUndo();
    setState(() {
      _texts.insert(
        _current + 1,
        TextEditingController(text: _texts[_current].text),
      );
      _focus.insert(_current + 1, FocusNode());
      _sheets.insert(_current + 1, GlobalKey());
      _elements.insert(
        _current + 1,
        [for (final e in _elements[_current]) Map<String, dynamic>.from(e)],
      );
    });
    _scheduleSave();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _pager.animateToPage(
        _current + 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      ),
    );
  }

  Uint8List _docx() => buildDocx(
        title: _title,
        ops: [
          for (var i = 0; i < _texts.length; i++)
            for (final (line, text) in _texts[i].text.split('\n').indexed) ...[
              {
                'insert': text,
                'attributes': {
                  'font': _style['font'],
                  'bold': _style['bold'],
                  'size': '${(_style['size'] as num).round()}',
                },
              },
              {
                'insert': '\n',
                'attributes': {
                  'align': switch (_style['align']) {
                    'right' => 'left',
                    'left' => 'right',
                    final other => other,
                  },
                  if (i > 0 && line == 0) 'pageBreak': true,
                },
              },
            ],
        ],
      );

  Widget _swatches(List<int> colors, String key) => Row(
        children: [
          for (final color in colors)
            InkWell(
              onTap: () => _restyle(key, color),
              child: Container(
                width: 26,
                height: 26,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(
                  color: Color(color),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _style[key] == color
                        ? AppConstants.goldAccent
                        : AppConstants.borderColor,
                    width: _style[key] == color ? 3 : 1,
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _buildElement(int pageIndex, int elIndex, Map<String, dynamic> el) {
    final locked = el['isLocked'] == true;
    final selected = _current == pageIndex && _selectedElement == elIndex;
    final opacity = ((el['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 1.0);
    final width = ((el['width'] as num?)?.toDouble() ?? 200.0);
    final x = ((el['x'] as num?)?.toDouble() ?? 40.0);
    final y = ((el['y'] as num?)?.toDouble() ?? 40.0);

    Widget content;
    switch (el['type']) {
      case 'divider':
        content = VectorDivider(
          style: '${el['style'] ?? 'diamond'}',
          color: Color(el['color'] as int? ?? 0xFF1B5E4A),
        );
      case 'image':
        content = Image.file(
          File('${el['path']}'),
          width: width,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Text('صورة غير متوفرة'),
        );
      default:
        final bg = Color(el['bg'] as int? ?? 0x00000000);
        content = Container(
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            border: el['border'] == true
                ? Border.all(color: AppConstants.primaryColor, width: 1.5)
                : null,
            borderRadius: BorderRadius.circular(6),
            boxShadow: el['shadow'] == true
                ? const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 6,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            '${el['text'] ?? ''}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: '${el['font'] ?? _style['font']}',
              fontSize: ((el['size'] as num?)?.toDouble() ?? 20.0),
              color: Color(el['color'] as int? ?? _inks.first),
              fontWeight: FontWeight.w700,
            ),
          ),
        );
    }

    return Positioned(
      left: x,
      top: y,
      child: GestureDetector(
        onTap: () => setState(() => _selectedElement = elIndex),
        onPanUpdate: locked
            ? null
            : (d) {
                final page = _pageSize;
                final nextX = (x + d.delta.dx).clamp(0.0, page.width - 40);
                final nextY = (y + d.delta.dy).clamp(0.0, page.height - 30);
                final snapX = ((nextX + width / 2) - page.width / 2).abs() < 8;
                final snapY = (nextY - page.height / 2).abs() < 8;
                setState(() {
                  _snapCenterX = snapX;
                  _snapCenterY = snapY;
                  el['x'] = snapX ? (page.width - width) / 2 : nextX;
                  el['y'] = snapY ? page.height / 2 : nextY;
                });
              },
        onPanEnd: (_) {
          setState(() {
            _snapCenterX = false;
            _snapCenterY = false;
          });
          _scheduleSave();
        },
        child: Opacity(
          opacity: opacity,
          child: Container(
            width: width,
            decoration: selected
                ? BoxDecoration(
                    border: Border.all(
                      color: locked ? Colors.orange : AppConstants.goldAccent,
                      width: 1.5,
                    ),
                  )
                : null,
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _sheet(int i) {
    final page = _pageSize;
    final frame = _style['frame'];
    final ink = Color(_style['color'] as int);
    final showNum = _style['pageNumbers'] == true &&
        !(_style['excludeCoverNumber'] == true && i == 0);

    return Padding(
      padding: const EdgeInsets.all(6),
      child: Center(
        child: FittedBox(
          child: RepaintBoundary(
            key: _sheets[i],
            child: Container(
              width: page.width,
              height: page.height,
              decoration: BoxDecoration(
                color: Color(_style['paper'] as int),
                gradient: _style['paperGradient'] == true
                    ? LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(_style['paper'] as int),
                          Color(_style['paper'] as int).withValues(alpha: 0.82),
                        ],
                      )
                    : null,
              ),
              child: Stack(
                children: [
                  if (frame != 'none')
                    Positioned.fill(
                      child: Container(
                        margin: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: ink.withValues(alpha: 0.6),
                            width: frame == 'double' ? 4 : 1,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  if (_showGuides)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          margin: EdgeInsets.all(_margin),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.blueAccent.withValues(alpha: 0.45),
                              width: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_snapCenterX)
                    Positioned(
                      left: page.width / 2,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 1, color: AppConstants.goldAccent),
                    ),
                  if (_snapCenterY)
                    Positioned(
                      top: page.height / 2,
                      left: 0,
                      right: 0,
                      child: Container(height: 1, color: AppConstants.goldAccent),
                    ),
                  Padding(
                    padding: EdgeInsets.all(_margin),
                    child: MediaQuery.withNoTextScaling(
                      child: TextField(
                        controller: _texts[i],
                        focusNode: _focus[i],
                        expands: true,
                        maxLines: null,
                        style: _textStyle,
                        strutStyle: _strut,
                        textAlign: _align,
                        textAlignVertical: TextAlignVertical.top,
                        scrollPhysics: const NeverScrollableScrollPhysics(),
                        cursorColor: ink,
                        decoration: const InputDecoration.collapsed(
                          hintText: 'اكتب هنا…',
                        ).copyWith(
                          filled: false,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onChanged: (_) {
                          _reflow(i);
                          _scheduleSave();
                        },
                      ),
                    ),
                  ),
                  for (var e = 0; e < _elements[i].length; e++)
                    _buildElement(i, e, _elements[i][e]),
                  if (showNum)
                    Positioned(
                      bottom: 14,
                      left: 0,
                      right: 0,
                      child: Text(
                        '— ${i + 1} —',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: '${_style['font']}',
                          fontSize: 11,
                          color: ink.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectedElementBar() {
    final idx = _selectedElement;
    if (idx == null || idx >= _elements[_current].length) {
      return const SizedBox.shrink();
    }
    final el = _elements[_current][idx];
    final locked = el['isLocked'] == true;
    final isText = el['type'] == 'text';
    final opacity = ((el['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.1, 1.0);
    return Container(
      color: AppConstants.primaryLight,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: locked ? 'فك قفل العنصر' : 'قفل العنصر',
              icon: Icon(
                locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 18,
              ),
              onPressed: () {
                setState(() => el['isLocked'] = !locked);
                _scheduleSave();
              },
            ),
            if (isText) ...[
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'تصغير خط العنصر',
                icon: const Icon(Icons.text_decrease_rounded, size: 18),
                onPressed: () {
                  setState(() {
                    el['size'] = (((el['size'] as num?)?.toDouble() ?? 20) - 2)
                        .clamp(10, 64);
                  });
                  _scheduleSave();
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'تكبير خط العنصر',
                icon: const Icon(Icons.text_increase_rounded, size: 18),
                onPressed: () {
                  setState(() {
                    el['size'] = (((el['size'] as num?)?.toDouble() ?? 20) + 2)
                        .clamp(10, 64);
                  });
                  _scheduleSave();
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'لون العنصر',
                icon: const Icon(Icons.format_color_text_rounded, size: 18),
                onPressed: () async {
                  final c = await pickStudioColor(
                    context,
                    title: 'لون العنصر',
                    colors: studioTextColors,
                    allowClear: false,
                  );
                  if (c != null) {
                    setState(() => el['color'] = c.toARGB32());
                    _scheduleSave();
                  }
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'إطار',
                isSelected: el['border'] == true,
                icon: const Icon(Icons.crop_square_rounded, size: 18),
                onPressed: () {
                  setState(() => el['border'] = el['border'] != true);
                  _scheduleSave();
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'ظل',
                isSelected: el['shadow'] == true,
                icon: const Icon(Icons.blur_on_rounded, size: 18),
                onPressed: () {
                  setState(() => el['shadow'] = el['shadow'] != true);
                  _scheduleSave();
                },
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'ربط بصفحة داخلية (فهرس)',
                icon: Icon(
                  el['targetPage'] != null
                      ? Icons.link_rounded
                      : Icons.add_link_rounded,
                  size: 18,
                  color: el['targetPage'] != null
                      ? AppConstants.primaryColor
                      : null,
                ),
                onPressed: () async {
                  final pageNum = await showDialog<int>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: const Text('انتقال إلى صفحة'),
                      children: [
                        for (var p = 0; p < _texts.length; p++)
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, p),
                            child: Text('صفحة ${p + 1}'),
                          ),
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, -1),
                          child: const Text('إزالة الرابط'),
                        ),
                      ],
                    ),
                  );
                  if (pageNum == null) return;
                  setState(() {
                    if (pageNum < 0) {
                      el.remove('targetPage');
                    } else {
                      el['targetPage'] = pageNum;
                    }
                  });
                  _scheduleSave();
                },
              ),
            ],
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'الشفافية',
              icon: const Icon(Icons.opacity_rounded, size: 18),
              onPressed: () {
                setState(() {
                  el['opacity'] = opacity <= 0.4 ? 1.0 : opacity - 0.2;
                });
                _scheduleSave();
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'حذف العنصر',
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'حذف العنصر',
                  message: 'هل تريد حذف هذا العنصر من الصفحة؟',
                );
                if (!ok) return;
                _pushUndo();
                setState(() {
                  _elements[_current].removeAt(idx);
                  _selectedElement = null;
                });
                _scheduleSave();
              },
            ),
            TextButton(
              onPressed: () => setState(() => _selectedElement = null),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final syncLabel = context.select<AppState, String>((s) => s.syncStatusLabel);
    return Scaffold(
      backgroundColor: const Color(0xFFE9EDEB),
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
            tooltip: 'تراجع',
            icon: const Icon(Icons.undo_rounded),
            onPressed: _undoStack.isEmpty ? null : _undo,
          ),
          IconButton(
            tooltip: 'إعادة',
            icon: const Icon(Icons.redo_rounded),
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
          IconButton(
            tooltip: 'مشاركة الصفحة صورةً',
            icon: const Icon(Icons.image_outlined),
            onPressed: _sharePage,
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات التصميم',
            onSelected: (v) async {
              switch (v) {
                case 'el_text':
                  await _addElement('text');
                case 'el_divider':
                  await _addElement('divider');
                case 'el_image':
                  await _addElement('image');
                case 'tpl_cover':
                  await _addElement('cover_tpl');
                case 'tpl_index':
                  await _addElement('index_tpl');
                case 'tpl_chapter':
                  await _addElement('chapter_tpl');
                case 'tpl_quote':
                  await _addElement('quote_tpl');
                case 'gradient':
                  _restyle('paperGradient', _style['paperGradient'] != true);
                case 'duplicate':
                  await _duplicateCurrentPage();
                case 'reorder':
                  await _reorderPages();
                case 'guides':
                  setState(() => _showGuides = !_showGuides);
                case 'pdf_hq':
                  await _exportPdf(highQuality: true);
                case 'pdf_std':
                  await _exportPdf(highQuality: false);
                case 'zip':
                  await _exportBundleZip();
                case 'to_my_books':
                  await _sendToMyBooks();
                case 'docx':
                  await SharePlus.instance.share(
                    ShareParams(
                      files: [XFile.fromData(_docx())],
                      fileNameOverrides: ['$_title.docx'],
                    ),
                  );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'el_text', child: Text('إدراج عنصر نص حر')),
              PopupMenuItem(value: 'el_divider', child: Text('إدراج فاصل زخرفي')),
              PopupMenuItem(value: 'el_image', child: Text('إدراج صورة')),
              PopupMenuItem(value: 'tpl_cover', child: Text('قالب غلاف كتاب')),
              PopupMenuItem(value: 'tpl_index', child: Text('قالب فهرس')),
              PopupMenuItem(value: 'tpl_chapter', child: Text('قالب بداية فصل')),
              PopupMenuItem(value: 'tpl_quote', child: Text('قالب اقتباس')),
              PopupMenuItem(value: 'gradient', child: Text('خلفية متدرجة / صلبة')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'duplicate', child: Text('تكرار الصفحة الحالية')),
              PopupMenuItem(value: 'reorder', child: Text('ترتيب الصفحات')),
              PopupMenuItem(value: 'guides', child: Text('إظهار/إخفاء إرشادات الهوامش')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'pdf_hq', child: Text('تصدير PDF (جودة عالية)')),
              PopupMenuItem(value: 'pdf_std', child: Text('تصدير PDF (مضغوط)')),
              PopupMenuItem(value: 'zip', child: Text('تصدير حزمة مشروع (.zip)')),
              PopupMenuItem(value: 'to_my_books', child: Text('نقل إلى مصنفاتي')),
              PopupMenuItem(value: 'docx', child: Text('مشاركة ملف Word')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _selectedElementBar(),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: _texts.length,
                onPageChanged: (i) {
                  setState(() {
                    _current = i;
                    _selectedElement = null;
                  });
                  _scheduleSave();
                },
                itemBuilder: (_, i) => _sheet(i),
              ),
            ),
            Container(
              color: Colors.white,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Text('${_current + 1} / ${_texts.length}'),
                    IconButton(
                      tooltip: 'صفحة جديدة',
                      icon: const Icon(Icons.note_add_outlined),
                      onPressed: () {
                        setState(() => _addPage(''));
                        _scheduleSave();
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _pager.jumpToPage(_texts.length - 1),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'حذف الصفحة',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: _texts.length > 1
                          ? () async {
                              if (_texts[_current].text.isNotEmpty) {
                                final ok = await confirmAction(
                                  context,
                                  title: 'حذف الصفحة',
                                  message:
                                      'هذه الصفحة تحتوي على نص. هل تريد حذفها؟',
                                );
                                if (!ok) return;
                              }
                              _pushUndo();
                              setState(() {
                                _texts.removeAt(_current);
                                _focus.removeAt(_current);
                                _sheets.removeAt(_current);
                                _elements.removeAt(_current);
                                if (_current >= _texts.length) {
                                  _current = _texts.length - 1;
                                }
                              });
                              _scheduleSave();
                            }
                          : null,
                    ),
                    IconButton(
                      tooltip: 'تنقيص الهامش',
                      icon: const Icon(Icons.close_fullscreen_rounded, size: 18),
                      onPressed: () =>
                          _restyle('margin', (_margin - 4).clamp(10.0, 80.0)),
                    ),
                    IconButton(
                      tooltip: 'زيادة الهامش',
                      icon: const Icon(Icons.open_in_full_rounded, size: 18),
                      onPressed: () =>
                          _restyle('margin', (_margin + 4).clamp(10.0, 80.0)),
                    ),
                    DropdownButton<String>(
                      value: '${_style['font']}',
                      items: [
                        for (final f in studioFonts.entries)
                          DropdownMenuItem(
                            value: f.key,
                            child: Text(
                              f.value,
                              style: TextStyle(fontFamily: f.key),
                            ),
                          ),
                      ],
                      onChanged: (v) => _restyle('font', v!),
                    ),
                    IconButton(
                      tooltip: 'تصغير',
                      icon: const Icon(Icons.text_decrease_rounded),
                      onPressed: () => _restyle(
                        'size',
                        ((_style['size'] as num) - 2).clamp(12, 40).toDouble(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تكبير',
                      icon: const Icon(Icons.text_increase_rounded),
                      onPressed: () => _restyle(
                        'size',
                        ((_style['size'] as num) + 2).clamp(12, 40).toDouble(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'غليظ',
                      isSelected: _style['bold'] == true,
                      icon: const Icon(Icons.format_bold_rounded),
                      onPressed: () =>
                          _restyle('bold', _style['bold'] != true),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'المحاذاة',
                      icon: const Icon(Icons.format_align_center_rounded),
                      onSelected: (v) => _restyle('align', v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'right', child: Text('يمين')),
                        PopupMenuItem(value: 'center', child: Text('وسط')),
                        PopupMenuItem(value: 'left', child: Text('يسار')),
                        PopupMenuItem(
                          value: 'justify',
                          child: Text('ضبط الطرفين'),
                        ),
                      ],
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'الإطار',
                      icon: const Icon(Icons.crop_square_rounded),
                      onSelected: (v) => _restyle('frame', v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'none', child: Text('بلا إطار')),
                        PopupMenuItem(value: 'single', child: Text('إطار رفيع')),
                        PopupMenuItem(value: 'double', child: Text('إطار عريض')),
                      ],
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'فواصل وزخارف',
                      icon: const Icon(Icons.auto_awesome_outlined),
                      onSelected: (v) {
                        final c = _texts[_current];
                        final at = c.selection.isValid
                            ? c.selection.start
                            : c.text.length;
                        final end =
                            c.selection.isValid ? c.selection.end : at;
                        c.value = TextEditingValue(
                          text: c.text.replaceRange(at, end, v),
                          selection:
                              TextSelection.collapsed(offset: at + v.length),
                        );
                        _reflow(_current);
                        _scheduleSave();
                      },
                      itemBuilder: (_) => [
                        for (final s in [...separators, ...honorifics.keys])
                          PopupMenuItem(value: s, child: Text(s)),
                      ],
                    ),
                    const Text('الحبر'),
                    _swatches(_inks, 'color'),
                    const SizedBox(width: 10),
                    const Text('الورق'),
                    _swatches(studioPaperColors, 'paper'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
