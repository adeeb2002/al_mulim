import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/reading_wird.dart';
import '../../models/book_model.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';
import '../../widgets/book_details_dialog.dart';

/// الكتاب المرتبط بالورد: بمعرّفه، وإلا بتطابق الاسم
BookModel? wirdBook(AppState appState, Map<String, dynamic> wird) {
  final linked = appState.findBook(wird['bookId'] as String? ?? '');
  if (linked != null) return linked;
  for (final b in appState.allBooks) {
    if (b.title == wird['title']) return b;
  }
  return null;
}

/// معرّف الكتاب ← صفحة التوقف، لعرضها على الأغلفة
Map<String, int> wirdStopPages(AppState appState) {
  final today = DateFormatter.dayKey(DateTime.now());
  return {
    for (final w in appState.itemsOf('wird'))
      if (wirdBook(appState, w) case final book?)
        book.id: wirdStopPage(w, today),
  };
}

/// ورد هذا الكتاب إن وُجد
Map<String, dynamic>? wirdFor(AppState appState, BookModel book) {
  for (final w in appState.itemsOf('wird')) {
    if (wirdBook(appState, w)?.id == book.id) return w;
  }
  return null;
}

/// ورد جديد لكتاب قائم
Future<void> askNewWird(BuildContext context, BookModel book) async {
  final daily = TextEditingController(text: '10');
  final total = TextEditingController(
    text: book.totalPages > 1 ? '${book.totalPages}' : '',
  );
  final startPage = TextEditingController(
    text: book.lastPage > 1 ? '${book.lastPage}' : '',
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [daily, total, startPage],
      child: AlertDialog(
        title: Text(book.title),
        content: SingleChildScrollView(
          child: WirdFields(
            daily: daily,
            total: total,
            startPage: startPage,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
  final amount = int.tryParse(daily.text) ?? 0;
  final pages = int.tryParse(total.text);
  final start = int.tryParse(startPage.text);
  if (ok != true || amount < 1 || !context.mounted) return;
  await startWird(
    context.read<AppState>(),
    book.id,
    book.title,
    amount,
    pages,
    startPage: start,
  );
}

/// بيانات الورد في مربع مستقل عند الضغط المطوّل
Future<void> showWirdDialog(
  BuildContext context,
  BookModel book, {
  required VoidCallback onOptions,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Consumer<AppState>(
      builder: (ctx, appState, _) {
        final wird = wirdFor(appState, book);
        if (wird == null) return const SizedBox.shrink();
        final today = DateFormatter.dayKey(DateTime.now());
        final paused = wird['pausedOn'] != null;
        final stop = wirdStopPage(wird, today);
        final finish = wirdFinishDate(wird, today);
        final start = DateTime.parse(wird['start'] as String);
        String both(DateTime d) =>
            '${DateFormatter.formatHijri(d, includeWeekday: false)}\n'
            '${DateFormatter.formatGregorian(d)}';
        final behind = stop - book.lastPage;

        return AlertDialog(
          title: Text('ورد «${book.title}»'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تتوقف القراءة عند صفحة $stop',
                  style: const TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontWeight: FontWeight.w700,
                    color: AppConstants.primaryDark,
                  ),
                ),
                Text('${wird['daily']} صفحات يومياً'),
                Text(paused
                    ? 'متوقف مؤقتاً'
                    : behind > 0
                        ? 'بقي لورد اليوم $behind صفحة'
                        : 'أنجزت ورد اليوم'),
                const SizedBox(height: 8),
                Text('تاريخ البدء:\n${both(start)}'),
                const SizedBox(height: 8),
                Text(finish == null
                    ? 'تاريخ الانتهاء: أدخل إجمالي الصفحات لحسابه'
                    : 'تاريخ الانتهاء المتوقع:\n${both(finish)}'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => appState.saveItem('wird', {
                'id': wird['id'],
                ...toggleWirdPause(wird, today),
              }),
              child: Text(paused ? 'استئناف' : 'إيقاف مؤقت'),
            ),
            TextButton(
              onPressed: () async {
                final ok = await confirmAction(
                  ctx,
                  title: 'حذف الورد',
                  message: 'هل تريد حذف ورد «${book.title}»؟',
                );
                if (!ok || !ctx.mounted) return;
                Navigator.pop(ctx);
                await appState.deleteItem(wird['id'] as String);
              },
              child: const Text('حذف الورد'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                onOptions();
              },
              child: const Text('خيارات الكتاب'),
            ),
          ],
        );
      },
    ),
  );
}
