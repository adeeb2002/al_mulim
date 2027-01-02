import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/doc_parser.dart';
import '../../core/utils/docx_parser.dart';
import '../../services/cloud_sync_service.dart';
import '../../widgets/book_details_dialog.dart';
import 'wird_view.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/bookshelf_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/pdf_cloud_widgets.dart';
import 'pdf_reader_screen.dart';
import 'text_book_editor_screen.dart';
import 'text_book_reader_screen.dart';

enum _LibraryFilter {
  all('الكل'),
  favorites('المفضلة'),
  finished('المنتهى منه'),
  textBooks('الكتب النصية');

  const _LibraryFilter(this.label);
  final String label;
}

/// شاشة المكتبة وتُستخدم نفسها لقسم «مصنفاتي (كُتبي)» ببيانات مستقلة تماماً
/// يفتح الكتاب بقارئه ويتذكره ليُفتح تلقائياً إن طُلب
void openBook(BuildContext context, BookModel book) {
  final appState = context.read<AppState>();
  appState.updateReaderSettings(
    appState.readerSettings.copyWith(lastBookId: book.id),
  );
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => book.type == BookType.pdf
          ? PdfReaderScreen(bookId: book.id)
          : TextBookReaderScreen(bookId: book.id),
    ),
  );
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.collection,
  });

  final BookCollection collection;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  _LibraryFilter _filter = _LibraryFilter.all;
  String _searchQuery = '';
  String? _art;
  final Set<String> _coverTried = {};
  bool _searching = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<BookModel> _applyFilter(List<BookModel> source) {
    return source.where((b) {
      final matchesFilter = switch (_filter) {
        // المنتهى منه يُخفى من القائمة الرئيسية
        _LibraryFilter.all => !b.isFinished,
        _LibraryFilter.favorites => b.isFavorite,
        _LibraryFilter.finished => b.isFinished,
        _LibraryFilter.textBooks => b.type == BookType.text,
      };
      if (!matchesFilter) return false;
      if (_art != null && !b.hasCategory(_art!)) return false;
      if (_searchQuery.trim().isEmpty) return true;
      return ArabicTextUtils.matchesSearch(b.title, _searchQuery) ||
          ArabicTextUtils.matchesSearch(b.author, _searchQuery) ||
          ArabicTextUtils.matchesSearch(b.category, _searchQuery);
    }).toList();
  }

  /// استيراد ملف Word (.doc أو .docx) ككتاب نصي
  Future<void> _importWordBook() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر ملف Word',
        type: FileType.custom,
        allowedExtensions: const ['doc', 'docx'],
      );
      if (picked == null || picked.path == null || !mounted) return;

      // القراءة والتحليل في خيط خلفي حتى لا تعلق الواجهة مع الملفات الكبيرة
      final navigator = Navigator.of(context, rootNavigator: true);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      final String content;
      try {
        content = await compute(parseWordFile, picked.path!);
      } finally {
        navigator.pop();
      }
      if (!mounted) return;

      final details = await askBookDetails(
        context,
        heading: 'إضافة كتاب من Word',
        askWird: true,
        title: p.basenameWithoutExtension(picked.name),
      );
      if (details == null || !mounted) return;

      final appState = context.read<AppState>();
      final book = await appState.addTextBook(
        title: details.title,
        content: content,
        author: details.author,
        category: details.category,
        collection: widget.collection,
      );
      await _afterAdd(appState, book, details);
      messenger.showSnackBar(
        const SnackBar(content: Text('أُضيف كتاب الوورد إلى الرف.')),
      );
    } on DocxException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر استيراد ملف الوورد.')),
      );
    }
  }

  Future<void> _importPdfBook() async {
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر ملف PDF',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (picked == null || picked.path == null || !mounted) return;

      final details = await askBookDetails(
        context,
        heading: 'إضافة كتاب PDF',
        askWird: true,
        title: p.basenameWithoutExtension(picked.name),
      );

      if (details != null && mounted) {
        final appState = context.read<AppState>();
        final book = await appState.addPdfBook(
          sourcePath: picked.path!,
          title: details.title,
          author: details.author,
          category: details.category,
          collection: widget.collection,
        );
        await _afterAdd(appState, book, details);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تمت إضافة كتاب PDF إلى الرف بنجاح.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر استيراد ملف PDF: $e')),
        );
      }
    }
  }

  Future<void> _afterAdd(
    AppState appState,
    BookModel book,
    BookDetails details,
  ) async {
    if (details.coverPath != null) {
      await appState.setBookCover(book.id, details.coverPath!);
    }
    final daily = details.wirdDaily ?? 0;
    if (daily > 0) {
      await startWird(
        appState,
        book.id,
        book.title,
        daily,
        details.wirdTotal,
        startPage: details.wirdStartPage,
      );
    }
  }

  Future<void> _attachCover(BookModel book) async {
    final appState = context.read<AppState>();
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked?.path != null) await appState.setBookCover(book.id, picked!.path!);
  }

  /// ترتيب الكتب بالسحب، ويُحفظ فوراً
  Future<void> _reorder() async {
    final appState = context.read<AppState>();
    final books = appState.booksIn(widget.collection);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (ctx, setState) => Scaffold(
            appBar: AppBar(title: const Text('ترتيب الكتب — اسحب لنقلها')),
            body: ReorderableListView(
              onReorderItem: (from, to) {
                setState(() => books.insert(to, books.removeAt(from)));
                appState.reorderBooks(
                  widget.collection,
                  [for (final b in books) b.id],
                );
              },
              children: [
                for (final b in books)
                  ListTile(
                    key: ValueKey(b.id),
                    leading: const Icon(Icons.drag_indicator_rounded),
                    title: Text(b.title),
                    subtitle: b.author.isEmpty ? null : Text(b.author),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// يرسم أغلفة PDF الناقصة واحداً بعد واحد
  Future<void> _makeCovers(List<BookModel> books) async {
    final appState = context.read<AppState>();
    for (final b in books) {
      if (b.type != BookType.pdf || b.coverPath != null) continue;
      if (b.pdfPath == null || !_coverTried.add(b.id)) continue;
      await appState.generatePdfCover(b.id);
    }
  }

  Future<void> _editPdfDetails(BookModel book) async {
    final appState = context.read<AppState>();
    final details = await askBookDetails(
      context,
      heading: 'تعديل بيانات الكتاب',
      title: book.title,
      author: book.author,
      category: book.category,
      coverPath: book.coverPath,
      confirmLabel: 'حفظ',
    );
    if (details == null) return;
    await appState.updateBookMetadata(
      id: book.id,
      title: details.title.trim().isEmpty ? null : details.title.trim(),
      author: details.author.trim(),
      category: details.category,
    );
    final cover = details.coverPath;
    if (cover != null && cover != book.coverPath) {
      await appState.setBookCover(book.id, cover);
    }
  }

  void _chooseArt(BookModel book) {
    final appState = context.read<AppState>();
    var selected = book.category;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اختر فناً أو أكثر للكتاب',
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                ArtPicker(
                  value: selected,
                  onChanged: (art) => setState(() => selected = art),
                  onDone: () {
                    Navigator.pop(ctx);
                    appState.updateBookMetadata(
                      id: book.id,
                      category: selected,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// بيان صريح: هل الكتاب مرفوع على السحابة؟ مع الرفع أو إعادة المحاولة
  Widget _cloudStatus(BuildContext sheet, BookModel book) {
    final appState = context.read<AppState>();
    final pdf = book.type == BookType.pdf;
    final signedIn = appState.isPdfCloudReady;
    final uploaded = pdf
        ? appState.pdfState(book) == PdfFileState.synced ||
            appState.pdfState(book) == PdfFileState.cloudOnly
        : signedIn && book.cloudSynced;
    final tooLarge = !pdf && !CloudSyncService.fitsInCloud(book);
    final text = uploaded
        ? 'مرفوع على السحابة ✓'
        : !signedIn
            ? 'غير مرفوع: سجّل الدخول بحساب جوجل'
            : tooLarge
                ? 'غير مرفوع: أكبر من حد المزامنة، محفوظ على هذا الجهاز فقط'
                : 'غير مرفوع على السحابة';
    final canRetry = !pdf && signedIn && !uploaded && !tooLarge;
    return ListTile(
      leading: Icon(
        uploaded ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
        color: uploaded ? AppConstants.primaryColor : AppConstants.goldAccent,
      ),
      title: Text(text),
      trailing: canRetry ? const Text('رفع الآن') : null,
      onTap: canRetry
          ? () {
              Navigator.pop(sheet);
              appState.syncNow();
            }
          : null,
    );
  }

  void _openAddTextBook() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TextBookEditorScreen(collection: widget.collection),
      ),
    );
  }

  void _openAddSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.collection == BookCollection.myBooks
                    ? 'إضافة إلى مصنفاتي (كُتبي)'
                    : 'إضافة كتاب إلى المكتبة',
                style: const TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppConstants.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: AppConstants.primaryColor,
                  ),
                ),
                title: const Text('استيراد كتاب PDF'),
                subtitle: const Text(
                  'من ذاكرة الجهاز ويُحفظ محلياً للقراءة دون إنترنت',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _importPdfBook();
                },
              ),
              const Divider(height: 12),
              ListTile(
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7EEF8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    color: Color(0xFF23476B),
                  ),
                ),
                title: const Text('استيراد ملف Word (.doc / .docx)'),
                subtitle: const Text(
                  'يُستخرج نصه ويُقرأ ككتاب نصي منسّق',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _importWordBook();
                },
              ),
              const Divider(height: 12),
              ListTile(
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF3E3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.text_snippet_outlined,
                    color: AppConstants.goldAccent,
                  ),
                ),
                title: const Text('إضافة كتاب نصي يدوياً'),
                subtitle: const Text(
                  'لصق المحتوى النصي بالتشكيل الكامل وقراءته بتنسيق كتاب',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddTextBook();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openBook(BookModel book) => openBook(context, book);

  void _longPress(BookModel book) {
    final appState = context.read<AppState>();
    if (wirdFor(appState, book) == null) return _showBookOptions(book);
    showWirdDialog(context, book, onOptions: () => _showBookOptions(book));
  }

  void _showBookOptions(BookModel book) {
    final appState = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _cloudStatus(ctx, book),
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('إرفاق غلاف'),
                onTap: () {
                  Navigator.pop(ctx);
                  _attachCover(book);
                },
              ),
              if (wirdFor(appState, book) == null)
                ListTile(
                  leading: const Icon(Icons.event_repeat_rounded),
                  title: const Text('إضافة ورد للكتاب'),
                  onTap: () {
                    Navigator.pop(ctx);
                    askNewWird(context, book);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.menu_book_rounded),
                title: const Text('فتح الكتاب'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openBook(book);
                },
              ),
              ListTile(
                leading: Icon(
                  book.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: book.isFavorite ? AppConstants.goldAccent : null,
                ),
                title: Text(
                  book.isFavorite ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  appState.toggleBookFavorite(book.id);
                },
              ),
              ListTile(
                leading: Icon(
                  book.isFinished
                      ? Icons.check_circle_rounded
                      : Icons.check_circle_outline_rounded,
                  color: book.isFinished ? AppConstants.primaryColor : null,
                ),
                title: Text(
                  book.isFinished
                      ? 'إرجاع إلى قيد القراءة'
                      : 'تعليم ككتاب منتهى منه',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  appState.toggleBookFinished(book.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.category_outlined),
                title: const Text('تصنيف حسب الفن'),
                onTap: () {
                  Navigator.pop(ctx);
                  _chooseArt(book);
                },
              ),
              if (book.type == BookType.pdf) ...[
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('تعديل بيانات الكتاب'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _editPdfDetails(book);
                  },
                ),
                ..._cloudOptions(ctx, book),
              ],
              if (book.type == BookType.text)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('تعديل النص والبيانات'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TextBookEditorScreen(
                          collection: widget.collection,
                          existingBook: book,
                        ),
                      ),
                    );
                  },
                ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppConstants.dangerColor,
                ),
                title: const Text(
                  'حذف الكتاب',
                  style: TextStyle(color: AppConstants.dangerColor),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('حذف الكتاب'),
                      content: Text(
                        book.cloudPath == null
                            ? 'هل تريد حذف «${book.title}» من الرف؟'
                            : 'سيُحذف «${book.title}» من السحابة ومن كل أجهزتك. هل تريد المتابعة؟',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('إلغاء'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppConstants.dangerColor,
                          ),
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('حذف'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await appState.deleteBook(book.id);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// خيارات ملف PDF في السحابة حسب حالته
  List<Widget> _cloudOptions(BuildContext sheet, BookModel book) {
    final appState = context.read<AppState>();
    final error = appState.transferError(book.id);
    Widget tile(IconData icon, String title, String? subtitle, VoidCallback run) =>
        ListTile(
          leading: Icon(icon, color: AppConstants.primaryColor),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          onTap: () {
            Navigator.pop(sheet);
            run();
          },
        );

    return switch (appState.pdfState(book)) {
      PdfFileState.notUploaded => [
          tile(
            Icons.cloud_upload_outlined,
            error == null ? 'رفع إلى السحابة الآن' : 'إعادة محاولة الرفع',
            error,
            () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await appState.uploadPdf(book.id);
              final failure = appState.transferError(book.id);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    failure ?? (ok ? 'تم رفع الكتاب إلى السحابة.' : 'تعذّر الرفع.'),
                  ),
                ),
              );
            },
          ),
        ],
      PdfFileState.cloudOnly => [
          tile(
            Icons.cloud_download_outlined,
            'تنزيل إلى هذا الجهاز',
            book.fileSize == null ? null : formatFileSize(book.fileSize!),
            () => appState.downloadPdf(book.id),
          ),
        ],
      PdfFileState.synced => [
          tile(
            Icons.cloud_sync_outlined,
            'إعادة رفع الملف',
            'إن تعذّر تنزيله على جهاز آخر',
            () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await appState.uploadPdf(book.id);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    appState.transferError(book.id) ??
                        (ok ? 'تم رفع الكتاب إلى السحابة.' : 'تعذّر الرفع.'),
                  ),
                ),
              );
            },
          ),
          tile(
            Icons.phonelink_erase_rounded,
            'إزالة النسخة من هذا الجهاز',
            'يبقى الكتاب في السحابة ويمكن تنزيله لاحقاً',
            () async {
              final ok = await confirmAction(
                context,
                title: 'إزالة النسخة من الجهاز',
                message:
                    'يبقى «${book.title}» في السحابة، وتحتاج إنترنت لتنزيله مجدداً.',
                confirmLabel: 'إزالة',
              );
              if (ok) await appState.removeLocalPdf(book.id);
            },
          ),
        ],
      _ => const [],
    };
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final allInCollection = appState.booksIn(widget.collection);
    final isMyBooks = widget.collection == BookCollection.myBooks;
    final arts = {
      for (final b in allInCollection)
        if (b.category != noArt) b.category,
      for (final a in appState.itemsOf('art')) '${a['title']}',
    };
    // الفن المختار قد يختفي بتغيير تصنيف آخر كتبه
    if (!arts.contains(_art)) _art = null;
    final filteredBooks = _applyFilter(allInCollection);
    final activeCount = allInCollection.where((b) => !b.isFinished).length;

    final favCount = allInCollection.where((b) => b.isFavorite).length;
    final finCount = allInCollection.where((b) => b.isFinished).length;
    final textCount =
        allInCollection.where((b) => b.type == BookType.text).length;
    final openLast = appState.readerSettings.openLastBook;
    if (allInCollection.any((b) =>
        b.type == BookType.pdf &&
        b.coverPath == null &&
        !_coverTried.contains(b.id))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _makeCovers(allInCollection);
      });
    }

    return Scaffold(
      body: Column(
        children: [
          // شريط البحث والفلاتر (الكل / المفضلة / المنتهى منها / الكتب النصية)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                if (_searching)
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'ابحث عن كتاب أو مؤلف...',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _searching = false;
                            });
                          },
                        ),
                      ),
                    ),
                  )
                else ...[
                  Expanded(
                    child: Text(
                      isMyBooks
                          ? 'مصنفاتي ومختصراتي (${allInCollection.length})'
                          : 'رفوف المكتبة (${allInCollection.length})',
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _searching = true),
                    icon: const Icon(Icons.search_rounded),
                    tooltip: 'بحث',
                    visualDensity: VisualDensity.compact,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'خيارات المكتبة',
                    onSelected: (v) {
                      if (v == 'order') {
                        _reorder();
                      } else {
                        appState.updateReaderSettings(
                          appState.readerSettings.copyWith(
                            openLastBook: !openLast,
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'order',
                        child: Text('ترتيب الكتب'),
                      ),
                      CheckedPopupMenuItem(
                        value: 'last',
                        checked: openLast,
                        child: const Text('فتح آخر كتاب تلقائياً'),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: _openAddTextBook,
                    icon: const Icon(Icons.post_add_rounded, size: 19),
                    label: const Text('كتاب نصي'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // تبويبات التصنيف والحالة (مخصصة للمفضلة والمنتهى من قراءتها)
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              children: [
                for (final f in _LibraryFilter.values) ...[
                  ChoiceChip(
                    selected: _filter == f,
                    label: Text(
                      switch (f) {
                        _LibraryFilter.all => '${f.label} ($activeCount)',
                        _LibraryFilter.favorites => '${f.label} ($favCount)',
                        _LibraryFilter.finished => '${f.label} ($finCount)',
                        _LibraryFilter.textBooks => '${f.label} ($textCount)',
                      },
                    ),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),

          if (arts.isNotEmpty)
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                children: [
                  for (final art in <String?>[null, ...arts]) ...[
                    FilterChip(
                      label: Text(art ?? 'كل الفنون'),
                      selected: _art == art,
                      onSelected: (_) => setState(() => _art = art),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),

          const Divider(height: 1),
          const PdfTransferBanner(),

          // رفوف الكتب الواقعية المستوحاة من Moon+ Reader
          Expanded(
            child: filteredBooks.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 84),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: AppConstants.primaryLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              isMyBooks
                                  ? Icons.auto_stories_outlined
                                  : Icons.local_library_outlined,
                              size: 36,
                              color: AppConstants.primaryColor,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _filter == _LibraryFilter.all
                                ? (isMyBooks
                                    ? 'لا توجد مصنفات بعد'
                                    : 'مكتبتك فارغة حالياً')
                                : 'لا توجد كتب في «${_filter.label}»',
                            style: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isMyBooks
                                ? 'أضف الكتب التي ألّفتها أو اختصرتها أو علّقت عليها كملف PDF أو كتاب نصي.'
                                : 'استورد كتب PDF أو أضف كتاباً نصياً عبر لصق محتواه لتظهر على الرفوف.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: AppConstants.fontFamily,
                              fontSize: 13.5,
                              color: AppConstants.mutedInkColor,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _importPdfBook,
                                icon: const Icon(Icons.picture_as_pdf_rounded,
                                    size: 19),
                                label: const Text('استيراد PDF'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _importWordBook,
                                icon: const Icon(Icons.description_outlined,
                                    size: 19),
                                label: const Text('استيراد Word'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _openAddTextBook,
                                icon: const Icon(Icons.text_snippet_outlined,
                                    size: 19),
                                label: const Text('إضافة كتاب نصي'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : BookshelfView(
                    books: filteredBooks,
                    stopPages: wirdStopPages(appState),
                    onOpenBook: _openBook,
                    onBookOptions: _longPress,
                    onToggleFavorite: (book) =>
                        appState.toggleBookFavorite(book.id),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add_rounded),
        label: Text(isMyBooks ? 'إضافة مصنَّف' : 'إضافة كتاب'),
      ),
    );
  }
}
