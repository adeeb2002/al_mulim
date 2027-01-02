import 'package:al_mulim/models/book_model.dart';
import 'package:al_mulim/screens/library/text_book_reader_screen.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _InMemoryLocalStorage extends LocalStorageService {
  LocalSnapshot snapshot = LocalSnapshot.empty();
  bool pending = false;

  @override
  Future<void> init() async {}

  @override
  Future<LocalSnapshot> loadSnapshot() async => snapshot;

  @override
  Future<void> saveSnapshot(LocalSnapshot snapshot) async {
    this.snapshot = snapshot;
  }

  @override
  Future<void> setHasPendingSync(bool value) async => pending = value;

  @override
  bool get hasPendingSync => pending;
}

class _OfflineCloudSync extends CloudSyncService {
  @override
  bool get isFirebaseConfigured => false;

  @override
  Future<bool> initialize() async => false;
}

void main() {
  testWidgets('القارئ: تمرير متصل وانتقال من الفهرس وحواشٍ أسفل الصفحة', (tester) async {
    final state = AppState(
      localStorage: _InMemoryLocalStorage(),
      cloudSync: _OfflineCloudSync(),
    );
    await state.initialize();
    final body = [
      for (var i = 1; i <= 120; i++) 'سطر رقم $i من المتن الطويل للتجربة في القراءة',
    ].join('\n');
    final book = await state.addTextBook(
      title: 'تجربة',
      content: '# الأول\n$body\n# الأخير\nخاتمة (1)\n\n## الحواشي\n(1) حاشية',
      collection: BookCollection.library,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(home: TextBookReaderScreen(bookId: book.id)),
      ),
    );
    await tester.pumpAndSettle();
    final total = state.findBook(book.id)!.totalPages;
    expect(total, greaterThan(2));
    expect(find.text('— 1 —'), findsOneWidget);

    await tester.timedDrag(
      find.byType(CustomScrollView),
      const Offset(0, -4000),
      const Duration(seconds: 2),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(state.findBook(book.id)!.lastPage, greaterThan(1));

    await tester.tap(find.byTooltip('الفهرس'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الأخير').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('(1) حاشية'), findsOneWidget);
    expect(find.text('— $total —'), findsOneWidget);

    // التمرير للأعلى من صفحة وسطى يُظهر ما قبلها
    await tester.timedDrag(
      find.byType(CustomScrollView),
      const Offset(0, 4000),
      const Duration(seconds: 2),
    );
    await tester.pumpAndSettle();
    expect(state.findBook(book.id)!.lastPage, lessThan(total));
    expect(tester.takeException(), isNull);
  });
}
