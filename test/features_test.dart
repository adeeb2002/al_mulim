import 'dart:convert';
import 'dart:io';

import 'package:al_mulim/core/utils/date_formatter.dart';
import 'package:al_mulim/core/utils/docx_parser.dart';
import 'package:al_mulim/models/task_model.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends CloudSyncService {
  @override
  Future<bool> initialize() async => false;
}

Uint8List _docx(Map<String, String> parts) {
  const ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"';
  final archive = Archive();
  parts.forEach((name, xml) {
    final bytes = utf8.encode(xml.replaceFirst('NS', ns));
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('al_mulim_features');
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => ['wifi'],
    );
  });

  Future<AppState> start() async {
    final state = AppState(cloudSync: _Offline());
    await state.initialize();
    addTearDown(state.dispose);
    return state;
  }

  test('الوورد: عناوين وتشكيل وحواشٍ وجداول دون النص المحذوف', () {
    final text = DocxParser.parse(_docx({
      'word/styles.xml':
          '<w:styles NS><w:style w:styleId="1"><w:name w:val="heading 1"/></w:style></w:styles>',
      'word/footnotes.xml':
          '<w:footnotes NS><w:footnote w:id="2"><w:p><w:r><w:t>رَوَاهُ البُخَارِيُّ</w:t></w:r></w:p></w:footnote></w:footnotes>',
      'word/document.xml': '<w:document NS><w:body>'
          '<w:p><w:pPr><w:pStyle w:val="1"/></w:pPr><w:r><w:t>كِتَابُ العِلْمِ</w:t></w:r></w:p>'
          '<w:p><w:r><w:t xml:space="preserve">إِنَّمَا </w:t></w:r><w:r><w:t>الأَعْمَالُ</w:t></w:r>'
          '<w:r><w:footnoteReference w:id="2"/></w:r>'
          '<w:del><w:r><w:t>محذوف</w:t></w:r></w:del></w:p>'
          '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>أ</w:t></w:r></w:p></w:tc>'
          '<w:tc><w:p><w:r><w:t>ب</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
          '</w:body></w:document>',
    }));
    expect(
      text,
      '# كِتَابُ العِلْمِ\nإِنَّمَا الأَعْمَالُ (1)\nأ | ب\n\n## الحواشي\n(1) رَوَاهُ البُخَارِيُّ',
    );
    expect(
      () => DocxParser.parse(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<DocxException>()),
    );
  });

  test('المهمة: إنجاز اليوم ثم الإنهاء والاسترجاع', () async {
    final state = await start();
    await state.addTask(
      title: 'ورد',
      priority: TaskPriority.high,
      startDate: DateTime.now(),
    );
    final id = state.tasks.single.id;
    await state.setTaskDoneToday(id, true);
    await state.setTaskDoneToday(id, true);
    expect(state.tasks.single.doneDates, [DateFormatter.dayKey(DateTime.now())]);

    await state.finishTask(id);
    expect(state.tasks, isEmpty);
    expect(state.finishedTasks.single.id, id);
    final saved = await LocalStorageService().loadSnapshot();
    expect(saved.tasks.single.isFinished, isTrue);

    await state.restoreTask(id);
    expect(state.tasks.single.id, id);
    await state.setTaskDoneToday(id, false);
    expect(state.tasks.single.doneDates, isEmpty);
  });

  test('الرياضة القلبية: مرة في اليوم، وتنتقل للإنجازات عند الاكتمال', () async {
    final state = await start();
    await state.addHeartExercise('الأذان', 1);
    final id = state.activeHeartExercises.single.id;
    expect(await state.markHeartToday(id), isTrue);
    expect(state.completedHeartExercises.single.doneDays, 1);
    expect(await state.markHeartToday(id), isFalse);

    await state.unmarkHeartToday(id);
    expect(state.activeHeartExercises.single.doneDays, 0);

    final saved = await LocalStorageService().loadSnapshot();
    final merged = CloudSyncService.mergeSnapshots(
      LocalSnapshot.fromJson({}),
      remoteExercises: saved.heartExercises.map((e) => e.toJson()),
    );
    expect(merged.heartExercises.single.title, 'الأذان');
    expect(
      CloudSyncService.mergeSnapshots(merged, remoteDeletedIds: {id})
          .heartExercises,
      isEmpty,
    );
  });
}
