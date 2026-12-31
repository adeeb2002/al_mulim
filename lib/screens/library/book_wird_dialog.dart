import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/controller_scope.dart';
import 'pdf_reader_screen.dart';
import 'text_book_reader_screen.dart';

/// إعدادات ورد الكتاب: عدد صفحاته و«البدء من صفحة»
Future<void> showBookWirdDialog(
  BuildContext context,
  AppState appState,
  BookModel book,
) async {
  final pages = TextEditingController(text: '${book.wirdPages ?? 5}');
  final from = TextEditingController(
    text: '${book.wirdFrom ?? book.lastPage}',
  );
  Widget number(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label),
      );

  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [pages, from],
      child: AlertDialog(
        title: const Text('ورد الكتاب'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (book.wirdRange case final range?)
                Text('الورد الحالي: من ص ${range.$1} إلى ص ${range.$2}'),
              number(pages, 'عدد صفحات الورد'),
              number(from, 'البدء من صفحة'),
              if (book.wirdPages != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'next'),
                  child: const Text('الانتقال إلى الورد التالي'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'clear'),
                  child: const Text('إلغاء الورد'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('حفظ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'open'),
            child: const Text('حفظ وفتح'),
          ),
        ],
      ),
    ),
  );

  switch (action) {
    case 'next':
      await appState.advanceBookWird(book.id);
    case 'clear':
      await appState.clearBookWird(book.id);
    case 'save' || 'open':
      final start = int.tryParse(from.text) ?? 1;
      await appState.setBookWird(
        book.id,
        pages: int.tryParse(pages.text) ?? 5,
        from: start,
      );
      if (action != 'open' || !context.mounted) return;
      final page = appState.findBook(book.id)!.wirdFrom!;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => book.type == BookType.pdf
              ? PdfReaderScreen(bookId: book.id, initialPage: page)
              : TextBookReaderScreen(bookId: book.id, initialPage: page),
        ),
      );
  }
}
