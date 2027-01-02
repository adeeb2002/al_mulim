import 'dart:convert';

import 'package:al_mulim/app.dart';
import 'package:al_mulim/core/constants/app_constants.dart';
import 'package:al_mulim/core/utils/studio_doc.dart';
import 'package:al_mulim/screens/writing/studio_embeds.dart';
import 'package:al_mulim/screens/writing/writing_editor_screen.dart';
import 'package:al_mulim/screens/writing/writing_screen.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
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
  testWidgets('الكتابة: قالب ثم إدراج حاشية وجدول وحفظ تلقائي', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState(
      localStorage: _InMemoryLocalStorage(),
      cloudSync: _OfflineCloudSync(),
    );
    await state.initialize();
    state.setSection(AppSection.writing);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const AlMulimApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('مستند جديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شرح متن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حسناً'));
    await tester.pumpAndSettle();
    expect(find.byType(WritingEditorScreen), findsOneWidget);

    final controller =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    controller.updateSelection(
      TextSelection.collapsed(offset: controller.document.length - 1),
      ChangeSource.local,
    );
    insertEmbed(controller, 'footnote', 'حاشية', block: false);
    insertEmbed(controller, 'table', jsonEncode({'rows': [['أ', 'ب']]}));
    insertEmbed(controller, 'box', jsonEncode({'kind': 'فائدة', 'text': 'نص'}));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    final draft = state.itemsOf('writing').single;
    final text = studioText(jsonDecode('${draft['delta']}') as List<dynamic>);
    expect(text, contains('(1) حاشية'));
    expect(text, contains('أ | ب'));
    expect(text, contains('【فائدة】 نص'));
    expect(find.text(' (1) '), findsOneWidget);

    await tester.tap(find.byTooltip('فواصل وعبارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('— فصل —'));
    await tester.pumpAndSettle();
    expect(controller.document.toPlainText(), contains('— فصل —'));

    for (final item in ['معاينة الصفحات', 'إعدادات الصفحة']) {
      await tester.tap(find.byTooltip('المزيد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (item == 'معاينة الصفحات') {
        await tester.tap(find.byType(BackButton));
      } else {
        await tester.tap(find.text('حفظ'));
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(WritingScreen), findsOneWidget);

    // وضع الصفحات: النص الطويل يملأ الصفحة ثم ينتقل لما بعدها
    await tester.tap(find.text('الصفحات المصمَّمة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تصميم جديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حسناً'));
    await tester.pumpAndSettle();
    final long = 'كلمة طويلة للتجربة ' * 200;
    await tester.enterText(find.byType(TextField).first, long);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    final pages = state.itemsOf('pages').single['pages'] as List;
    expect(pages.length, greaterThan(1));
    expect(pages.join(), long);
    expect(tester.takeException(), isNull);

    // كتابة متتابعة عبر حدّ الصفحة قبل انتهاء حركة الانتقال: الترتيب محفوظ
    final editor = find.byType(TextField);
    await tester.showKeyboard(editor.first);
    var typed = long;
    var count = pages.length;
    // نبدأ من صفحة جديدة نظيفة
    await tester.tap(find.byTooltip('صفحة جديدة'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(editor.last);
    for (var i = 0; i < 700 && count < pages.length + 3; i++) {
      final value = tester
          .widgetList<EditableText>(find.byType(EditableText))
          .firstWhere((e) => e.focusNode.hasFocus)
          .controller
          .value;
      final text = value.text;
      final at = value.selection.baseOffset;
      final next = i % 6 == 5 ? ' ' : String.fromCharCode(0x627 + i % 20);
      typed += next;
      tester.testTextInput.updateEditingValue(TextEditingValue(
        text: text.replaceRange(at, at, next),
        selection: TextSelection.collapsed(offset: at + 1),
      ));
      await tester.pump(const Duration(milliseconds: 16));
      count = tester.widget<PageView>(find.byType(PageView))
          .childrenDelegate
          .estimatedChildCount!;
    }
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect((state.itemsOf('pages').single['pages'] as List).join(), typed);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });
}
