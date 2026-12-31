import 'dart:io';

import 'package:al_mulim/models/book_model.dart';
import 'package:al_mulim/models/matn_session_model.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:al_mulim/widgets/arts_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

MatnWird _wird(int n, DateTime created) =>
    MatnWird(id: '$n', number: n, text: 'متن $n', createdAt: created);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('addenda');
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('تسلسل اليوم: مراجعة 1 ثم 2 ثم الحفظ الجديد', () {
    final now = DateTime(2027, 1, 4, 10);
    List<String> sequence(List<MatnWird> wirds, {bool all = false}) =>
        MatnCounterState(wirds: wirds, reviewAll: all, updatedAt: now)
            .todaySequence(now)
            .map((e) => '${e.$2 ? 'م' : 'ح'}${e.$1.number}')
            .toList();

    expect(sequence([_wird(1, now)]), ['ح1']);
    expect(
      sequence([_wird(1, DateTime(2027, 1, 3)), _wird(2, now)]),
      ['م1', 'ح2'],
    );
    final four = [
      for (var i = 1; i <= 4; i++) _wird(i, DateTime(2027, 1, i, 9)),
    ];
    expect(sequence(four), ['م2', 'م3', 'ح4']);
    expect(sequence(four, all: true), ['م1', 'م2', 'م3', 'ح4']);
  });

  test('التكرار يتراكم في سجل الورد 33 ثم 66 ثم 99 ويبقى بعد الإغلاق', () async {
    final state = AppState();
    await state.initialize();
    final source = File('${dir.path}/matn.pdf')..writeAsBytesSync([1]);
    await state.addMatnWird(text: 'البيت', sourcePath: source.path, isPdf: true);
    await state.updateMatnTarget(33);
    final totals = <int>[];
    for (var round = 0; round < 3; round++) {
      for (var i = 0; i < 33; i++) {
        await state.incrementMatnCounter();
      }
      totals.add(state.counterState.wirds.single.total);
    }
    expect(totals, [33, 66, 99]);

    final again = AppState();
    await again.initialize();
    final wird = again.counterState.wirds.single;
    expect(wird.total, 99);
    expect(again.matnFile(wird.attachment!).existsSync(), isTrue);

    // كتابة متن آخر يدوياً لا تُحتسب على الورد
    await again.updateMatnText('غيره');
    for (var i = 0; i < 33; i++) {
      await again.incrementMatnCounter();
    }
    expect(again.counterState.wirds.single.total, 99);
  });

  test('ورد الكتاب يبدأ من الصفحة المحددة ولا يتقدم إلا بطلب', () async {
    final state = AppState();
    await state.initialize();
    final book = await state.addTextBook(
      title: 'متن',
      content: List.filled(2000, 'كلمة طيبة').join(' '),
      collection: BookCollection.library,
    );
    await state.setBookWird(book.id, pages: 3, from: 4);
    expect(state.findBook(book.id)!.wirdRange, (4, 6));
    await state.updateBookProgress(id: book.id, lastPage: 6);
    expect(state.findBook(book.id)!.wirdRange, (4, 6));
    await state.advanceBookWird(book.id);
    expect(state.findBook(book.id)!.wirdRange, (7, 9));
    final restored = BookModel.fromJson(state.findBook(book.id)!.toJson());
    expect(restored.wirdRange, (7, 9));
    await state.clearBookWird(book.id);
    expect(state.findBook(book.id)!.wirdRange, isNull);
  });

  testWidgets('اختيار أكثر من فن ثم «تم»', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ArtsField(controller: controller))),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التزكية'));
    await tester.tap(find.text('العقيدة'));
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(controller.text, 'العقيدة، التزكية');
    expect(splitArts(controller.text), ['العقيدة', 'التزكية']);
  });
}
