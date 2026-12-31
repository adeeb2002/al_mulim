import 'dart:io';

import 'package:al_mulim/features/writing/page_renderer.dart';
import 'package:al_mulim/features/writing/pdf_exporter.dart';
import 'package:al_mulim/features/writing/text_search.dart';
import 'package:al_mulim/features/writing/writing_document.dart';
import 'package:al_mulim/features/writing/writing_features.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

WritingDocument _doc(List<dynamic> ops, {PageSetup setup = const PageSetup()}) =>
    WritingDocument(
      id: 'd',
      title: 'تجربة',
      ops: ops,
      setup: setup,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('writing_test');
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppState> start() async {
    final state = AppState();
    await state.initialize();
    return state;
  }

  test('المستند وموضع الاستكمال والميزات تبقى بعد إعادة التشغيل', () async {
    final first = await start();
    final doc = await first.addDocument(title: 'درس');
    await first.saveDocument(doc.id, ops: [
      {
        'insert': 'العِلْمُ',
        'attributes': {'bold': true}
      },
      {'insert': ' نُورٌ\n'},
    ]);
    await first.saveWritingSession(
      openId: doc.id,
      documentId: doc.id,
      position: {'offset': 5, 'scroll': 120.0, 'zoom': 1.3},
    );
    await first.setFeature(WritingFeature.zoom, false);

    final second = await start();
    expect(second.findDocument(doc.id)!.plainText, 'العِلْمُ نُورٌ\n');
    expect(second.openDocumentId, doc.id);
    expect(second.documentPosition(doc.id)['offset'], 5);
    expect(second.hasFeature(WritingFeature.zoom), isFalse);
    expect(second.documentStatus(doc.id), 'محفوظ على الجهاز');
  });

  test('الحفظ دون تغيير لا يقدّم تاريخ التعديل', () async {
    final state = await start();
    final doc = await state.addDocument(title: 'درس');
    await state.saveDocument(doc.id, title: 'درس', ops: [...doc.ops]);
    expect(state.findDocument(doc.id)!.updatedAt, doc.updatedAt);
  });

  test('الدمج: الأحدث يغلب، والحذف يغلب، والمحتوى يصل من صيغة السحابة', () {
    final local = LocalSnapshot.fromJson({
      'documents': [
        _doc(const [
          {'insert': 'قديم\n'}
        ]).toJson(),
      ],
    });
    final remote = {
      ..._doc(const []).toJson(),
      'ops': '[{"insert":"أحدث\\n"}]',
      'updatedAt': DateTime(2027).toIso8601String(),
    };
    final merged =
        CloudSyncService.mergeSnapshots(local, remoteDocuments: [remote]);
    expect(merged.documents.single.plainText, 'أحدث\n');
    final deleted = CloudSyncService.mergeSnapshots(
      local,
      remoteDocuments: [remote],
      remoteDeletedIds: {'d'},
    );
    expect(deleted.documents, isEmpty);
  });

  test('البحث يتجاهل التشكيل ويعيد موضعه في النص الأصلي', () {
    const text = 'طَلَبُ العِلْمِ فريضة، والعلم نور\n';
    final matches = findMatches(text, 'العلم');
    expect(matches.length, 2);
    expect(text.substring(matches.first.$1, matches.first.$2), 'العِلْمِ');
    expect(findMatches(text, 'َ'), isEmpty);
  });

  test('تقسيم الصفحات: الفاصل اليدوي والنص الطويل', () async {
    final manual = await PageLayout.build(
      _doc(const [
        {'insert': 'الأولى\n'},
        {
          'insert': {'pagebreak': 'true'}
        },
        {'insert': '\nالثانية\n'},
      ]),
      dir,
    );
    expect(manual.pages.length, 2);
    manual.dispose();

    final long = await PageLayout.build(
      _doc([
        {'insert': '${List.filled(120, 'سطر من المتن').join('\n')}\n'},
      ]),
      dir,
    );
    expect(long.pages.length, greaterThan(2));
    long.dispose();
  });

  test('تصدير PDF بكل أنواع المحتوى', () async {
    final progress = <int>[];
    final bytes = await exportPdf(
      _doc(
        const [
          {'insert': 'بَابُ العِلْمِ'},
          {
            'insert': '\n',
            'attributes': {'header': 1, 'align': 'center'}
          },
          {
            'insert': 'رابط',
            'attributes': {
              'link': 'https://example.com',
              'color': '#B9382C',
              'background': '#FFF59D',
              'size': '22',
              'font': 'Amiri',
            }
          },
          {
            'insert': '\n',
            'attributes': {'list': 'ordered'}
          },
          {
            'insert': {'divider': 'true'}
          },
          {
            'insert': {'image': 'missing.png'}
          },
          {'insert': '\n'},
        ],
        setup: const PageSetup(size: PageSizeKind.a5, header: 'رأس'),
      ),
      dir,
      onProgress: (done, _) => progress.add(done),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(progress, [1]);
  });
}
