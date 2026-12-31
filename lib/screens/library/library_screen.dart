import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../widgets/controller_scope.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/arabic_text_utils.dart';
import '../../core/utils/docx_parser.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/arts_field.dart';
import '../../widgets/bookshelf_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/pdf_cloud_widgets.dart';
import '../../widgets/tashkeel_text_field.dart';
import 'book_wird_dialog.dart';
import 'pdf_reader_screen.dart';
import 'text_book_editor_screen.dart';
import 'text_book_reader_screen.dart';

enum _LibraryFilter {
  all('الكل'),
  favorites('المفضلة'),
  finished('المنتهى منها'),
  textBooks('الكتب النصية');

  const _LibraryFilter(this.label);
  final String label;
}

/// شاشة المكتبة وتُستخدم نفسها لقسم «مصنفاتي (كُتبي)» ببيانات مستقلة تماماً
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
        _LibraryFilter.all => true,
        _LibraryFilter.favorites => b.isFavorite,
        _LibraryFilter.finished => b.isFinished,
        _LibraryFilter.textBooks => b.type == BookType.text,
      };
      if (!matchesFilter) return false;
      if (_searchQuery.trim().isEmpty) return true;
      return ArabicTextUtils.matchesSearch(b.title, _searchQuery) ||
          ArabicTextUtils.matchesSearch(b.author, _searchQuery) ||
          ArabicTextUtils.matchesSearch(b.category, _searchQuery);
    }).toList();
  }

  /// نافذة العنوان والمؤلف والتصنيف عند استيراد ملف
  Future<({String title, String author, String category})?> _askBookDetails(
    String heading,
    String defaultTitle,
  ) async {
    final titleController = TextEditingController(text: defaultTitle);
    final authorController = TextEditingController();
    final categoryController = TextEditingController();

    return showDialog<({String title, String author, String category})>(
      context: context,
      builder: (ctx) => ControllerScope(
        controllers: [titleController, authorController, categoryController],
        child: AlertDialog(
          title: Text(heading),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TashkeelTextField(
                  controller: titleController,
                  labelText: 'عنوان الكتاب',
                  fontSize: 16,
                  lineHeight: 1.65,
                ),
                const SizedBox(height: 10),
                TashkeelTextField(
                  controller: authorController,
                  labelText: 'المؤلف (اختياري)',
                  fontSize: 15,
                  lineHeight: 1.6,
                ),
                const SizedBox(height: 10),
                ArtsField(controller: categoryController),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, (
                title: titleController.text,
                author: authorController.text,
                category: categoryController.text,
              )),
              child: const Text('إضافة للرف'),
            ),
          ],
        ),
      ),
    );
  }

  /// استيراد ملف Word ككتاب نصي
  Future<void> _importWordBook() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر ملف Word',
        type: FileType.custom,
        allowedExtensions: const ['docx'],
      );
      if (picked == null || picked.path == null || !mounted) return;

      final bytes = await File(picked.path!).readAsBytes();
      final content = await compute(DocxParser.parse, bytes);
      if (!mounted) return;

      final details = await _askBookDetails(
        'إضافة كتاب من Word',
        p.basenameWithoutExtension(picked.name),
      );
      if (details == null || !mounted) return;

      await context.read<AppState>().addTextBook(
            title: details.title,
            content: content,
            author: details.author,
            category: details.category,
            collection: widget.collection,
          );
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

      final details = await _askBookDetails(
        'إضافة كتاب PDF',
        p.basenameWithoutExtension(picked.name),
      );

      if (details != null && mounted) {
        await context.read<AppState>().addPdfBook(
              sourcePath: picked.path!,
              title: details.title,
              author: details.author,
              category: details.category,
              collection: widget.collection,
            );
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
                title: const Text('استيراد ملف Word (.docx)'),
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

  void _openBook(BookModel book) {
    if (book.type == BookType.pdf) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PdfReaderScreen(bookId: book.id),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TextBookReaderScreen(bookId: book.id),
        ),
      );
    }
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
              ListTile(
                leading: const Icon(Icons.menu_book_rounded),
                title: const Text('فتح الكتاب'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openBook(book);
                },
              ),
              ListTile(
                leading: const Icon(Icons.event_repeat_rounded),
                title: const Text('ورد الكتاب'),
                subtitle: book.wirdRange == null
                    ? null
                    : Text(
                        'من ص ${book.wirdRange!.$1} إلى ص ${book.wirdRange!.$2}',
                      ),
                onTap: () {
                  Navigator.pop(ctx);
                  showBookWirdDialog(context, appState, book);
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
              if (book.type == BookType.pdf) ..._cloudOptions(ctx, book),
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
    final filteredBooks = _applyFilter(allInCollection);
    final isMyBooks = widget.collection == BookCollection.myBooks;

    final favCount = allInCollection.where((b) => b.isFavorite).length;
    final finCount = allInCollection.where((b) => b.isFinished).length;
    final textCount =
        allInCollection.where((b) => b.type == BookType.text).length;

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
                        _LibraryFilter.all =>
                          '${f.label} (${allInCollection.length})',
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
                    onOpenBook: _openBook,
                    onBookOptions: _showBookOptions,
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
