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
  });

  final List<BookModel> books;
  final ValueChanged<BookModel> onOpenBook;
  final ValueChanged<BookModel> onBookOptions;
  final ValueChanged<BookModel> onToggleFavorite;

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

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
          itemCount: rows.length,
          itemBuilder: (context, rowIndex) {
            final rowBooks = rows[rowIndex];
            return _ShelfRow(
              books: rowBooks,
              booksPerRow: booksPerRow,
              onOpenBook: onOpenBook,
              onBookOptions: onBookOptions,
              onToggleFavorite: onToggleFavorite,
            );
          },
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
  });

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
          Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00F6F2EC),
                  Color(0x66F2ECE1),
                ],
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < booksPerRow; i++) ...[
                  Expanded(
                    child: i < books.length
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: _BookCoverCard(
                              book: books[i],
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
  });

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
              // المحتوى الداخلي للغلاف (العنوان، المؤلف، الشارة)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 22, 13, 18),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      book.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.5,
                      ),
                    ),
                    if (book.author.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppConstants.fontFamily,
                          fontSize: 9.8,
                          color: Colors.white.withValues(alpha: 0.85),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // أيقونة المفضلة أعلى الغلاف
              Positioned(
                top: 2,
                left: 2,
                child: InkWell(
                  onTap: onFavoriteTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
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
