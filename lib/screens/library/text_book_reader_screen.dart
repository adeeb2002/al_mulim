import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../services/screen_service.dart';
import '../../state/app_state.dart';
import 'reader_settings_sheet.dart';
import 'text_book_editor_screen.dart';

/// قارئ الكتب النصية و«مصنفاتي» بتنسيق كتاب أنيق ومريح للعين
/// يدعم كامل مزايا القارئ: ملء الشاشة، النقر لإخفاء/إظهار الأشرطة، تدوير أفقي،
/// شريط تنقل سريع، حفظ آخر صفحة تلقائياً، والعودة للمكتبة بزر الرجوع.
class TextBookReaderScreen extends StatefulWidget {
  const TextBookReaderScreen({super.key, required this.bookId, this.initialPage});

  final String bookId;

  /// لفتح الكتاب على صفحة بعينها (ورد الكتاب) بدل آخر موضع
  final int? initialPage;

  @override
  State<TextBookReaderScreen> createState() => _TextBookReaderScreenState();
}

class _TextBookReaderScreenState extends State<TextBookReaderScreen> {
  PageController? _pageController;
  final ScrollController _verticalController = ScrollController();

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
    context.read<AppState>().updateBookProgress(
          id: widget.bookId,
          lastPage: page,
          totalPages: _totalPages,
          readOffset: _anchor,
        );
  }

  void _jumpToPage(int target) {
    final clamped = target.clamp(1, _totalPages);
    _onUserPage(clamped);
    if (_pageController != null && _pageController!.hasClients) {
      _pageController!.jumpToPage(clamped - 1);
    }
    if (_verticalController.hasClients) {
      _verticalController.jumpTo(0);
    }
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
    _verticalController.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// أسطر «# » و«## » تُعرض عناوين
  static TextSpan _styledPage(String text, double fontSize) {
    final lines = text.split('\n');
    final heading = RegExp(r'^(#{1,2}) +');
    return TextSpan(
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          () {
            final match = heading.firstMatch(lines[i]);
            final newline = i == lines.length - 1 ? '' : '\n';
            if (match == null) return TextSpan(text: '${lines[i]}$newline');
            return TextSpan(
              text: '${lines[i].substring(match.end)}$newline',
              style: TextStyle(
                fontSize: fontSize + (match[1]!.length == 1 ? 5 : 2.5),
                fontWeight: FontWeight.w700,
              ),
            );
          }(),
        ],
      ],
    );
  }

  /// تقسيم الكتاب الكبير مكلف، فلا يُعاد إلا إذا تغيّر النص أو الحجم
  String? _pagedText;
  int? _pagedSize;
  List<String> _pages = const [''];

  List<String> _paginate(String text, int charsPerPage) {
    if (!identical(text, _pagedText) || charsPerPage != _pagedSize) {
      _pagedText = text;
      _pagedSize = charsPerPage;
      _pages = ArabicTextUtils.paginateText(text, charsPerPage: charsPerPage);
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

    _pageStarts = ArabicTextUtils.pageStartOffsets(pages);

    // عند أول فتح أو تغيّر التقسيم أو طريقة العرض: نعود إلى الموضع نفسه
    final layoutKey =
        '$charsPerPage-${settings.horizontalScroll}-${book.textContent?.hashCode}';
    if (_layoutKey != layoutKey) {
      _layoutKey = layoutKey;
      final requested = widget.initialPage;
      if (requested != null) {
        _anchor ??= _pageStarts[requested.clamp(1, _totalPages) - 1];
      }
      _anchor ??= book.readOffset ??
          _pageStarts[book.lastPage.clamp(1, _totalPages) - 1];
      _currentPage = ArabicTextUtils.pageForOffset(_pageStarts, _anchor!);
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

    Widget buildPageContent(int pageIndex) {
      final pageText = pages[pageIndex];
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _barsVisible = !_barsVisible),
        child: SingleChildScrollView(
          controller: settings.horizontalScroll ? null : _verticalController,
          padding: EdgeInsets.fromLTRB(
            settings.horizontalPadding,
            MediaQuery.paddingOf(context).top + (_barsVisible ? 76 : 32),
            settings.horizontalPadding,
            MediaQuery.paddingOf(context).bottom + (_barsVisible ? 120 : 48),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (pageIndex == 0) ...[
                Container(
                  padding: const EdgeInsets.only(bottom: 18),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: mode.textColor.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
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
                      if (book.author.isNotEmpty) ...[
                        const SizedBox(height: 6),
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
                      ],
                    ],
                  ),
                ),
              ],
              SelectableText.rich(
                _styledPage(pageText, settings.fontSize),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.justify,
                style: bodyStyle,
                strutStyle: bodyStrut,
                onTap: () => setState(() => _barsVisible = !_barsVisible),
              ),
              const SizedBox(height: 28),
              Center(
                child: Text(
                  '— ${pageIndex + 1} / $_totalPages —',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 12.5,
                    color: mode.textColor.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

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
            settings.horizontalScroll
                ? PageView.builder(
                    key: ValueKey(_layoutKey),
                    controller: _pageController,
                    reverse: false,
                    itemCount: _totalPages,
                    onPageChanged: (index) {
                      if (index + 1 != _currentPage) _onUserPage(index + 1);
                    },
                    itemBuilder: (_, index) => buildPageContent(index),
                  )
                : buildPageContent(_currentPage - 1),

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
                          Text(
                            book.title,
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
                            'صفحة $_currentPage من $_totalPages',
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
                    IconButton(
                      onPressed: _toggleOrientation,
                      icon: Icon(
                        _isLandscape
                            ? Icons.screen_lock_portrait_rounded
                            : Icons.screen_rotation_rounded,
                      ),
                      color: barFg,
                      tooltip: 'تدوير الشاشة',
                    ),
                    IconButton(
                      onPressed: _openSettings,
                      icon: const Icon(Icons.tune_rounded),
                      color: barFg,
                      tooltip: 'إعدادات القراءة',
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
                        Row(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => context
                                  .read<AppState>()
                                  .toggleBookFavorite(book.id),
                              icon: Icon(
                                book.isFavorite
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                color: book.isFavorite
                                    ? const Color(0xFFE6B422)
                                    : barMuted,
                              ),
                              tooltip: 'المفضلة',
                            ),
                            TextButton.icon(
                              onPressed: () => context
                                  .read<AppState>()
                                  .toggleBookFinished(book.id),
                              icon: Icon(
                                book.isFinished
                                    ? Icons.check_circle_rounded
                                    : Icons.check_circle_outline_rounded,
                                size: 17,
                                color: book.isFinished
                                    ? AppConstants.goldAccent
                                    : barMuted,
                              ),
                              label: Text(
                                book.isFinished ? 'مُنتهى منه' : 'تعليم كمنتهى',
                                style: TextStyle(
                                  fontFamily: AppConstants.fontFamily,
                                  fontSize: 12.5,
                                  color: book.isFinished
                                      ? AppConstants.goldAccent
                                      : barMuted,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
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
