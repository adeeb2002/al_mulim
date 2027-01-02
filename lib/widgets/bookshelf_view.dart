import 'dart:io';

import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../models/book_model.dart';
import 'pdf_cloud_widgets.dart';

/// عرض الكتب على هيئة رفوف مكتبة حقيقية مستوحاة من تطبيق (Moon+ Reader)
class BookshelfView extends StatelessWidget {
  const BookshelfView({
    super.key,
    required this.books,
    required this.onOpenBook,
    required this.onBookOptions,
    required this.onToggleFavorite,
    this.stopPages = const {},
  });

  final List<BookModel> books;
  final ValueChanged<BookModel> onOpenBook;
  final ValueChanged<BookModel> onBookOptions;
  final ValueChanged<BookModel> onToggleFavorite;

  /// صفحة توقف ورد القراءة لكل كتاب له ورد
  final Map<String, int> stopPages;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final booksPerRow = width >= 720
            ? 5
            : width >= 520
                ? 4
                : 3;

        final rows = <List<BookModel>>[];
        for (int i = 0; i < books.length; i += booksPerRow) {
          final end = (i + booksPerRow).clamp(0, books.length);
          rows.add(books.sublist(i, end));
        }

        return DecoratedBox(
          // خشب خلف الرفوف بألوانها، وتكرار التدرّج يوحي بالألواح
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1, 0),
              end: Alignment(-0.5, 0.02),
              colors: [
                Color(0xFF8C643F),
                Color(0xFF9C7248),
                Color(0xFF86603C),
                Color(0xFF94693F),
                Color(0xFF6F4C2E),
              ],
              stops: [0.0, 0.34, 0.6, 0.985, 1.0],
              tileMode: TileMode.repeated,
            ),
          ),
          child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 92),
          itemCount: rows.length,
          itemBuilder: (context, rowIndex) {
            final rowBooks = rows[rowIndex];
            return _ShelfRow(
              books: rowBooks,
              stopPages: stopPages,
              booksPerRow: booksPerRow,
              onOpenBook: onOpenBook,
              onBookOptions: onBookOptions,
              onToggleFavorite: onToggleFavorite,
            );
          },
          ),
        );
      },
    );
  }
}

class _ShelfRow extends StatelessWidget {
  const _ShelfRow({
    required this.books,
    required this.booksPerRow,
    required this.onOpenBook,
    required this.onBookOptions,
    required this.onToggleFavorite,
    required this.stopPages,
  });

  final Map<String, int> stopPages;
  final List<BookModel> books;
  final int booksPerRow;
  final ValueChanged<BookModel> onOpenBook;
  final ValueChanged<BookModel> onBookOptions;
  final ValueChanged<BookModel> onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      child: Column(
        children: [
          // مساحة الكتب المستندة فوق الرف الخشبي
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 14, 6, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < booksPerRow; i++) ...[
                  Expanded(
                    child: i < books.length
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: _BookCoverCard(
                              book: books[i],
                              stopPage: stopPages[books[i].id],
                              onTap: () => onOpenBook(books[i]),
                              onLongPress: () => onBookOptions(books[i]),
                              onFavoriteTap: () => onToggleFavorite(books[i]),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),

          // الرف الخشبي الواقعي (سطح علوي + حافة أمامية + ظل سفلي)
          Column(
            children: [
              // السطح العلوي للرف
              Container(
                height: 7,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFD7B084),
                      AppConstants.shelfTop,
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(3),
                  ),
                ),
              ),
              // الحافة الأمامية للرف الخشبي
              Container(
                height: 15,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF9F7045),
                      AppConstants.shelfFront,
                      Color(0xFF6B4626),
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(5),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppConstants.shelfShadow.withValues(alpha: 0.30),
                      blurRadius: 8,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BookCoverCard extends StatelessWidget {
  const _BookCoverCard({
    required this.book,
    required this.onTap,
    required this.onLongPress,
    required this.onFavoriteTap,
    this.stopPage,
  });

  final int? stopPage;
  final BookModel book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onFavoriteTap;

  @override
  Widget build(BuildContext context) {
    final baseColor = book.coverColor;
    final darker = Color.lerp(baseColor, Colors.black, 0.28) ?? baseColor;
    final lighter = Color.lerp(baseColor, Colors.white, 0.14) ?? baseColor;
    final percent = (book.progress * 100).round();

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AspectRatio(
        aspectRatio: 0.69,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              bottomLeft: Radius.circular(6),
              topRight: Radius.circular(2),
              bottomRight: Radius.circular(2),
            ),
            gradient: LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [darker, baseColor, lighter, baseColor],
              stops: const [0.0, 0.12, 0.22, 1.0],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 6,
                offset: const Offset(-2, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (book.coverPath != null)
                Image.file(
                  File(book.coverPath!),
                  fit: BoxFit.cover,
                  cacheWidth: 360,
                  // إن فُقدت الصورة يظهر الغلاف المرسوم تحتها
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),

              // إطار زخرفي خفيف مستوحى من تجليد الكتب العلمية الكلاسيكي
              Positioned.fill(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(6, 7, 10, 7),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                      width: 0.8,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              // بلا غلاف مرفق: الكتاب النصي يظهر بصفحته الأولى
              if (book.coverPath == null && book.type == BookType.text)
                _FirstPage(book: book)
              else if (book.coverPath == null)
                _TitleCover(book: book),

              if (stopPage != null)
                Positioned(
                  top: 25,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: AppConstants.pureWhite.withValues(alpha: 0.92),
                    child: Text(
                      'تتوقف عند ص $stopPage',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.primaryDark,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),

              // أيقونة المفضلة أعلى الغلاف
              Positioned(
                top: 2,
                left: 2,
                child: InkWell(
                  onTap: onFavoriteTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0x4D000000),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      book.isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 16,
                      color: book.isFavorite
                          ? const Color(0xFFFFD54F)
                          : Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ),
              ),

              // شارة النوع (PDF / نصي)
              Positioned(
                top: 5,
                right: 11,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.30),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    book.type == BookType.pdf ? 'PDF' : 'نصي',
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                ),
              ),

              // حالة الملف في السحابة
              Positioned(
                left: 4,
                bottom: 21,
                child: PdfCloudBadge(book: book),
              ),

              // شريط الحالة أسفل الغلاف (مكتمل أو نسبة التقدم)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  color: book.isFinished
                      ? AppConstants.goldAccent.withValues(alpha: 0.92)
                      : Colors.black.withValues(alpha: 0.34),
                  child: Text(
                    book.isFinished
                        ? 'مُنتهى'
                        : 'ص ${book.lastPage} • $percent%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FirstPage extends StatelessWidget {
  const _FirstPage({required this.book});

  final BookModel book;

  @override
  Widget build(BuildContext context) {
    final content = book.textContent ?? '';
    final start = content
        .substring(0, content.length < 400 ? content.length : 400)
        .replaceAll(RegExp(r'^#+ +', multiLine: true), '');
    const style = TextStyle(
      fontFamily: AppConstants.fontFamily,
      color: AppConstants.inkColor,
      height: 1.5,
    );
    return Container(
      color: const Color(0xFFFBF7EC),
      margin: const EdgeInsets.only(right: 7),
      padding: const EdgeInsets.fromLTRB(7, 22, 7, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: style.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: book.coverColor,
            ),
          ),
          if (book.author.isNotEmpty)
            Text(
              book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: style.copyWith(fontSize: 8),
            ),
          Divider(height: 8, color: book.coverColor),
          Expanded(
            child: Text(
              start,
              overflow: TextOverflow.fade,
              textAlign: TextAlign.justify,
              style: style.copyWith(fontSize: 6.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleCover extends StatelessWidget {
  const _TitleCover({required this.book});

  final BookModel book;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: AppConstants.fontFamily,
      color: Colors.white,
      height: 1.5,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 22, 13, 18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            book.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: style.copyWith(fontSize: 12.2, fontWeight: FontWeight.w700),
          ),
          if (book.author.isNotEmpty)
            Text(
              book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: style.copyWith(fontSize: 9.8),
            ),
        ],
      ),
    );
  }
}
