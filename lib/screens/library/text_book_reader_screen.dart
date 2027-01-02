import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/reader_outline.dart';
import '../../services/screen_service.dart';
import '../writing/studio_embeds.dart' show askText;
import '../../state/app_state.dart';
import 'reader_settings_sheet.dart';
import 'text_book_editor_screen.dart';

/// قارئ الكتب النصية و«مصنفاتي» بتنسيق كتاب أنيق ومريح للعين
/// يدعم كامل مزايا القارئ: ملء الشاشة، النقر لإخفاء/إظهار الأشرطة، تدوير أفقي،
/// شريط تنقل سريع، حفظ آخر صفحة تلقائياً، والعودة للمكتبة بزر الرجوع.
class TextBookReaderScreen extends StatefulWidget {
  const TextBookReaderScreen({super.key, required this.bookId});

  final String bookId;

  @override
  State<TextBookReaderScreen> createState() => _TextBookReaderScreenState();
}

class _TextBookReaderScreenState extends State<TextBookReaderScreen> {
  PageController? _pageController;
  /// التمرير العمودي يبدأ من هذه الصفحة ويمتد فوقها وتحتها
  int _centerIndex = 0;
  int _jumpEpoch = 0;
  final Key _centerKey = UniqueKey();
  final Map<int, GlobalKey> _pageKeys = {};

  bool _barsVisible = true;
  bool _isLandscape = false;
  int _currentPage = 1;
  int _totalPages = 1;
  /// موضع القارئ في النص، لا يتغير إلا بانتقال المستخدم
  int? _anchor;
  List<int> _pageStarts = const [0];
  String? _layoutKey;
  double? _sliderDragValue;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _toggleOrientation() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    if (next) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  Future<void> _handleBack() async {
    await context.read<AppState>().updateBookProgress(
          id: widget.bookId,
          lastPage: _currentPage,
          totalPages: _totalPages,
          readOffset: _anchor,
        );
    await _restoreSystemUi();
    if (mounted) Navigator.of(context).pop();
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer<AppState>(
        builder: (ctx, appState, _) => ReaderSettingsSheet(
          settings: appState.readerSettings,
          isTextBook: true,
          onChanged: appState.updateReaderSettings,
        ),
      ),
    );
  }

  /// انتقال المستخدم إلى صفحة: يحدّث موضعه ويحفظه
  void _onUserPage(int page) {
    _anchor = _pageStarts[page - 1];
    setState(() => _currentPage = page);
    _saveProgress();
  }

  void _saveProgress() {
    context.read<AppState>().updateBookProgress(
          id: widget.bookId,
          lastPage: _currentPage,
          totalPages: _totalPages,
          readOffset: _anchor,
        );
  }

  /// الصفحة التي تقع تحت الشريط العلوي أثناء التمرير العمودي
  bool _onScroll(ScrollNotification n) {
    // النص القابل للتحديد له تمرير داخلي لا يعنينا
    if (n.depth != 0 ||
        (n is! ScrollUpdateNotification && n is! ScrollEndNotification)) {
      return false;
    }
    var page = n.metrics.extentAfter < 1 ? _totalPages : null;
    final probe = MediaQuery.paddingOf(context).top + 90;
    for (final entry in _pageKeys.entries) {
      if (page != null) break;
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= probe && probe < top + box.size.height) page = entry.key + 1;
    }
    if (page != null && page != _currentPage) {
      _anchor = _pageStarts[page - 1];
      setState(() => _currentPage = page!);
    }
    if (n is ScrollEndNotification) _saveProgress();
    return false;
  }

  void _jumpToPage(int target) {
    final clamped = target.clamp(1, _totalPages);
    _onUserPage(clamped);
    if (_pageController != null && _pageController!.hasClients) {
      _pageController!.jumpToPage(clamped - 1);
    }
    setState(() {
      _centerIndex = clamped - 1;
      _jumpEpoch++;
      _pageKeys.clear();
    });
  }

  void _showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _showMessage('نُسخ النص.');
  }

  void _share(String text) =>
      SharePlus.instance.share(ShareParams(text: text));

  /// الكتاب كاملاً يُشارك ملفاً نصياً؛ النص الطويل لا تقبله المشاركة المباشرة
  void _shareBook(String title, String content) =>
      SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(content), mimeType: 'text/plain')],
          fileNameOverrides: ['${title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')}.txt'],
        ),
      );

  /// الفهرس ثم ما علّمه القارئ: العلامات والمفضلة والتظليل
  Future<void> _showContents() async {
    final appState = context.read<AppState>();
    const titles = {
      'bookmark': 'العلامات',
      'favorite': 'المفضلة',
      'highlight': 'التظليل',
    };
    final page = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.7,
          child: StatefulBuilder(
            builder: (ctx, setState) {
              final marks = appState
                  .itemsOf('mark')
                  .where((m) => m['bookId'] == widget.bookId)
                  .toList();
              Widget header(String text) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      text,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  );
              return ListView(
                children: [
                  header(_outline.isEmpty
                      ? 'لا عناوين (ابدأ سطر العنوان بـ «# »)'
                      : 'الفهرس'),
                  for (final h in _outline)
                    ListTile(
                      contentPadding: EdgeInsetsDirectional.only(
                        start: h.level == 1 ? 16 : 36,
                        end: 16,
                      ),
                      title: Text(h.title),
                      trailing: Text('ص ${h.page}'),
                      onTap: () => Navigator.pop(ctx, h.page),
                    ),
                  for (final entry in titles.entries)
                    if (marks.any((m) => m['type'] == entry.key)) ...[
                      header(entry.value),
                      for (final m
                          in marks.where((m) => m['type'] == entry.key))
                        ListTile(
                          title: Text(
                            '${m['text']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            'ص ${ArabicTextUtils.pageForOffset(_pageStarts, m['at'] as int)}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            tooltip: 'إزالة',
                            onPressed: () async {
                              await appState.deleteItem(m['id'] as String);
                              setState(() {});
                            },
                          ),
                          onTap: () => Navigator.pop(
                            ctx,
                            ArabicTextUtils.pageForOffset(
                              _pageStarts,
                              m['at'] as int,
                            ),
                          ),
                        ),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
    if (page != null && mounted) _jumpToPage(page);
  }

  Future<void> _showSearch() async {
    final controller = TextEditingController();
    var results = <(int, String)>[];
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [controller],
        child: StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('بحث في الكتاب'),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'اكتب ثم اضغط بحث',
                    ),
                    onSubmitted: (q) => setState(() {
                      results = q.trim().isEmpty
                          ? []
                          : [
                              for (var i = 0; i < _pages.length; i++)
                                for (final line in _pages[i]
                                    .split('\n')
                                    .where((l) =>
                                        ArabicTextUtils.matchesSearch(l, q))
                                    .take(1))
                                  (i + 1, line),
                            ];
                    }),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(
                          results[i].$2,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('صفحة ${results[i].$1}'),
                        onTap: () => Navigator.pop(ctx, results[i].$1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          ),
        ),
      ),
    );
    if (page != null && mounted) _jumpToPage(page);
  }

  Future<void> _showJumpDialog() async {
    final controller = TextEditingController(text: '$_currentPage');
    final target = await showDialog<int>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [controller],
        child: AlertDialog(
        title: const Text('الانتقال السريع إلى صفحة'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'رقم الصفحة (1 إلى $_totalPages)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value != null && value >= 1 && value <= _totalPages) {
                Navigator.pop(ctx, value);
              }
            },
            child: const Text('انتقال'),
          ),
        ],
      ),
      ),
    );
    if (target != null) _jumpToPage(target);
  }

  @override
  void dispose() {
    ScreenService.release();
    _pageController?.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  static const List<(String, int)> _highlightColors = [
    ('أصفر', 0x66FFE066),
    ('أزرق', 0x6690CAF9),
    ('أخضر', 0x66A5D6A7),
    ('برتقالي', 0x66FFB74D),
  ];

  /// نص الصفحة كما يُعرض: العناوين دون علامة «# »
  static (String, List<(int, int, int)>) _display(String page) {
    final out = StringBuffer();
    final headings = <(int, int, int)>[];
    final lines = page.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final heading = headingOf(lines[i]);
      final text = heading?.title ?? lines[i];
      if (heading != null) {
        headings.add((out.length, out.length + text.length, heading.level));
      }
      out.write(i == lines.length - 1 ? text : '$text\n');
    }
    return (out.toString(), headings);
  }

  /// العناوين بالأحمر الداكن، والآيات بالأخضر، وكلام النبي ﷺ بالأزرق،
  /// وفوقها تظليل القارئ
  TextSpan _styledPage(
    int pageIndex,
    double fontSize,
    bool dark,
    List<Map<String, dynamic>> marks,
  ) {
    final (text, headings) = _display(_pages[pageIndex]);
    final ranges = <(int, int, TextStyle)>[
      for (final (a, b, level) in headings)
        (
          a,
          b,
          TextStyle(
            fontFamily: 'Amiri',
            fontWeight: FontWeight.w700,
            fontSize: fontSize + const [6.0, 3.5, 2.0][level - 1],
            color: Color(dark ? 0xFFE58B8B : 0xFF8B1E1E),
          ),
        ),
      for (final (a, b, tone) in tonesOf(text))
        (
          a,
          b,
          switch (tone) {
            Tone.quran =>
              TextStyle(color: Color(dark ? 0xFF6FCF97 : 0xFF2E8B57)),
            Tone.hadith =>
              TextStyle(color: Color(dark ? 0xFF8EC5F0 : 0xFF2F80C8)),
            Tone.number => const TextStyle(fontWeight: FontWeight.w700),
          },
        ),
      for (final m in marks)
        if (m['type'] == 'highlight')
          if (locateMark(
                text,
                _pageStarts[pageIndex],
                '${m['text']}',
                m['at'] as int,
              )
              case (final a, final b))
            (a, b, TextStyle(backgroundColor: Color(m['color'] as int))),
    ];
    final cuts = <int>{
      0,
      text.length,
      for (final (a, b, _) in ranges) ...[a, b],
    }.toList()
      ..sort();
    return TextSpan(
      children: [
        for (var i = 0; i < cuts.length - 1; i++)
          TextSpan(
            text: text.substring(cuts[i], cuts[i + 1]),
            style: ranges
                .where((r) => r.$1 <= cuts[i] && r.$2 >= cuts[i + 1])
                .fold<TextStyle>(
                  const TextStyle(),
                  (style, r) => style.merge(r.$3),
                ),
          ),
      ],
    );
  }

  /// علامات هذا الكتاب الواقعة في الصفحة
  List<Map<String, dynamic>> _marksOnPage(
    List<Map<String, dynamic>> marks,
    int pageIndex,
  ) {
    final start = _pageStarts[pageIndex];
    final end = pageIndex + 1 < _pageStarts.length
        ? _pageStarts[pageIndex + 1]
        : 1 << 40;
    return [
      for (final m in marks)
        if ((m['at'] as int) >= start && (m['at'] as int) < end) m,
    ];
  }

  Future<String> _saveMark(String type, int at, String text, [int? color]) =>
      context.read<AppState>().saveItem('mark', {
        'bookId': widget.bookId,
        'type': type,
        'at': at,
        'text': text,
        'color': color,
      });

  /// يضيف العلامة على الصفحة أو يزيلها. يُرجع true إن أُضيفت.
  bool _toggleMark(
    String type,
    int pageIndex,
    List<Map<String, dynamic>> onPage,
  ) {
    final existing = onPage.where((m) => m['type'] == type).toList();
    if (existing.isNotEmpty) {
      for (final m in existing) {
        context.read<AppState>().deleteItem(m['id'] as String);
      }
      return false;
    }
    final text = _display(_pages[pageIndex]).$1.replaceAll('\n', ' ');
    _saveMark(
      type,
      _pageStarts[pageIndex],
      text.length > 80 ? '${text.substring(0, 80)}…' : text,
    );
    return true;
  }

  /// أشرطة التظليل الأربعة ثم: ملاحظة ونسخ ومشاركة
  Widget _selectionMenu(
    EditableTextState field,
    int pageIndex,
    String bookTitle,
  ) {
    final value = field.textEditingValue;
    final selection = value.selection;
    final picked = selection.textInside(value.text);
    final at = _pageStarts[pageIndex] +
        inkLength(value.text.substring(0, math.max(0, selection.start)));
    final anchors = field.contextMenuAnchors;

    void done() {
      field.hideToolbar();
      field.userUpdateTextEditingValue(
        value.copyWith(
          selection: TextSelection.collapsed(offset: selection.end),
        ),
        SelectionChangedCause.toolbar,
      );
    }

    Widget action(String label, VoidCallback run) => TextButton(
          onPressed: () {
            done();
            run();
          },
          child: Text(label),
        );

    return CustomSingleChildLayout(
      delegate: TextSelectionToolbarLayoutDelegate(
        anchorAbove: anchors.primaryAnchor - const Offset(0, 8),
        anchorBelow: (anchors.secondaryAnchor ?? anchors.primaryAnchor) +
            const Offset(0, 24),
      ),
      child: Material(
        elevation: 5,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (name, color) in _highlightColors)
                    IconButton(
                      tooltip: 'تظليل $name',
                      icon: CircleAvatar(
                        radius: 11,
                        backgroundColor: Color(color).withValues(alpha: 1),
                      ),
                      onPressed: () {
                        done();
                        _saveMark('highlight', at, picked, color);
                      },
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  action('ملاحظة', () async {
                    final note =
                        await askText(context, 'ملاحظة على النص', lines: 6);
                    if (note == null || note.isEmpty || !mounted) return;
                    await context.read<AppState>().addNote(
                          title: bookTitle,
                          content: '«$picked»\n\n$note',
                          label: bookTitle,
                        );
                    if (mounted) {
                      await _saveMark(
                        'highlight',
                        at,
                        picked,
                        _highlightColors.first.$2,
                      );
                    }
                  }),
                  action('نسخ', () => _copy(picked)),
                  action('مشاركة', () => _share(picked)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// تقسيم الكتاب الكبير مكلف، فلا يُعاد إلا إذا تغيّر النص أو الحجم
  String? _pagedText;
  int? _pagedSize;
  List<String> _pages = const [''];
  Map<int, String> _notes = const {};
  List<Heading> _outline = const [];

  List<String> _paginate(String text, int charsPerPage) {
    if (!identical(text, _pagedText) || charsPerPage != _pagedSize) {
      _pagedText = text;
      _pagedSize = charsPerPage;
      final (body, notes) = splitFootnotes(text);
      _notes = notes;
      _pages = ArabicTextUtils.paginateText(body, charsPerPage: charsPerPage);
      _outline = outlineOf(_pages);
      _pageStarts = ArabicTextUtils.pageStartOffsets(_pages);
    }
    return _pages;
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final book = appState.findBook(widget.bookId);
    final settings = appState.readerSettings;

    if (book == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _handleBack,
          ),
          title: const Text('الكتاب غير موجود'),
        ),
        body: const Center(child: Text('تم حذف هذا الكتاب.')),
      );
    }

    // تقسيم ذكي للنص حسب حجم الخط لضمان راحة القراءة والحفاظ الكامل على التشكيل
    final scaleFactor = 20.0 / settings.fontSize;
    final charsPerPage = (1100 * scaleFactor * scaleFactor).round().clamp(350, 2200);
    final pages = _paginate(book.textContent ?? '', charsPerPage);
    _totalPages = math.max(1, pages.length);

    // عند أول فتح أو تغيّر التقسيم أو طريقة العرض: نعود إلى الموضع نفسه
    final layoutKey =
        '$charsPerPage-${settings.horizontalScroll}-${book.textContent?.hashCode}';
    if (_layoutKey != layoutKey) {
      _layoutKey = layoutKey;
      _anchor ??= book.readOffset ??
          _pageStarts[book.lastPage.clamp(1, _totalPages) - 1];
      _currentPage = ArabicTextUtils.pageForOffset(_pageStarts, _anchor!);
      _centerIndex = _currentPage - 1;
      _pageKeys.clear();
      final old = _pageController;
      _pageController = PageController(initialPage: _currentPage - 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old?.dispose();
        if (!mounted) return;
        context.read<AppState>().updateBookProgress(
              id: widget.bookId,
              lastPage: _currentPage,
              totalPages: _totalPages,
              readOffset: _anchor,
            );
      });
    }

    final mode = settings.themeMode;
    ScreenService.apply(settings);
    final barBg = mode.barColor;
    final barFg = mode.isDark ? Colors.white : AppConstants.inkColor;
    final barMuted =
        mode.isDark ? const Color(0xFFB5C0BC) : AppConstants.mutedInkColor;

    final bodyStyle = TextStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      color: mode.textColor,
      leadingDistribution: TextLeadingDistribution.even,
    );
    final bodyStrut = StrutStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      forceStrutHeight: false,
    );

    final faint = mode.textColor.withValues(alpha: 0.5);
    final bookMarks = appState
        .itemsOf('mark')
        .where((m) => m['bookId'] == widget.bookId)
        .toList();
    final line = Divider(color: mode.textColor.withValues(alpha: 0.16));

    Widget buildPage(int pageIndex) {
      final pageText = pages[pageIndex];
      final notes = notesOnPage(pageText, _notes);
      final onPage = _marksOnPage(bookMarks, pageIndex);
      bool has(String type) => onPage.any((m) => m['type'] == type);
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: settings.horizontalPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pageIndex == 0) ...[
              Text(
                book.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: settings.fontSize + 5,
                  fontWeight: FontWeight.w700,
                  color: mode.textColor,
                  height: 1.6,
                ),
              ),
              if (book.author.isNotEmpty)
                Text(
                  book.author,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: settings.fontSize - 3,
                    color: mode.textColor.withValues(alpha: 0.7),
                    height: 1.5,
                  ),
                ),
              line,
              const SizedBox(height: 12),
            ],
            SelectableText.rich(
              _styledPage(pageIndex, settings.fontSize, mode.isDark, onPage),
              contextMenuBuilder: (_, field) =>
                  _selectionMenu(field, pageIndex, book.title),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.justify,
              style: bodyStyle,
              strutStyle: bodyStrut,
              onTap: () => setState(() => _barsVisible = !_barsVisible),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: 0.4,
                child: line,
              ),
              for (final n in notes)
                Text(
                  '($n) ${_notes[n]}',
                  style: bodyStyle.copyWith(
                    fontSize: settings.fontSize - 6,
                    color: const Color(0xFF8A908D),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: line),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '— ${pageIndex + 1} —',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 12.5,
                      color: faint,
                    ),
                  ),
                ),
                Expanded(child: line),
                PopupMenuButton<void>(
                  icon: Icon(Icons.more_vert_rounded, size: 18, color: faint),
                  tooltip: 'خيارات الصفحة',
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      onTap: () => _toggleMark('bookmark', pageIndex, onPage),
                      child: Text(
                        has('bookmark') ? 'إزالة العلامة' : 'إضافة علامة',
                      ),
                    ),
                    PopupMenuItem(
                      onTap: () => _copy(pageText),
                      child: const Text('نسخ'),
                    ),
                    PopupMenuItem(
                      onTap: () => _share(pageText),
                      child: const Text('مشاركة'),
                    ),
                    PopupMenuItem(
                      onTap: () => _toggleMark('favorite', pageIndex, onPage),
                      child: Text(
                        has('favorite')
                            ? 'إزالة من المفضلة'
                            : 'حفظ في المفضلة',
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    }

    final insets = MediaQuery.paddingOf(context);
    Widget toggling(Widget child) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _barsVisible = !_barsVisible),
          child: child,
        );

    final horizontal = PageView.builder(
      key: ValueKey(_layoutKey),
      controller: _pageController,
      itemCount: _totalPages,
      onPageChanged: (index) {
        if (index + 1 != _currentPage) _onUserPage(index + 1);
      },
      itemBuilder: (_, index) => SingleChildScrollView(
        padding: EdgeInsets.only(
          top: insets.top + 76,
          bottom: insets.bottom + 120,
        ),
        child: buildPage(index),
      ),
    );

    Widget keyed(int i) => KeyedSubtree(
          key: _pageKeys.putIfAbsent(i, GlobalKey.new),
          child: buildPage(i),
        );
    final center = _centerIndex.clamp(0, _totalPages - 1);
    final vertical = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        key: ValueKey('$_layoutKey-$_jumpEpoch'),
        center: _centerKey,
        anchor: ((insets.top + 76) / MediaQuery.sizeOf(context).height)
            .clamp(0.0, 0.4),
        slivers: [
          SliverList.builder(
            itemCount: center,
            itemBuilder: (_, i) => keyed(center - 1 - i),
          ),
          SliverList.builder(
            key: _centerKey,
            itemCount: _totalPages - center,
            itemBuilder: (_, i) => keyed(center + i),
          ),
          SliverPadding(
            padding: EdgeInsets.only(bottom: insets.bottom + 120),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: mode.backgroundColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // محتوى الكتاب النصي
            toggling(settings.horizontalScroll ? horizontal : vertical),
            if (!_barsVisible)
              Positioned(
                top: insets.top + 2,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: Text(
                    breadcrumbOf(_outline, _currentPage),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 11,
                      color: faint,
                    ),
                  ),
                ),
              ),

            // الشريط العلوي
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: _barsVisible ? 0 : -110,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top + 4,
                  bottom: 6,
                  left: 6,
                  right: 6,
                ),
                decoration: BoxDecoration(
                  color: barBg,
                  border: Border(
                    bottom: BorderSide(
                      color: mode.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : AppConstants.borderColor,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _handleBack,
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: barFg,
                      tooltip: 'العودة',
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            TextSpan(
                              text: book.title,
                              children: [
                                if (book.author.isNotEmpty)
                                  TextSpan(
                                    text: ' — ${book.author}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                      color: barMuted,
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: barFg,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            breadcrumbOf(_outline, _currentPage),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 11.5,
                              color: barMuted,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () async {
                        await _restoreSystemUi();
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TextBookEditorScreen(
                              collection: book.collection,
                              existingBook: book,
                            ),
                          ),
                        );
                        if (mounted) {
                          SystemChrome.setEnabledSystemUIMode(
                            SystemUiMode.immersiveSticky,
                          );
                        }
                      },
                      icon: const Icon(Icons.edit_outlined),
                      color: barFg,
                      tooltip: 'تعديل النص',
                    ),
                  ],
                ),
              ),
            ),

            // الشريط السفلي للتنقل السريع
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              bottom: _barsVisible ? 0 : -140,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  MediaQuery.paddingOf(context).bottom + 8,
                ),
                decoration: BoxDecoration(
                  color: barBg,
                  border: Border(
                    top: BorderSide(
                      color: mode.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : AppConstants.borderColor,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _currentPage > 1
                              ? () => _jumpToPage(_currentPage - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                          color: barFg,
                          tooltip: 'الصفحة السابقة',
                        ),
                        Expanded(
                          child: Slider(
                            value: (_sliderDragValue ?? _currentPage.toDouble())
                                .clamp(1.0, math.max(1.0, _totalPages.toDouble())),
                            min: 1.0,
                            max: math.max(1.0, _totalPages.toDouble()),
                            activeColor: AppConstants.primaryColor,
                            inactiveColor: barMuted.withValues(alpha: 0.35),
                            onChanged: _totalPages > 1
                                ? (v) => setState(() => _sliderDragValue = v)
                                : null,
                            onChangeEnd: _totalPages > 1
                                ? (v) {
                                    setState(() => _sliderDragValue = null);
                                    _jumpToPage(v.round());
                                  }
                                : null,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _currentPage < _totalPages
                              ? () => _jumpToPage(_currentPage + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
                          color: barFg,
                          tooltip: 'الصفحة التالية',
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: _showJumpDialog,
                          icon: const Icon(Icons.find_in_page_outlined, size: 17),
                          label: Text(
                            'ص ${(_sliderDragValue ?? _currentPage.toDouble()).round()} / $_totalPages',
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: barFg,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _showContents,
                          icon: const Icon(Icons.toc_rounded),
                          color: barFg,
                          tooltip: 'الفهرس',
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _showSearch,
                          icon: const Icon(Icons.search_rounded),
                          color: barFg,
                          tooltip: 'بحث في الكتاب',
                        ),
                        PopupMenuButton<void>(
                          icon: Icon(Icons.share_outlined, color: barFg),
                          tooltip: 'مشاركة ونسخ',
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              onTap: () => _copy(pages[_currentPage - 1]),
                              child: const Text('نسخ الصفحة الحالية'),
                            ),
                            PopupMenuItem(
                              onTap: () => _share(pages[_currentPage - 1]),
                              child: const Text('مشاركة الصفحة الحالية'),
                            ),
                            PopupMenuItem(
                              onTap: () => _shareBook(
                                book.title,
                                book.textContent ?? '',
                              ),
                              child: const Text('مشاركة الكتاب ملفاً نصياً'),
                            ),
                          ],
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _toggleOrientation,
                          icon: Icon(_isLandscape
                              ? Icons.screen_lock_portrait_rounded
                              : Icons.screen_rotation_rounded),
                          color: barFg,
                          tooltip: 'تدوير الشاشة',
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _openSettings,
                          icon: const Icon(Icons.tune_rounded),
                          color: barFg,
                          tooltip: 'إعدادات القراءة',
                        ),
                      ],
                    ),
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
