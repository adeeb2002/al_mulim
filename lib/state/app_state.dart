import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/quran_data.dart';
import '../core/utils/arabic_text_utils.dart';
import '../core/utils/date_formatter.dart';
import '../models/book_model.dart';
import '../models/heart_exercise_model.dart';
import '../models/matn_session_model.dart';
import '../models/note_model.dart';
import '../models/quran_wird_model.dart';
import '../models/reader_settings_model.dart';
import '../models/task_model.dart';
import '../services/cloud_sync_service.dart';
import '../services/local_storage_service.dart';
import '../services/pdf_cloud_store.dart';
import '../services/pdf_cover.dart';

part 'pdf_sync.dart';

/// مدير الحالة المركزي للتطبيق مع حفظ محلي فوري ومزامنة سحابية تلقائية
class AppState extends ChangeNotifier with PdfSync {
  AppState({
    LocalStorageService? localStorage,
    CloudSyncService? cloudSync,
    PdfCloudStore? pdfStore,
    Future<List<ConnectivityResult>> Function()? connectivityCheck,
  })  : _localStorage = localStorage ?? LocalStorageService(),
        _cloudSync = cloudSync ?? CloudSyncService(),
        _pdfStore = pdfStore ?? PdfCloudStore(),
        _connectivityCheck =
            connectivityCheck ?? (() => Connectivity().checkConnectivity());

  final PdfCloudStore _pdfStore;
  final Future<List<ConnectivityResult>> Function() _connectivityCheck;

  final LocalStorageService _localStorage;
  final CloudSyncService _cloudSync;
  final Uuid _uuid = const Uuid();

  bool _initialized = false;
  bool get initialized => _initialized;

  AppSection _currentSection = AppSection.library;
  AppSection get currentSection => _currentSection;

  // بيانات الكتب (المكتبة + مصنفاتي)
  List<BookModel> _books = [];
  List<BookModel> get allBooks => List.unmodifiable(_books);

  /// بترتيب المستخدم اليدوي؛ وما لم يُرتَّب بعدُ (الجديد) في أوله
  List<BookModel> booksIn(BookCollection collection) {
    final ids = findItem('order_${collection.name}')?['ids'] as List?;
    final rank = {
      for (var i = 0; i < (ids?.length ?? 0); i++) ids![i]: i,
    };
    return _books.where((b) => b.collection == collection).toList()
      ..sort((a, b) {
        final byRank = (rank[a.id] ?? -1).compareTo(rank[b.id] ?? -1);
        // لا يُرتَّب بآخر تعديل حتى لا تتبدّل الأماكن بمجرد القراءة
        return byRank != 0 ? byRank : b.createdAt.compareTo(a.createdAt);
      });
  }

  Future<void> reorderBooks(BookCollection collection, List<String> ids) =>
      saveItem('order', {'id': 'order_${collection.name}', 'ids': ids});

  BookModel? findBook(String id) {
    for (final b in _books) {
      if (b.id == id) return b;
    }
    return null;
  }

  // إعدادات القارئ (Moon+ Reader style)
  ReaderSettingsModel _readerSettings = const ReaderSettingsModel();
  ReaderSettingsModel get readerSettings => _readerSettings;

  // متابعة القرآن الكريم
  QuranTrackerState _quranState = QuranTrackerState(updatedAt: DateTime.now());
  QuranTrackerState get quranState => _quranState;

  // عداد تكرار المتون
  MatnCounterState _counterState = MatnCounterState(updatedAt: DateTime.now());
  MatnCounterState get counterState => _counterState;

  // مهام طالب العلم
  List<TaskModel> _tasks = [];
  List<TaskModel> get finishedTasks =>
      _tasks.where((t) => t.isFinished).toList()
        ..sort((a, b) => b.finishedAt!.compareTo(a.finishedAt!));

  /// المهام الجارية
  List<TaskModel> get tasks {
    final copy = _tasks.where((t) => !t.isFinished).toList();
    copy.sort((a, b) {
      final pCmp = a.priority.index.compareTo(b.priority.index);
      if (pCmp != 0) return pCmp;
      return a.startDate.compareTo(b.startDate);
    });
    return copy;
  }

  // الملاحظات (Google Keep style)
  List<NoteModel> _notes = [];
  List<NoteModel> get notes {
    final copy = [..._notes];
    copy.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return copy;
  }

  // سجل الآلة الحاسبة
  List<String> _calculatorHistory = [];
  DateTime? _calculatorUpdatedAt;
  List<String> get calculatorHistory => List.unmodifiable(_calculatorHistory);

  // المعرفات المحذوفة بانتظار المزامنة
  List<String> _deletedIds = [];

  // الرياضات القلبية
  List<HeartExerciseModel> _heart = [];
  List<HeartExerciseModel> get activeHeartExercises =>
      _heart.where((e) => !e.isCompleted).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  List<HeartExerciseModel> get completedHeartExercises =>
      _heart.where((e) => e.isCompleted).toList()
        ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  // الأنواع الأبسط (انظر LocalSnapshot.items)
  List<Map<String, dynamic>> _items = [];

  /// سجلات نوع معين، الأحدث إنشاءً أولاً
  List<Map<String, dynamic>> itemsOf(String kind) =>
      _items.where((i) => i['kind'] == kind).toList()
        ..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));

  Map<String, dynamic>? findItem(String? id) {
    for (final i in _items) {
      if (i['id'] == id) return i;
    }
    return null;
  }

  /// إضافة سجل أو تحديثه (الحقول غير المذكورة تبقى). يُرجع معرّفه.
  Future<String> saveItem(String kind, Map<String, dynamic> data) async {
    final now = DateTime.now().toIso8601String();
    final id = data['id'] as String? ?? _uuid.v4();
    final index = _items.indexWhere((i) => i['id'] == id);
    final item = <String, dynamic>{
      'createdAt': now,
      if (index >= 0) ..._items[index],
      ...data,
      'id': id,
      'kind': kind,
      'updatedAt': now,
    };
    if (index >= 0) {
      _items[index] = item;
    } else {
      _items.add(item);
    }
    await _persistAndScheduleSync();
    return id;
  }

  Future<void> deleteItem(String id) async {
    _items.removeWhere((i) => i['id'] == id);
    _deletedIds.add(id);
    await _persistAndScheduleSync();
  }

  /// آخر حالة محفوظة لقسم «الكتابة» لاستكمال العمل من نفس النقطة
  Map<String, dynamic> get writingSession =>
      findItem('writing_session') ?? const {};

  Future<void> saveWritingSession(Map<String, dynamic> patch) async {
    final current = writingSession;
    await saveItem('writing_session', {
      ...current,
      ...patch,
      'id': 'writing_session',
    });
  }

  /// وصف واضح لحالة الحفظ/المزامنة للعرض في الواجهة
  String get syncStatusLabel => switch (_syncStatus) {
        SyncStatus.synced => 'تم الحفظ سحابياً',
        SyncStatus.syncing => 'جارٍ المزامنة…',
        SyncStatus.pendingUpload => 'بانتظار المزامنة',
        SyncStatus.notSignedIn => 'محفوظ على الجهاز',
        SyncStatus.offlineLocal => 'محفوظ على الجهاز',
        SyncStatus.error => 'تعذّرت المزامنة — محفوظ محلياً',
      };

  // حالة الحساب والمزامنة
  CloudUserProfile? _user;
  CloudUserProfile? get user => _user;

  bool _generalWifiOnly = false;
  bool get generalWifiOnly => _generalWifiOnly;

  Future<void> setGeneralWifiOnly(bool value) async {
    _generalWifiOnly = value;
    await _localStorage.saveGeneralWifiOnly(value);
    notifyListeners();
    if (!value && _localStorage.hasPendingSync) {
      unawaited(syncNow());
    }
  }

  SyncStatus _syncStatus = SyncStatus.offlineLocal;
  SyncStatus get syncStatus => _syncStatus;

  String? _syncMessage;
  String? get syncMessage => _syncMessage;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  bool get isFirebaseConfigured => _cloudSync.isFirebaseConfigured;

  Timer? _syncDebounce;
  bool _syncInFlight = false;

  /// يزداد مع كل تعديل محلي، لاكتشاف التعديلات التي تحدث أثناء المزامنة
  int _revision = 0;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  Future<void> initialize() async {
    if (_initialized) return;
    await _localStorage.init();
    final snapshot = await _localStorage.loadSnapshot();
    _books = snapshot.books;
    _quranState = snapshot.quranState;
    _counterState = snapshot.counterState;
    _tasks = snapshot.tasks;
    _notes = snapshot.notes;
    _calculatorHistory = snapshot.calculatorHistory;
    _calculatorUpdatedAt = snapshot.calculatorUpdatedAt;
    _heart = [...snapshot.heartExercises];
    _items = [...snapshot.items];
    _deletedIds = List<String>.from(snapshot.deletedIds);
    _readerSettings = await _localStorage.loadReaderSettings();
    _lastSyncedAt = _localStorage.lastSyncedAt;
    _autoUpload = _localStorage.pdfAutoUpload;
    _wifiOnly = _localStorage.pdfWifiOnly;
    _generalWifiOnly = _localStorage.generalWifiOnly;

    // تهيئة Firebase بأمان مع بقاء التطبيق يعمل بالكامل دون اتصال
    final hasFirebase = await _cloudSync.initialize();
    _user = _cloudSync.currentUser;
    if (!hasFirebase) {
      _syncStatus = SyncStatus.offlineLocal;
      _syncMessage = 'محفوظ على الجهاز';
    } else if (_user == null) {
      _syncStatus = SyncStatus.notSignedIn;
      _syncMessage = 'جاهز لتسجيل الدخول عبر جوجل';
    } else {
      _syncStatus = _localStorage.hasPendingSync
          ? SyncStatus.pendingUpload
          : SyncStatus.synced;
      unawaited(syncNow());
    }

    // مراقبة الاتصال لمزامنة التعديلات المحلية تلقائياً فور عودة الإنترنت
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online &&
          _cloudSync.isFirebaseConfigured &&
          _user != null &&
          _localStorage.hasPendingSync) {
        unawaited(syncNow());
      }
      if (online) {
        _errors.clear();
        unawaited(_runPdfSync());
      }
    });

    _initialized = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _syncDebounce?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }

  void setSection(AppSection section) {
    if (_currentSection == section) return;
    _currentSection = section;
    notifyListeners();
  }

  // ============== الحفظ المحلي والمزامنة السحابية ==============

  LocalSnapshot _buildSnapshot() => LocalSnapshot(
        books: _books,
        quranState: _quranState,
        counterState: _counterState,
        tasks: _tasks,
        notes: _notes,
        calculatorHistory: _calculatorHistory,
        calculatorUpdatedAt: _calculatorUpdatedAt,
        heartExercises: _heart,
        items: _items,
        deletedIds: _deletedIds,
      );

  void _scheduleSync() {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 2), () {
      unawaited(syncNow());
    });
  }

  Future<void> _persistAndScheduleSync() async {
    _revision++;
    await _localStorage.saveSnapshot(_buildSnapshot());
    await _localStorage.setHasPendingSync(true);

    if (_cloudSync.isFirebaseConfigured && _user != null) {
      _syncStatus = SyncStatus.pendingUpload;
      _scheduleSync();
    } else if (!_cloudSync.isFirebaseConfigured) {
      _syncStatus = SyncStatus.offlineLocal;
    }
    notifyListeners();
  }

  Future<void> syncNow() async {
    if (!_cloudSync.isFirebaseConfigured) {
      _syncStatus = SyncStatus.offlineLocal;
      _syncMessage = 'محفوظ على الجهاز';
      notifyListeners();
      return;
    }
    if (_user == null) {
      _syncStatus = SyncStatus.notSignedIn;
      _syncMessage = 'سجّل الدخول عبر جوجل لبدء المزامنة السحابية.';
      notifyListeners();
      return;
    }

    // مزامنة واحدة في كل مرة؛ التعديلات اللاحقة تُعاد جدولتها بعد انتهائها
    if (_syncInFlight) return;
    _syncInFlight = true;
    final revision = _revision;
    _syncStatus = SyncStatus.syncing;
    notifyListeners();

    // إيقاف الرفع السحابي بهدوء عند انقطاع الشبكة مع استمرار الحفظ المحلي
    try {
      final networks = await _connectivityCheck();
      if (networks.isNotEmpty &&
          networks.every((n) => n == ConnectivityResult.none)) {
        _syncInFlight = false;
        _syncStatus = _localStorage.hasPendingSync
            ? SyncStatus.pendingUpload
            : SyncStatus.offlineLocal;
        _syncMessage = _localStorage.hasPendingSync
            ? 'محفوظ على الجهاز — بانتظار المزامنة'
            : 'محفوظ على الجهاز';
        notifyListeners();
        return;
      }
      if (_generalWifiOnly &&
          !networks.contains(ConnectivityResult.wifi) &&
          !networks.contains(ConnectivityResult.ethernet)) {
        _syncInFlight = false;
        _syncStatus = _localStorage.hasPendingSync
            ? SyncStatus.pendingUpload
            : SyncStatus.offlineLocal;
        _syncMessage = 'محفوظ على الجهاز — بانتظار شبكة Wi-Fi';
        notifyListeners();
        return;
      }
    } catch (_) {
      // في بيئة الاختبارات أو عند تعذر قراءة حالة الشبكة نتابع المزامنة كالمعتاد
    }

    // نسخة مستقلة حتى لا تتغير القوائم أثناء الرفع
    final snapshot = LocalSnapshot.fromJson(_buildSnapshot().toJson());
    final SyncResult result;
    try {
      result = await _cloudSync.syncSnapshot(snapshot);
    } finally {
      _syncInFlight = false;
    }
    if (_user == null) return; // سُجّل الخروج أثناء المزامنة

    if (_revision != revision) {
      // لا نطبّق نتيجة قديمة فوق تعديلات أحدث؛ نعيد المزامنة
      _syncStatus = SyncStatus.pendingUpload;
      _scheduleSync();
      notifyListeners();
      return;
    }

    _syncStatus = result.status;
    _syncMessage = result.message;

    final merged = result.mergedSnapshot;
    if (merged != null) {
      final keptIds = merged.books.map((b) => b.id).toSet();
      final removedElsewhere =
          _books.where((b) => !keptIds.contains(b.id)).toList();
      _books = [...merged.books];
      _quranState = merged.quranState;
      _counterState = merged.counterState;
      _tasks = [...merged.tasks];
      _notes = [...merged.notes];
      _calculatorHistory = [...merged.calculatorHistory];
      _calculatorUpdatedAt = merged.calculatorUpdatedAt;
      _heart = [...merged.heartExercises];
      _items = [...merged.items];
      _deletedIds = [];
      _lastSyncedAt = DateTime.now();
      await _localStorage.saveSnapshot(_buildSnapshot());
      if (_revision == revision) {
        await _localStorage.setHasPendingSync(false);
      }
      await _localStorage.setLastSyncedAt(_lastSyncedAt!);
      for (final book in removedElsewhere) {
        await _localStorage.deletePdfFile(book.pdfPath);
      }
      unawaited(_runPdfSync());
    }
    notifyListeners();
  }

  Future<String?> signInWithGoogle() async {
    if (_cloudSync.isFirebaseConfigured) {
      final networks = await _connectivityCheck();
      if (networks.every((n) => n == ConnectivityResult.none)) {
        return 'لا يوجد اتصال بالإنترنت. اتصل ثم أعد المحاولة.';
      }
    }
    final res = await _cloudSync.signInWithGoogle();
    if (res.user != null) {
      _user = res.user;
      notifyListeners();
      await syncNow();
    }
    return res.error;
  }

  Future<void> signOut() async {
    await _cloudSync.signOut();
    _user = null;
    _syncStatus = _cloudSync.isFirebaseConfigured
        ? SyncStatus.notSignedIn
        : SyncStatus.offlineLocal;
    _syncMessage = null;
    notifyListeners();
  }

  // ============== إعدادات القراءة (Moon+ Reader) ==============

  Future<void> updateReaderSettings(ReaderSettingsModel settings) async {
    _readerSettings = settings;
    notifyListeners();
    await _localStorage.saveReaderSettings(settings);
  }

  // ============== المكتبة ومصنفاتي (كُتبي) ==============

  Future<BookModel> addPdfBook({
    required String sourcePath,
    required String title,
    required BookCollection collection,
    String author = '',
    String category = 'عام',
    int? coverColorValue,
  }) async {
    final id = _uuid.v4();
    final savedPath = await _localStorage.copyPdfToAppStorage(sourcePath, id);
    final now = DateTime.now();
    final color = coverColorValue ??
        AppConstants
            .bookCoverPalette[_books.length % AppConstants.bookCoverPalette.length]
            .toARGB32();
    final book = BookModel(
      id: id,
      title: title.trim().isEmpty ? 'كتاب PDF' : title.trim(),
      author: author.trim(),
      category: category.trim().isEmpty ? 'عام' : category.trim(),
      type: BookType.pdf,
      collection: collection,
      pdfPath: savedPath,
      coverColorValue: color,
      createdAt: now,
      updatedAt: now,
    );
    _books = [book, ..._books];
    await _persistAndScheduleSync();
    return book;
  }

  Future<BookModel> addTextBook({
    required String title,
    required String content,
    required BookCollection collection,
    String author = '',
    String category = 'متون وفوائد',
    int? coverColorValue,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final preserved = ArabicTextUtils.preserveTashkeelText(content);
    final pagesCount = ArabicTextUtils.paginateText(preserved).length;
    final color = coverColorValue ??
        AppConstants
            .bookCoverPalette[(_books.length + 2) % AppConstants.bookCoverPalette.length]
            .toARGB32();
    final book = BookModel(
      id: id,
      title: title.trim().isEmpty ? 'كتاب نصي جديد' : title.trim(),
      author: author.trim(),
      category: category.trim().isEmpty ? 'عام' : category.trim(),
      type: BookType.text,
      collection: collection,
      textContent: preserved,
      totalPages: pagesCount,
      coverColorValue: color,
      createdAt: now,
      updatedAt: now,
    );
    _books = [book, ..._books];
    await _persistAndScheduleSync();
    return book;
  }

  Future<void> updateTextBook({
    required String id,
    required String title,
    required String content,
    String? author,
    String? category,
    int? coverColorValue,
  }) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final preserved = ArabicTextUtils.preserveTashkeelText(content);
    final pagesCount = ArabicTextUtils.paginateText(preserved).length;
    final current = _books[index];
    _books[index] = current.copyWith(
      title: title.trim().isEmpty ? current.title : title.trim(),
      author: author?.trim() ?? current.author,
      category: category?.trim() ?? current.category,
      textContent: preserved,
      totalPages: pagesCount,
      lastPage: current.lastPage.clamp(1, pagesCount),
      coverColorValue: coverColorValue ?? current.coverColorValue,
      updatedAt: DateTime.now(),
      cloudSynced: false,
    );
    await _persistAndScheduleSync();
  }

  Future<void> updateBookMetadata({
    required String id,
    String? title,
    String? author,
    String? category,
    int? coverColorValue,
  }) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final current = _books[index];
    _books[index] = current.copyWith(
      title: title ?? current.title,
      author: author ?? current.author,
      category: category ?? current.category,
      coverColorValue: coverColorValue ?? current.coverColorValue,
      updatedAt: DateTime.now(),
      cloudSynced: false,
    );
    await _persistAndScheduleSync();
  }

  /// ينسخ صورة الغلاف إلى مجلد التطبيق ويربطها بالكتاب (على هذا الجهاز)
  Future<void> setBookCover(String id, String sourcePath) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final old = _books[index].coverPath;
    // اسم جديد في كل مرة حتى لا تعرض الذاكرة المؤقتة الصورة القديمة
    final path = await _localStorage.copyPdfToAppStorage(
      sourcePath,
      '${id}_cover_${DateTime.now().millisecondsSinceEpoch}',
    );
    _books[index] = _books[index].copyWith(coverPath: path);
    await _persistAndScheduleSync();
    await _localStorage.deletePdfFile(old);
  }

  /// ينسخ ملفاً من اختيار المستخدم إلى مجلد التطبيق ويُرجع مساره
  Future<String> keepFile(String source, String name) =>
      _localStorage.copyPdfToAppStorage(source, name);

  Future<void> removeFile(String? path) => _localStorage.deletePdfFile(path);

  /// غلاف PDF الافتراضي: صورة صفحته الأولى. لا يُعدّ تعديلاً على الكتاب.
  Future<void> generatePdfCover(String id) async {
    final book = findBook(id);
    final path = book?.pdfPath;
    if (book == null || path == null || book.coverPath != null) return;
    final cover = await renderPdfCover(path);
    if (cover == null) return;
    final saved = await _localStorage.copyPdfToAppStorage(cover, '${id}_cover_auto');
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1 || _books[index].coverPath != null) return;
    _books[index] = _books[index].copyWith(coverPath: saved);
    await _persistAndScheduleSync();
  }

  Future<void> updateBookProgress({
    required String id,
    required int lastPage,
    int? totalPages,
    int? readOffset,
  }) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final current = _books[index];
    final effectiveTotal = totalPages ?? current.totalPages;
    final safePage = lastPage.clamp(1, effectiveTotal < 1 ? 1 : effectiveTotal);
    if (current.lastPage == safePage &&
        current.totalPages == effectiveTotal &&
        (readOffset == null || current.readOffset == readOffset)) {
      return;
    }
    _books[index] = current.copyWith(
      lastPage: safePage,
      totalPages: effectiveTotal < 1 ? 1 : effectiveTotal,
      readOffset: readOffset,
      updatedAt: DateTime.now(),
      cloudSynced: false,
    );
    await _persistAndScheduleSync();
  }

  Future<void> toggleBookFavorite(String id) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final current = _books[index];
    _books[index] = current.copyWith(
      isFavorite: !current.isFavorite,
      updatedAt: DateTime.now(),
      cloudSynced: false,
    );
    await _persistAndScheduleSync();
  }

  Future<void> toggleBookFinished(String id) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final current = _books[index];
    _books[index] = current.copyWith(
      isFinished: !current.isFinished,
      updatedAt: DateTime.now(),
      cloudSynced: false,
    );
    await _persistAndScheduleSync();
  }

  Future<void> deleteBook(String id) async {
    final index = _books.indexWhere((b) => b.id == id);
    if (index == -1) return;
    final removed = _books.removeAt(index);
    _deletedIds.add(id);
    await _persistAndScheduleSync();
    await _localStorage.deletePdfFile(removed.coverPath);
    if (removed.type == BookType.pdf) {
      await _localStorage.deletePdfFile(removed.pdfPath);
      final path = removed.cloudPath ??
          (_user == null ? null : PdfCloudStore.pathFor(_user!.uid, id));
      if (path != null) unawaited(_queueCloudDelete(path));
    }
  }

  // ============== متابعة القرآن الكريم ==============

  Future<void> updateQuranConfig({
    QuranDirection? direction,
    WirdUnit? unit,
    int? dailyTarget,
    String? customWirdNote,
    int? currentPage,
    int? currentSurah,
    int? currentAyah,
    int? currentJuz,
  }) async {
    int nextPage = currentPage ?? _quranState.currentPage;
    int nextSurah = currentSurah ?? _quranState.currentSurah;
    int nextAyah = currentAyah ?? _quranState.currentAyah;
    int nextJuz = currentJuz ?? _quranState.currentJuz;

    if (currentSurah != null || currentAyah != null) {
      final surah = QuranData.byNumber(nextSurah);
      nextSurah = surah.number;
      nextAyah = (currentAyah ?? 1).clamp(1, surah.ayahCount);
      nextPage = QuranData.pageOfAyah(nextSurah, nextAyah);
      nextJuz = QuranData.juzOfAyah(nextSurah, nextAyah);
    } else if (currentPage != null) {
      nextPage = currentPage.clamp(1, QuranData.totalPages);
      final first = QuranData.firstAyahOfPage(nextPage);
      nextSurah = first.surah.number;
      nextAyah = first.ayah;
      nextJuz = QuranData.juzForPage(nextPage);
    } else if (currentJuz != null) {
      final first = QuranData.firstAyahOfJuz(nextJuz);
      nextSurah = first.surah.number;
      nextAyah = first.ayah;
      nextPage = QuranData.pageForJuz(nextJuz);
    }

    _quranState = _quranState.copyWith(
      direction: direction ?? _quranState.direction,
      unit: unit ?? _quranState.unit,
      dailyTarget: dailyTarget ?? _quranState.dailyTarget,
      customWirdNote: customWirdNote ?? _quranState.customWirdNote,
      currentPage: nextPage,
      currentSurah: nextSurah,
      currentAyah: nextAyah,
      currentJuz: nextJuz,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  /// تسجيل إتمام الورد اليومي والانتقال تلقائياً بحسب الاتجاه (الفاتحة→الناس أو الناس→الفاتحة)
  Future<String> completeDailyQuranWird({int? customAmount}) async {
    final amount = (customAmount ?? _quranState.dailyTarget).clamp(1, 604);
    final dir = _quranState.direction;
    final forward = dir == QuranDirection.fromFatihaToNas;
    int nextPage = _quranState.currentPage;
    int nextSurah = _quranState.currentSurah;
    int nextAyah = _quranState.currentAyah;
    int nextJuz = _quranState.currentJuz;
    int khatmahs = _quranState.completedKhatmahs;
    String summary;
    bool finishedKhatmah = false;

    switch (_quranState.unit) {
      case WirdUnit.pages:
        final start = _quranState.currentPage;
        final rawEnd = forward ? start + amount - 1 : start - amount + 1;
        final clampedEnd = rawEnd.clamp(1, QuranData.totalPages);
        summary = 'صفحة $start إلى $clampedEnd ($amount ${_quranState.unit.pluralLabel})';
        if (forward) {
          if (clampedEnd >= QuranData.totalPages) {
            finishedKhatmah = true;
            nextPage = 1;
            nextSurah = 1;
            nextAyah = 1;
            nextJuz = 1;
          } else {
            nextPage = clampedEnd + 1;
            final first = QuranData.firstAyahOfPage(nextPage);
            nextSurah = first.surah.number;
            nextAyah = first.ayah;
            nextJuz = QuranData.juzForPage(nextPage);
          }
        } else {
          if (clampedEnd <= 1) {
            finishedKhatmah = true;
            nextPage = QuranData.totalPages;
            nextSurah = 114;
            nextAyah = 1;
            nextJuz = 30;
          } else {
            nextPage = clampedEnd - 1;
            final first = QuranData.firstAyahOfPage(nextPage);
            nextSurah = first.surah.number;
            nextAyah = first.ayah;
            nextJuz = QuranData.juzForPage(nextPage);
          }
        }
      case WirdUnit.surahs:
        final start = QuranData.byNumber(_quranState.currentSurah);
        final rawEnd = forward
            ? _quranState.currentSurah + amount - 1
            : _quranState.currentSurah - amount + 1;
        final clampedEnd = rawEnd.clamp(1, 114);
        final end = QuranData.byNumber(clampedEnd);
        summary = 'من سورة ${start.name} إلى ${end.name}';
        if (forward) {
          if (clampedEnd >= 114) {
            finishedKhatmah = true;
            nextSurah = 1;
          } else {
            nextSurah = clampedEnd + 1;
          }
        } else {
          if (clampedEnd <= 1) {
            finishedKhatmah = true;
            nextSurah = 114;
          } else {
            nextSurah = clampedEnd - 1;
          }
        }
        final target = QuranData.byNumber(nextSurah);
        nextPage = target.startPage;
        nextAyah = 1;
        nextJuz = target.juz;
      case WirdUnit.juz:
        final start = _quranState.currentJuz;
        final rawEnd = forward ? start + amount - 1 : start - amount + 1;
        final clampedEnd = rawEnd.clamp(1, 30);
        summary = 'الجزء $start إلى الجزء $clampedEnd';
        if (forward) {
          if (clampedEnd >= 30) {
            finishedKhatmah = true;
            nextJuz = 1;
          } else {
            nextJuz = clampedEnd + 1;
          }
        } else {
          if (clampedEnd <= 1) {
            finishedKhatmah = true;
            nextJuz = 30;
          } else {
            nextJuz = clampedEnd - 1;
          }
        }
        nextPage = QuranData.pageForJuz(nextJuz);
        final juzStart = QuranData.firstAyahOfJuz(nextJuz);
        nextSurah = juzStart.surah.number;
        nextAyah = juzStart.ayah;
      case WirdUnit.ayahs:
        final reverse = !forward;
        final startIndex = QuranData.readingIndex(
          _quranState.currentSurah,
          _quranState.currentAyah,
          reverse: reverse,
        );
        final endIndex =
            (startIndex + amount - 1).clamp(1, QuranData.totalAyahs);
        final startPos = QuranData.fromReadingIndex(startIndex, reverse: reverse);
        final endPos = QuranData.fromReadingIndex(endIndex, reverse: reverse);
        summary =
            'من ${startPos.surah.name} (${startPos.ayah}) إلى ${endPos.surah.name} (${endPos.ayah})';
        finishedKhatmah = endIndex >= QuranData.totalAyahs;
        final next = QuranData.fromReadingIndex(
          finishedKhatmah ? 1 : endIndex + 1,
          reverse: reverse,
        );
        nextSurah = next.surah.number;
        nextAyah = next.ayah;
        nextPage = QuranData.pageOfAyah(nextSurah, nextAyah);
        nextJuz = QuranData.juzOfAyah(nextSurah, nextAyah);
    }

    if (finishedKhatmah) khatmahs++;

    final entry = QuranWirdLogEntry(
      id: _uuid.v4(),
      summary: finishedKhatmah ? '$summary — إتمام خَتْمَة مباركة!' : summary,
      amount: amount,
      unit: _quranState.unit,
      direction: dir,
      completedAt: DateTime.now(),
    );

    _quranState = _quranState.copyWith(
      currentPage: nextPage,
      currentSurah: nextSurah,
      currentAyah: nextAyah,
      currentJuz: nextJuz,
      completedKhatmahs: khatmahs,
      logs: [entry, ..._quranState.logs].take(80).toList(),
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
    return finishedKhatmah
        ? 'مبارك! أتممت الختمة وسُجِّل وردك اليومي.'
        : 'تم تسجيل الورد: $summary';
  }

  Future<void> clearQuranLogs() async {
    _quranState = _quranState.copyWith(
      logs: const [],
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  // ============== عداد تكرار المتون ==============

  Future<void> updateMatnText(String text) async {
    _counterState = _counterState.copyWith(
      matnText: ArabicTextUtils.preserveTashkeelText(text),
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  Future<void> updateMatnTarget(int target) async {
    final safe = target.clamp(1, 100000);
    _counterState = _counterState.copyWith(
      targetCount: safe,
      currentCount: _counterState.currentCount >= safe ? 0 : _counterState.currentCount,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  Future<void> toggleMatnHaptics() async {
    _counterState = _counterState.copyWith(
      hapticsEnabled: !_counterState.hapticsEnabled,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  /// زيادة العداد خطوة واحدة. تُرجع true عند إتمام الهدف (مع التصفير التلقائي وحفظ الجلسة).
  Future<bool> incrementMatnCounter() async {
    final next = _counterState.currentCount + 1;
    if (next >= _counterState.targetCount) {
      final session = MatnSessionModel(
        id: _uuid.v4(),
        matnText: _counterState.matnText.trim().isEmpty
            ? 'متن علمي'
            : _counterState.matnText.trim(),
        targetCount: _counterState.targetCount,
        completedAt: DateTime.now(),
      );
      // تصفير تلقائي فور الوصول للهدف وحفظ الجلسة في السجل
      _counterState = _counterState.copyWith(
        currentCount: 0,
        sessions: [session, ..._counterState.sessions].take(120).toList(),
        updatedAt: DateTime.now(),
      );
      await _persistAndScheduleSync();
      return true;
    }

    _counterState = _counterState.copyWith(
      currentCount: next,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
    return false;
  }

  Future<void> resetMatnCounter() async {
    _counterState = _counterState.copyWith(
      currentCount: 0,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  Future<void> deleteMatnSession(String id) async {
    _counterState = _counterState.copyWith(
      sessions: _counterState.sessions.where((s) => s.id != id).toList(),
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  Future<void> clearMatnSessions() async {
    _counterState = _counterState.copyWith(
      sessions: const [],
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  // ============== مهام طالب العلم ==============

  Future<void> addTask({
    required String title,
    required TaskPriority priority,
    required DateTime startDate,
    String details = '',
  }) async {
    final now = DateTime.now();
    final task = TaskModel(
      id: _uuid.v4(),
      title: title.trim(),
      details: details.trim(),
      priority: priority,
      startDate: DateTime(startDate.year, startDate.month, startDate.day),
      createdAt: now,
      updatedAt: now,
    );
    _tasks = [task, ..._tasks];
    await _persistAndScheduleSync();
  }

  Future<void> _updateTask(String id, TaskModel Function(TaskModel) change) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    _tasks[index] = change(_tasks[index]).copyWith(updatedAt: DateTime.now());
    await _persistAndScheduleSync();
  }

  /// مربع الإنجاز: يسجّل إتمام المهمة لليوم أو يلغيه
  Future<void> setTaskDoneToday(String id, bool done) {
    final today = DateFormatter.dayKey(DateTime.now());
    return _updateTask(id, (task) {
      final dates = task.doneDates.where((d) => d != today).toList();
      if (done) dates.add(today);
      return task.copyWith(doneDates: dates);
    });
  }

  /// نقل المهمة إلى «المنتهى منها»
  Future<void> finishTask(String id) =>
      _updateTask(id, (t) => t.copyWith(finishedAt: DateTime.now()));

  Future<void> restoreTask(String id) =>
      _updateTask(id, (t) => t.copyWith(clearFinished: true));

  /// حذف نهائي
  Future<void> deleteTask(String id) async {
    _tasks.removeWhere((t) => t.id == id);
    _deletedIds.add(id);
    await _persistAndScheduleSync();
  }

  // ============== الرياضات القلبية ==============

  Future<void> addHeartExercise(
    String title,
    int targetDays, {
    int startDays = 0,
  }) async {
    final now = DateTime.now();
    final target = targetDays.clamp(1, 9999);
    _heart = [
      HeartExerciseModel(
        id: _uuid.v4(),
        title: title.trim(),
        targetDays: target,
        startDays: startDays.clamp(0, target - 1),
        createdAt: now,
        updatedAt: now,
      ),
      ..._heart,
    ];
    await _persistAndScheduleSync();
  }

  /// يسجّل إنجاز اليوم مرة واحدة. يُرجع true إن اكتملت الرياضة بهذا التسجيل.
  Future<bool> markHeartToday(String id) async {
    final index = _heart.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    final exercise = _heart[index];
    final today = DateFormatter.dayKey(DateTime.now());
    if (exercise.isCompleted || exercise.doneDates.contains(today)) {
      return false;
    }
    final dates = [...exercise.doneDates, today];
    final completed =
        exercise.startDays + dates.length >= exercise.targetDays;
    _heart[index] = exercise.copyWith(
      doneDates: dates,
      updatedAt: DateTime.now(),
      completedAt: completed ? DateTime.now() : null,
    );
    await _persistAndScheduleSync();
    return completed;
  }

  Future<void> unmarkHeartToday(String id) async {
    final index = _heart.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final today = DateFormatter.dayKey(DateTime.now());
    final exercise = _heart[index];
    if (!exercise.doneDates.contains(today)) return;
    _heart[index] = exercise.copyWith(
      doneDates: exercise.doneDates.where((d) => d != today).toList(),
      updatedAt: DateTime.now(),
      clearCompleted: true,
    );
    await _persistAndScheduleSync();
  }

  /// «لم أقم به»: يعود العداد إلى الصفر
  Future<void> resetHeartExercise(String id) async {
    final index = _heart.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _heart[index] = _heart[index].copyWith(
      startDays: 0,
      doneDates: const [],
      updatedAt: DateTime.now(),
      clearCompleted: true,
    );
    await _persistAndScheduleSync();
  }

  /// «نسيت تسجيله»: تُحتسب الأيام الفائتة
  Future<void> catchUpHeartExercise(String id) async {
    final index = _heart.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final exercise = _heart[index];
    final missed = exercise
        .missedDays(DateTime.now())
        .take(exercise.remainingDays)
        .map(DateFormatter.dayKey);
    final dates = [...exercise.doneDates, ...missed];
    _heart[index] = exercise.copyWith(
      doneDates: dates,
      updatedAt: DateTime.now(),
      completedAt: exercise.startDays + dates.length >= exercise.targetDays
          ? DateTime.now()
          : null,
    );
    await _persistAndScheduleSync();
  }

  Future<void> deleteHeartExercise(String id) async {
    _heart.removeWhere((e) => e.id == id);
    _deletedIds.add(id);
    await _persistAndScheduleSync();
  }

  // ============== الملاحظات (Google Keep style) ==============

  Future<NoteModel> addNote({
    required String title,
    required String content,
    int colorValue = 0xFFFFFFFF,
    bool isPinned = false,
    String label = '',
  }) async {
    final now = DateTime.now();
    final note = NoteModel(
      id: _uuid.v4(),
      title: title.trim(),
      content: ArabicTextUtils.preserveTashkeelText(content),
      colorValue: colorValue,
      isPinned: isPinned,
      label: label.trim(),
      createdAt: now,
      updatedAt: now,
    );
    _notes = [note, ..._notes];
    await _persistAndScheduleSync();
    return note;
  }

  Future<void> updateNote(NoteModel updated) async {
    final index = _notes.indexWhere((n) => n.id == updated.id);
    if (index == -1) return;
    _notes[index] = updated.copyWith(
      content: ArabicTextUtils.preserveTashkeelText(updated.content),
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  /// استرجاع ملاحظة حُذفت للتو. تأخذ معرّفاً جديداً لأن المعرّف القديم
  /// ربما سُجّل محذوفاً في السحابة.
  Future<void> restoreNote(NoteModel note) async {
    _notes = [note.copyWith(id: _uuid.v4(), updatedAt: DateTime.now()), ..._notes];
    await _persistAndScheduleSync();
  }

  Future<void> togglePinNote(String id) async {
    final index = _notes.indexWhere((n) => n.id == id);
    if (index == -1) return;
    final current = _notes[index];
    _notes[index] = current.copyWith(
      isPinned: !current.isPinned,
      updatedAt: DateTime.now(),
    );
    await _persistAndScheduleSync();
  }

  Future<void> deleteNote(String id) async {
    _notes.removeWhere((n) => n.id == id);
    _deletedIds.add(id);
    await _persistAndScheduleSync();
  }

  // ============== سجل الآلة الحاسبة ==============

  Future<void> addCalculatorHistory(String entry) async {
    _calculatorHistory = [entry, ..._calculatorHistory].take(40).toList();
    _calculatorUpdatedAt = DateTime.now();
    await _persistAndScheduleSync();
  }

  Future<void> clearCalculatorHistory() async {
    _calculatorHistory = [];
    _calculatorUpdatedAt = DateTime.now();
    await _persistAndScheduleSync();
  }
}
