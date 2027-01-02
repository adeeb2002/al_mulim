import 'dart:io';

import 'package:al_mulim/core/constants/quran_data.dart';
import 'package:al_mulim/core/utils/arabic_text_utils.dart';
import 'package:al_mulim/models/book_model.dart';
import 'package:al_mulim/models/note_model.dart';
import 'package:al_mulim/models/quran_wird_model.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Offline extends CloudSyncService {
  @override
  Future<bool> initialize() async => false;
}

/// سحابة وهمية بطيئة: حساب مسجّل، وتعيد اللقطة التي استلمتها
class _SlowCloud extends CloudSyncService {
  @override
  bool get isFirebaseConfigured => true;
  @override
  Future<bool> initialize() async => true;
  @override
  CloudUserProfile? get currentUser => const CloudUserProfile(
        uid: 'u',
        displayName: 'x',
        email: 'x@example.com',
      );
  @override
  Future<SyncResult> syncSnapshot(LocalSnapshot local) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return SyncResult(status: SyncStatus.synced, mergedSnapshot: local);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('al_mulim_test');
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

  Future<AppState> start([CloudSyncService? cloud]) async {
    final state = AppState(cloudSync: cloud ?? _Offline());
    await state.initialize();
    addTearDown(state.dispose);
    return state;
  }

  test('الضغطات المتلاحقة تُحفظ كلها دون أخطاء', () async {
    final state = await start();
    await Future.wait([
      for (var i = 0; i < 25; i++) state.incrementMatnCounter(),
    ]);
    final saved = await LocalStorageService().loadSnapshot();
    expect(saved.counterState.currentCount, 25);
  });

  test('ما يُكتب أثناء المزامنة لا يضيع', () async {
    final state = await start(_SlowCloud());
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final sync = state.syncNow();
    await state.addNote(title: 'أثناء المزامنة', content: 'ن');
    await sync;
    expect(state.notes.single.title, 'أثناء المزامنة');
    expect(state.syncStatus, SyncStatus.pendingUpload);
  });

  test('الحذف من جهاز آخر لا يعود بعد الدمج', () {
    final now = DateTime(2026);
    final note = NoteModel(
      id: 'n1',
      title: 't',
      content: 'c',
      createdAt: now,
      updatedAt: now,
    );
    final local = LocalSnapshot.fromJson({
      'notes': [note.toJson()],
    });
    final merged = CloudSyncService.mergeSnapshots(
      local,
      remoteDeletedIds: {'n1'},
    );
    expect(merged.notes, isEmpty);
  });

  test('الكتاب الأكبر من حد السحابة يُستثنى من الرفع', () {
    final now = DateTime(2026);
    BookModel book(String text) => BookModel(
          id: 'b',
          title: 't',
          author: '',
          type: BookType.text,
          collection: BookCollection.library,
          createdAt: now,
          updatedAt: now,
          textContent: text,
        );
    expect(CloudSyncService.fitsInCloud(book('ب' * 1000)), isTrue);
    expect(CloudSyncService.fitsInCloud(book('ب' * 600000)), isFalse);
  });

  test('جدول الصفحات يوافق بدايات السور', () {
    for (final s in QuranData.surahs) {
      expect(QuranData.pageOfAyah(s.number, 1), s.startPage, reason: s.name);
      expect(QuranData.juzOfAyah(s.number, 1), s.juz, reason: s.name);
    }
  });

  test('ورد الآيات: الصفحة الصحيحة واتجاه الناس إلى الفاتحة', () async {
    final state = await start();
    await state.updateQuranConfig(
      unit: WirdUnit.ayahs,
      dailyTarget: 10,
      currentSurah: 2,
      currentAyah: 200,
    );
    await state.completeDailyQuranWird();
    expect(state.quranState.currentAyah, 210);
    expect(state.quranState.currentPage, 32);

    // من الناس: 6 آيات من الناس ثم آيتان من أول الفلق
    await state.updateQuranConfig(
      direction: QuranDirection.fromNasToFatiha,
      dailyTarget: 8,
      currentSurah: 114,
      currentAyah: 1,
    );
    final message = await state.completeDailyQuranWird();
    expect(message, contains('(1)'));
    expect(state.quranState.currentSurah, 113);
    expect(state.quranState.currentAyah, 3);
  });

  test('موضع الكتاب النصي ثابت مهما تغيّر التقسيم', () {
    final text = List.generate(60, (i) => 'الفَقْرَةُ رَقْمُ $i مِنَ الكِتَابِ.' * 4)
        .join('\n');
    final small = ArabicTextUtils.paginateText(text, charsPerPage: 1100);
    final big = ArabicTextUtils.paginateText(text, charsPerPage: 400);
    final smallStarts = ArabicTextUtils.pageStartOffsets(small);
    final bigStarts = ArabicTextUtils.pageStartOffsets(big);
    final anchor = smallStarts[2];
    final page = ArabicTextUtils.pageForOffset(bigStarts, anchor);
    String bare(String s) => s.replaceAll(RegExp(r'\s+'), '');
    final all = bare(text);
    expect(bigStarts[page - 1], lessThanOrEqualTo(anchor));
    expect(all.substring(bigStarts[page - 1]), startsWith(bare(big[page - 1])));
    expect(bigStarts[page - 1] + bare(big[page - 1]).length, greaterThan(anchor));
  });

  test('مسح سجل الحاسبة لا يُلغيه السجل القديم في السحابة', () {
    final cleared = LocalSnapshot.fromJson({
      'calculatorUpdatedAt': DateTime(2026, 2).toIso8601String(),
    });
    final cloud = {
      'calculatorHistory': ['1+1 = 2'],
      'calculatorUpdatedAt': DateTime(2026, 1).toIso8601String(),
    };
    expect(
      CloudSyncService.mergeSnapshots(cleared, remoteState: cloud)
          .calculatorHistory,
      isEmpty,
    );
    // جهاز جديد لم يُعدّل السجل يأخذ ما في السحابة
    final fresh = LocalSnapshot.fromJson({});
    expect(
      CloudSyncService.mergeSnapshots(fresh, remoteState: cloud)
          .calculatorHistory,
      ['1+1 = 2'],
    );
  });
}
