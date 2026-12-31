import 'dart:io';

import 'package:al_mulim/app.dart';
import 'package:al_mulim/core/constants/app_constants.dart';
import 'package:al_mulim/screens/writing/document_editor_screen.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends CloudSyncService {
  @override
  Future<bool> initialize() async => false;
}

void main() {
  testWidgets('التنسيق على التحديد وحده، والعودة إلى المستند المفتوح', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('writing_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (_) async => null,
    );
    // عرض واسع حتى تظهر أدوات الشريط كلها دون تمرير
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late AppState state;
    late String id;
    Future<void> launch() async {
      await tester.runAsync(() async {
        state = AppState(cloudSync: _Offline());
        await state.initialize();
      });
      state.setSection(AppSection.writing);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          key: UniqueKey(),
          value: state,
          child: const AlMulimApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> io() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    await launch();
    await tester.runAsync(() async {
      final doc = await state.addDocument(
        title: 'درس',
        ops: [
          {'insert': 'العلم نور\n'}
        ],
      );
      id = doc.id;
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('درس'));
    await tester.pumpAndSettle();

    QuillController controller() =>
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;

    controller().updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
      ChangeSource.local,
    );
    await tester.tap(find.byTooltip('غامق'));
    await tester.tap(find.byTooltip('تكبير الخط'));
    await tester.pump(const Duration(seconds: 1));
    await io();

    final ops = state.findDocument(id)!.ops;
    expect(ops.first, {
      'insert': 'العلم',
      'attributes': {'bold': true, 'size': '18'},
    });
    expect((ops[1] as Map).containsKey('attributes'), isFalse);

    // إغلاق التطبيق والمحرر مفتوح ثم فتحه من جديد
    await tester.pumpWidget(const SizedBox());
    await io();
    await launch();
    await io();
    expect(find.byType(DocumentEditorScreen), findsOneWidget);
    expect(controller().selection.baseOffset, 0);

    // الخروج باليد يلغي إعادة الفتح
    await tester.tap(find.byTooltip('رجوع'));
    await io();
    expect(find.byType(DocumentEditorScreen), findsNothing);
    expect(state.openDocumentId, isNull);
  });
}
