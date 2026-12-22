import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../models/reader_settings_model.dart';
import '../../state/app_state.dart';
import 'reader_settings_sheet.dart';

/// قارئ ملفات PDF المتكامل (مستوحى من Moon+ Reader):
/// - وضع ملء الشاشة (Full Screen)
/// - إخفاء وإظهار الأشرطة عند النقر على الشاشة
/// - زر تدوير الشاشة للوضع الأفقي مع الحفاظ على جودة عرض عالية (PDFium)
/// - شريط تنقل سريع عبر الصفحات
/// - حفظ آخر صفحة تلقائياً والعودة إليها مباشرة عند الفتح مجدداً
/// - زر الرجوع يعود إلى واجهة المكتبة ولا يغلق التطبيق
class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({super.key, required this.bookId});

  final String bookId;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  final PdfViewerController _pdfController = PdfViewerController();

  bool _barsVisible = true;
  bool _isLandscape = false;
  int _currentPage = 1;
  int _totalPages = 1;
  bool _initializedFromBook = false;
  double? _sliderDragValue;

  @override
  void initState() {
    super.initState();
    _enterFullScreen();
  }

  Future<void> _enterFullScreen() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
    final nextLandscape = !_isLandscape;
    setState(() => _isLandscape = nextLandscape);
    if (nextLandscape) {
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

  void _toggleBars() {
    setState(() => _barsVisible = !_barsVisible);
    if (!_barsVisible) {
      _enterFullScreen();
    }
  }

  Future<void> _saveProgress() async {
    if (!mounted) return;
    await context.read<AppState>().updateBookProgress(
          id: widget.bookId,
          lastPage: _currentPage,
          totalPages: _totalPages,
        );
  }

  Future<void> _handleBackToLibrary() async {
    await _saveProgress();
    await _restoreSystemUi();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _showJumpToPageDialog() async {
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
    if (target != null && _pdfController.isReady) {
      await _pdfController.goToPage(pageNumber: target);
    }
  }

  void _openSettingsSheet(ReaderSettingsModel current) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final appState = context.watch<AppState>();
          return ReaderSettingsSheet(
            settings: appState.readerSettings,
            isTextBook: false,
            onChanged: (updated) {
              appState.updateReaderSettings(updated);
              setModalState(() {});
            },
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    // ضمان إعادة النظام والاتجاهات عند مغادرة شاشة القارئ
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  PdfPageLayout _horizontalLayoutPages(
    List<PdfPage> pages,
    PdfViewerParams params,
  ) {
    final maxHeight = pages.fold<double>(
      0,
      (prev, page) => math.max(prev, page.height),
    );
    final pageLayouts = <Rect>[];
    double x = params.margin;
    for (final page in pages) {
      final y = (maxHeight - page.height) / 2 + params.margin;
      pageLayouts.add(
        Rect.fromLTWH(x, y, page.width, page.height),
      );
      x += page.width + params.margin;
    }
    return PdfPageLayout(
      pageLayouts: pageLayouts,
      documentSize: Size(x, maxHeight + params.margin * 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final book = appState.findBook(widget.bookId);
    final settings = appState.readerSettings;

    if (book == null || book.pdfPath == null || !File(book.pdfPath!).existsSync()) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBackToLibrary();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: _handleBackToLibrary,
            ),
            title: const Text('تعذّر فتح الكتاب'),
          ),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'لم يُعثر على ملف PDF المحلي لهذا الكتاب. قد يكون قد حُذف من الجهاز.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }

    if (!_initializedFromBook) {
      _initializedFromBook = true;
      _currentPage = book.lastPage.clamp(1, math.max(1, book.totalPages));
      _totalPages = math.max(1, book.totalPages);
    }

    final mode = settings.themeMode;
    final darkOverlayAlpha = (1.0 - settings.brightness).clamp(0.0, 0.78);
    final barBg = mode.barColor;
    final barFg = mode.isDark ? Colors.white : AppConstants.inkColor;
    final barMuted =
        mode.isDark ? const Color(0xFFB5C0BC) : AppConstants.mutedInkColor;

    return PopScope(
      // منع إغلاق التطبيق: الرجوع دائماً يعود إلى واجهة المكتبة
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackToLibrary();
        }
      },
      child: Scaffold(
        backgroundColor: mode.backgroundColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // عارض PDF عالي الأداء (PDFium) مع فلتر لوني مريح للعين
            ColorFiltered(
              colorFilter: mode == ReaderThemeMode.night
                  ? const ColorFilter.matrix([
                      -0.88, 0, 0, 0, 232,
                      0, -0.88, 0, 0, 232,
                      0, 0, -0.88, 0, 232,
                      0, 0, 0, 1, 0,
                    ])
                  : const ColorFilter.mode(
                      Colors.transparent,
                      BlendMode.dst,
                    ),
              child: PdfViewer.file(
                book.pdfPath!,
                controller: _pdfController,
                initialPageNumber: _currentPage,
                params: PdfViewerParams(
                  // يُعكس مسبقاً في الوضع الليلي لأن مرشح العكس يشمل الخلفية
                  backgroundColor: mode == ReaderThemeMode.night
                      ? const Color(0xFFF1EDEA)
                      : mode.backgroundColor,
                  margin: 8,
                  sizeDelegateProvider: const PdfViewerSizeDelegateProviderLegacy(
                    maxScale: 6.0,
                  ),
                  layoutPages: settings.horizontalScroll
                      ? _horizontalLayoutPages
                      : null,
                  onViewerReady: (document, controller) {
                    if (!mounted) return;
                    setState(() {
                      _totalPages = math.max(1, document.pages.length);
                      _currentPage =
                          _currentPage.clamp(1, _totalPages);
                    });
                    context.read<AppState>().updateBookProgress(
                          id: widget.bookId,
                          lastPage: _currentPage,
                          totalPages: _totalPages,
                        );
                  },
                  onPageChanged: (pageNumber) {
                    if (pageNumber == null || !mounted) return;
                    if (_currentPage != pageNumber) {
                      setState(() => _currentPage = pageNumber);
                      context.read<AppState>().updateBookProgress(
                            id: widget.bookId,
                            lastPage: pageNumber,
                            totalPages: _totalPages,
                          );
                    }
                  },
                  onGeneralTap: (context, controller, details) {
                    if (details.type == PdfViewerGeneralTapType.tap) {
                      _toggleBars();
                      return true;
                    }
                    return false;
                  },
                  errorBannerBuilder: (context, error, stackTrace, documentRef) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'تعذّر عرض ملف PDF: $error',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // طبقة التلوين الدافئة (ورقي دافئ / مريح للعين)
            if (mode.tintColor != Colors.transparent)
              IgnorePointer(
                child: Container(color: mode.tintColor),
              ),

            // طبقة التحكم في السطوع داخل القارئ
            if (darkOverlayAlpha > 0.01)
              IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(alpha: darkOverlayAlpha),
                ),
              ),

            // الشريط العلوي (يظهر ويختفي بالنقر على الشاشة)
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
                  left: 8,
                  right: 8,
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
                      onPressed: _handleBackToLibrary,
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: barFg,
                      tooltip: 'العودة إلى المكتبة',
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
                      onPressed: () =>
                          context.read<AppState>().toggleBookFavorite(book.id),
                      icon: Icon(
                        book.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: book.isFavorite
                            ? const Color(0xFFE6B422)
                            : barFg,
                      ),
                      tooltip: 'المفضلة',
                    ),
                    IconButton(
                      onPressed: _toggleOrientation,
                      icon: Icon(
                        _isLandscape
                            ? Icons.screen_lock_portrait_rounded
                            : Icons.screen_rotation_rounded,
                      ),
                      color: barFg,
                      tooltip: _isLandscape ? 'الوضع العمودي' : 'تدوير للوضع الأفقي',
                    ),
                    IconButton(
                      onPressed: () => _openSettingsSheet(settings),
                      icon: const Icon(Icons.tune_rounded),
                      color: barFg,
                      tooltip: 'إعدادات القراءة',
                    ),
                  ],
                ),
              ),
            ),

            // الشريط السفلي للتنقل السريع عبر الصفحات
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
                          onPressed: _currentPage > 1 && _pdfController.isReady
                              ? () => _pdfController.goToPage(
                                    pageNumber: _currentPage - 1,
                                  )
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
                            onChanged: _totalPages > 1
                                ? (v) => setState(() => _sliderDragValue = v)
                                : null,
                            onChangeEnd: _totalPages > 1
                                ? (v) async {
                                    final target = v.round().clamp(1, _totalPages);
                                    setState(() => _sliderDragValue = null);
                                    if (_pdfController.isReady) {
                                      await _pdfController.goToPage(
                                        pageNumber: target,
                                      );
                                    }
                                  }
                                : null,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed:
                              _currentPage < _totalPages && _pdfController.isReady
                                  ? () => _pdfController.goToPage(
                                        pageNumber: _currentPage + 1,
                                      )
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
                          onPressed: _showJumpToPageDialog,
                          icon: const Icon(Icons.find_in_page_outlined, size: 17),
                          label: Text(
                            'ص ${(_sliderDragValue ?? _currentPage.toDouble()).round()} / $_totalPages',
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: barFg,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              context.read<AppState>().toggleBookFinished(book.id),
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
              ),
            ),

            // مؤشر خفيف رقم الصفحة عند إخفاء الأشرطة
            if (!_barsVisible)
              Positioned(
                bottom: MediaQuery.paddingOf(context).bottom + 10,
                left: 16,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$_currentPage / $_totalPages',
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
