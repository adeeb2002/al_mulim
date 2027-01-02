import 'package:al_mulim/core/constants/app_constants.dart';
import 'package:al_mulim/core/constants/quran_data.dart';
import 'package:al_mulim/core/utils/arabic_text_utils.dart';
import 'package:al_mulim/core/utils/calculator_engine.dart';
import 'package:al_mulim/core/utils/date_formatter.dart';
import 'package:al_mulim/models/book_model.dart';
import 'package:al_mulim/models/quran_wird_model.dart';
import 'package:al_mulim/models/task_model.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:al_mulim/app.dart';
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
  group('القواعد الأساسية للثوابت والأدوات', () {
    test('اسم التطبيق مطابق تماماً مع التشكيل الكامل', () {
      expect(AppConstants.appName, 'المُلِمُّ لِطَالِبِ العِلْمِ');
    });

    test('أقسام القائمة الجانبية التسعة والخمسة في الشريط السفلي', () {
      expect(AppSection.values.length, 9);
      expect(
        AppSection.bottomNavSections.map((s) => s.navTitle).toList(),
        ['المكتبة', 'متابعة القرآن', 'التكرار', 'المهام', 'الملاحظات'],
      );
    });

    test('الحفاظ الكامل على التشكيل العربي والبحث الذكي', () {
      const sample = 'بِسْمِ اللَّهِ الرَّحْمٰنِ الرَّحِيمِ';
      expect(ArabicTextUtils.preserveTashkeelText(sample), sample);
      expect(ArabicTextUtils.matchesSearch(sample, 'بسم الله'), isTrue);
      final pages = ArabicTextUtils.paginateText(sample, charsPerPage: 200);
      expect(pages.single, sample);
    });

    test('محرك الآلة الحاسبة الآمن يعمل بدقة', () {
      expect(CalculatorEngine.evaluate('(12+8)×3÷2'), 30);
      expect(CalculatorEngine.evaluate('250+50−100'), 200);
      expect(CalculatorEngine.evaluate('10÷0'), isNull);
      expect(CalculatorEngine.formatNumber(30.0), '30');
    });

    test('حساب وتنسيق عدد الأيام', () {
      final now = DateTime(2026, 12, 22);
      expect(DateFormatter.daysSince(DateTime(2026, 12, 17), now: now), 5);
      expect(DateFormatter.formatDaysCount(1), 'يوم واحد');
      expect(DateFormatter.formatDaysCount(2), 'يومان');
      expect(DateFormatter.formatDaysCount(5), '5 أيام');
      expect(DateFormatter.formatDaysCount(15), '15 يوماً');
    });

    test('بيانات سور القرآن الكريم كاملة (114 سورة)', () {
      expect(QuranData.surahs.length, 114);
      expect(QuranData.byNumber(1).name, 'الفَاتِحَة');
      expect(QuranData.byNumber(114).name, 'النَّاس');
    });
  });

  group('منطق الأقسام والتدفق الكامل', () {
    test('متابعة القرآن الكريم في كلا الاتجاهين', () async {
      final state = AppState(
        localStorage: _InMemoryLocalStorage(),
        cloudSync: _OfflineCloudSync(),
      );
      await state.initialize();

      // من الفاتحة إلى الناس
      await state.updateQuranConfig(
        direction: QuranDirection.fromFatihaToNas,
        unit: WirdUnit.pages,
        dailyTarget: 5,
        currentPage: 1,
      );
      await state.completeDailyQuranWird();
      expect(state.quranState.currentPage, 6);

      // من الناس إلى الفاتحة
      await state.updateQuranConfig(
        direction: QuranDirection.fromNasToFatiha,
        currentPage: 604,
      );
      await state.completeDailyQuranWird();
      expect(state.quranState.currentPage, 599);
    });

    test('عداد التكرار يصفر تلقائياً ويحفظ الجلسة عند بلوغ الهدف', () async {
      final state = AppState(
        localStorage: _InMemoryLocalStorage(),
        cloudSync: _OfflineCloudSync(),
      );
      await state.initialize();
      await state.updateMatnText('مَتْنُ الآجُرُّومِيَّةِ');
      await state.updateMatnTarget(3);

      expect(await state.incrementMatnCounter(), isFalse);
      expect(await state.incrementMatnCounter(), isFalse);
      expect(await state.incrementMatnCounter(), isTrue);

      expect(state.counterState.currentCount, 0);
      expect(state.counterState.sessions.length, 1);
      expect(state.counterState.sessions.first.matnText, 'مَتْنُ الآجُرُّومِيَّةِ');
      expect(state.counterState.sessions.first.targetCount, 3);
    });

    test('المهمة المنتهاة تُنقل إلى المنتهى منها', () async {
      final state = AppState(
        localStorage: _InMemoryLocalStorage(),
        cloudSync: _OfflineCloudSync(),
      );
      await state.initialize();

      final start = DateTime.now().subtract(const Duration(days: 4));
      await state.addTask(
        title: 'حفظ الأربعين النووية',
        priority: TaskPriority.high,
        startDate: start,
      );
      expect(state.tasks.length, 1);

      await state.finishTask(state.tasks.first.id);
      expect(state.tasks, isEmpty);
      expect(state.finishedTasks.single.title, 'حفظ الأربعين النووية');
    });

    test('استقلالية المكتبة ومصنفاتي (كُتبي)', () async {
      final state = AppState(
        localStorage: _InMemoryLocalStorage(),
        cloudSync: _OfflineCloudSync(),
      );
      await state.initialize();

      await state.addTextBook(
        title: 'كتاب في المكتبة',
        content: 'نَصٌّ تَجْرِيبِيٌّ بِالتَّشْكِيلِ',
        collection: BookCollection.library,
      );
      await state.addTextBook(
        title: 'مصنَّفي الخاص',
        content: 'مُخْتَصَرٌ بِالتَّشْكِيلِ الكَامِلِ',
        collection: BookCollection.myBooks,
      );

      expect(state.booksIn(BookCollection.library).length, 1);
      expect(state.booksIn(BookCollection.myBooks).length, 1);
    });
  });

  testWidgets('عرض الواجهة الرئيسية مع الاسم والتاريخ الهجري والميلادي والقائمة',
      (tester) async {
    // القائمة الجانبية كسولة: نطيل الشاشة حتى تُبنى الأقسام كلها
    tester.view.physicalSize = const Size(2400, 3000);
    addTearDown(tester.view.reset);
    final state = AppState(
      localStorage: _InMemoryLocalStorage(),
      cloudSync: _OfflineCloudSync(),
    );
    await state.initialize();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const AlMulimApp(),
      ),
    );
    await tester.pumpAndSettle();

    // التحقق من ظهور اسم التطبيق بالتشكيل الكامل
    expect(find.text(AppConstants.appName), findsOneWidget);

    // التحقق من وجود التاريخ الهجري والميلادي
    expect(find.textContaining('هـ'), findsOneWidget);
    expect(find.textContaining('م'), findsWidgets);

    // فتح القائمة الجانبية (☰) والتحقق من التغبيش وظهور جميع الأقسام
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsOneWidget);

    for (final section in AppSection.values) {
      expect(find.text(section.drawerTitle), findsWidgets);
    }
  });
}
