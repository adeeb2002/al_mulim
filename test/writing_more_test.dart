import 'dart:convert';
import 'dart:io';

import 'package:al_mulim/app.dart';
import 'package:al_mulim/core/constants/app_constants.dart';
import 'package:al_mulim/core/utils/docx_parser.dart';
import 'package:al_mulim/features/writing/docx_exporter.dart';
import 'package:al_mulim/features/writing/embeds.dart';
import 'package:al_mulim/features/writing/page_renderer.dart';
import 'package:al_mulim/features/writing/pdf_exporter.dart';
import 'package:al_mulim/features/writing/writing_document.dart';
import 'package:al_mulim/screens/writing/table_editor.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends CloudSyncService {
  @override
  Future<bool> initialize() async => false;
}

final _table = TableData.blank(2, 2);

WritingDocument _document() {
  final now = DateTime(2026, 1, 1);
  return WritingDocument(
    id: 'd',
    title: 'درس',
    createdAt: now,
    updatedAt: now,
    setup: const PageSetup(
      numberHeadings: true,
      headingColors: ['#1B5E4A', '', ''],
      firstLineIndent: 24,
      spacingBefore: 6,
      header: 'رأس الصفحة',
      footer: 'تذييل',
      hideOnFirstPage: true,
    ),
    comments: [
      DocComment(id: 'c', text: 'راجع هذا', quote: 'العلم', createdAt: now),
    ],
    ops: [
      {'insert': 'بَابُ العِلْمِ'},
      {
        'insert': '\n',
        'attributes': {'header': 1}
      },
      {
        'insert': {'bookmark': const Bookmark('bm_1', 'أول الباب').data}
      },
      {'insert': '\nالعلم نور يهدي صاحبه إلى الخير.\n'},
      {
        'insert': 'انتقل إلى أول الباب',
        'attributes': {'link': '${bookmarkLinkPrefix}bm_1'}
      },
      {'insert': ' و'},
      {
        'insert': 'موقع',
        'attributes': {'link': 'https://example.com', 'bold': true}
      },
      {'insert': '\nبند أول'},
      {
        'insert': '\n',
        'attributes': {'list': 'ordered'}
      },
      {
        'insert': {
          'table': TableData([
            [(text: 'المتن', color: '#C8E6C9'), (text: 'الفن', color: null)],
            [(text: 'الآجرومية', color: null), (text: 'النحو', color: null)],
            ..._table.rows,
          ]).data
        }
      },
      {'insert': '\n'},
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ترقيم العناوين وموضع التعليق بعد تحرير النص', () {
    final numbers = HeadingNumbers();
    expect(
      [1, 2, 2, 3, 1, 2].map(numbers.next),
      ['1', '1.1', '1.2', '1.2.1', '2', '2.1'],
    );
    final comment = DocComment(
      id: 'c',
      text: 't',
      quote: 'نور',
      offset: 6,
      createdAt: DateTime(2026),
    );
    expect(comment.locate('مقدمة طويلة. العلم نور'), 'مقدمة طويلة. العلم '.length);
  });

  test('الإعدادات والتعليقات والجدول تبقى بعد الحفظ', () {
    final again = WritingDocument.fromJson(
      jsonDecode(jsonEncode(_document().toJson())) as Map<String, dynamic>,
    );
    expect(again.setup.headingColors.first, '#1B5E4A');
    expect(again.setup.firstLineIndent, 24);
    expect(again.comments.single.text, 'راجع هذا');
    expect(again.plainText, contains('الآجرومية\tالنحو'));
    final ref = ImageRef.parse(const ImageRef('a.png', 50).data);
    expect((ref.name, ref.percent), ('a.png', 50));
  });

  test('تصدير Word وPDF بالجدول والإشارات', () async {
    final dir = Directory.systemTemp.createTempSync('writing_more');
    addTearDown(() => dir.deleteSync(recursive: true));
    final doc = _document();

    final layout = await PageLayout.build(doc, dir);
    expect(layout.pages.first.anchors.single.$1, 'bm_1');
    layout.dispose();

    final docx = await exportDocx(doc, dir);
    final text = DocxParser.parse(Uint8List.fromList(docx));
    expect(text, contains('1  بَابُ العِلْمِ'));
    expect(text, contains('الآجرومية'));
    expect(text, isNot(contains('راجع هذا')));

    final pdf = await exportPdf(doc, dir);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');

    final out = Platform.environment['WRITING_OUT'];
    if (out != null) {
      File('$out/sample.docx').writeAsBytesSync(docx);
      File('$out/sample.pdf').writeAsBytesSync(pdf);
    }
  });

  testWidgets('إدراج جدول من المحرر، ومزامنة الواي فاي تُحفظ', (tester) async {
    final dir = Directory.systemTemp.createTempSync('writing_table');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    for (final (name, value) in [
      ('plugins.flutter.io/path_provider', dir.path as Object?),
      ('dev.fluttercommunity.plus/connectivity_status', null),
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => value,
      );
    }
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late AppState state;
    await tester.runAsync(() async {
      state = AppState(cloudSync: _Offline());
      await state.initialize();
      await state.setDocumentsWifiOnly(true);
      await state.addDocument(title: 'جدول', ops: [
        {'insert': 'نص\n'}
      ]);
    });
    expect(state.documentsWifiOnly, isTrue);
    state.setSection(AppSection.writing);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const AlMulimApp(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> io() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('جدول'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إدراج جدول'));
    await tester.pumpAndSettle();
    expect(find.byType(TableEditorScreen), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(TableEditorScreen),
        matching: find.byType(TextField),
      ).first,
      'خلية',
    );
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await io();

    expect(state.documents.single.plainText, contains('خلية'));
  });
}
