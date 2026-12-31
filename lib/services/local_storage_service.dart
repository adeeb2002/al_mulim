import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/design/design_project.dart';
import '../features/writing/writing_document.dart';
import '../models/book_model.dart';
import '../models/heart_exercise_model.dart';
import '../models/matn_session_model.dart';
import '../models/note_model.dart';
import '../models/quran_wird_model.dart';
import '../models/reader_settings_model.dart';
import '../models/task_model.dart';

/// خدمة التخزين المحلي الكامل (Offline-First) مع حفظ ذري وآمن لملفات البيانات وPDF
class LocalStorageService {
  static const String _keyHasPendingSync = 'has_pending_sync';
  static const String _keyLastSyncedAt = 'last_synced_at';
  static const String _keyReaderSettings = 'reader_settings_json';
  static const String _keyPdfAutoUpload = 'pdf_auto_upload';
  static const String _keyPdfWifiOnly = 'pdf_wifi_only';
  static const String _keyPdfDeletes = 'pdf_pending_deletes';
  static const String _keyDataFile = 'al_mulim_data_v1.json';

  static const String _keyWritingSession = 'writing_session_json';
  static const String _keyWritingOff = 'writing_disabled_features';

  static const String _keyDocsWifiOnly = 'writing_wifi_only';
  static const String _keyDocsSyncedAt = 'writing_synced_at';

  static const String _keyDesignKit = 'design_kit_json';

  SharedPreferences? _prefs;
  Directory? _appDir;
  Directory? _booksDir;

  /// طابور الحفظ: كتابة واحدة في كل مرة على الملف المؤقت نفسه
  Future<void> _writeQueue = Future.value();

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
    _appDir ??= await getApplicationDocumentsDirectory();
    _booksDir = Directory(p.join(_appDir!.path, 'al_mulim_books'));
    if (!await _booksDir!.exists()) {
      await _booksDir!.create(recursive: true);
    }
  }

  File get _dataFile => File(p.join(_appDir!.path, _keyDataFile));

  /// نسخ ملف PDF المختار إلى مجلد التطبيق الدائم لضمان توفره دون إنترنت
  Future<String> copyPdfToAppStorage(String sourcePath, String bookId) async {
    await init();
    final safeExt = p.extension(sourcePath).isEmpty
        ? '.pdf'
        : p.extension(sourcePath);
    final destPath = p.join(_booksDir!.path, '$bookId$safeExt');
    final source = File(sourcePath);
    if (source.path != destPath) {
      await source.copy(destPath);
    }
    return destPath;
  }

  /// مكان حفظ ملف PDF المنزّل من السحابة
  Future<File> pdfFileFor(String bookId) async {
    await init();
    return File(p.join(_booksDir!.path, '$bookId.pdf'));
  }

  List<String> get disabledWritingFeatures =>
      [...?_prefs?.getStringList(_keyWritingOff)];

  Future<void> setDisabledWritingFeatures(List<String> names) async {
    await init();
    await _prefs?.setStringList(_keyWritingOff, names);
  }

  Map<String, dynamic> loadWritingSession() {
    try {
      final raw = _prefs?.getString(_keyWritingSession);
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveWritingSession(Map<String, dynamic> session) async {
    await init();
    await _prefs?.setString(_keyWritingSession, jsonEncode(session));
  }

  /// مجلد صور المستندات. المستند يحفظ اسم الملف فقط لا المسار الكامل
  Directory get writingDir =>
      Directory(p.join(_appDir!.path, 'al_mulim_writing'));

  Future<String> importWritingImage(String sourcePath, String id) async {
    await init();
    await writingDir.create(recursive: true);
    final name = '$id${p.extension(sourcePath)}';
    await File(sourcePath).copy(p.join(writingDir.path, name));
    return name;
  }

  File matnFile(String name) =>
      File(p.join(_appDir!.path, 'al_mulim_matn', p.basename(name)));

  Future<String> importMatnAttachment(String sourcePath, String id) async {
    await init();
    final name = '$id${p.extension(sourcePath)}';
    await matnFile(name).parent.create(recursive: true);
    await File(sourcePath).copy(matnFile(name).path);
    return name;
  }

  /// الهوية البصرية وأنماط النصوص المحفوظة
  Map<String, dynamic> loadDesignKit() {
    try {
      final raw = _prefs?.getString(_keyDesignKit);
      return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveDesignKit(Map<String, dynamic> kit) async {
    await init();
    await _prefs?.setString(_keyDesignKit, jsonEncode(kit));
  }

  bool get documentsWifiOnly => _prefs?.getBool(_keyDocsWifiOnly) ?? false;

  Future<void> setDocumentsWifiOnly(bool value) async {
    await init();
    await _prefs?.setBool(_keyDocsWifiOnly, value);
  }

  DateTime? get documentsSyncedAt =>
      DateTime.tryParse(_prefs?.getString(_keyDocsSyncedAt) ?? '');

  Future<void> setDocumentsSyncedAt(DateTime time) async {
    await init();
    await _prefs?.setString(_keyDocsSyncedAt, time.toIso8601String());
  }

  bool get pdfAutoUpload => _prefs?.getBool(_keyPdfAutoUpload) ?? true;
  bool get pdfWifiOnly => _prefs?.getBool(_keyPdfWifiOnly) ?? true;

  Future<void> savePdfSyncOptions({
    required bool autoUpload,
    required bool wifiOnly,
  }) async {
    await init();
    await _prefs?.setBool(_keyPdfAutoUpload, autoUpload);
    await _prefs?.setBool(_keyPdfWifiOnly, wifiOnly);
  }

  List<String> get pendingPdfDeletes =>
      [...?_prefs?.getStringList(_keyPdfDeletes)];

  Future<void> setPendingPdfDeletes(List<String> paths) async {
    await init();
    await _prefs?.setStringList(_keyPdfDeletes, paths);
  }

  /// حذف ملف PDF محلي عند حذف الكتاب
  Future<void> deletePdfFile(String? pdfPath) async {
    if (pdfPath == null || pdfPath.isEmpty) return;
    try {
      final file = File(pdfPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // تجاهل الأخطاء إن كان الملف محذوفاً مسبقاً
    }
  }

  Future<LocalSnapshot> loadSnapshot() async {
    await init();
    try {
      if (!await _dataFile.exists()) {
        return LocalSnapshot.empty();
      }
      final raw = await _dataFile.readAsString(encoding: utf8);
      if (raw.trim().isEmpty) return LocalSnapshot.empty();
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return LocalSnapshot.fromJson(map);
    } catch (_) {
      return LocalSnapshot.empty();
    }
  }

  Future<void> saveSnapshot(LocalSnapshot snapshot) {
    // يُرمَّز المحتوى فوراً ليعكس الحالة وقت الاستدعاء
    final payload = jsonEncode(snapshot.toJson());
    final write = _writeQueue.then((_) async {
      await init();
      final tmpFile = File('${_dataFile.path}.tmp');
      await tmpFile.writeAsString(payload, encoding: utf8, flush: true);
      await tmpFile.rename(_dataFile.path);
    });
    // فشل كتابة واحدة لا يعطّل ما بعدها
    _writeQueue = write.catchError((Object _) {});
    return write;
  }

  Future<ReaderSettingsModel> loadReaderSettings() async {
    await init();
    final raw = _prefs?.getString(_keyReaderSettings);
    if (raw == null || raw.isEmpty) return const ReaderSettingsModel();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return ReaderSettingsModel.fromJson(map);
    } catch (_) {
      return const ReaderSettingsModel();
    }
  }

  Future<void> saveReaderSettings(ReaderSettingsModel settings) async {
    await init();
    await _prefs?.setString(_keyReaderSettings, jsonEncode(settings.toJson()));
  }

  bool get hasPendingSync => _prefs?.getBool(_keyHasPendingSync) ?? false;

  Future<void> setHasPendingSync(bool value) async {
    await init();
    await _prefs?.setBool(_keyHasPendingSync, value);
  }

  DateTime? get lastSyncedAt {
    final iso = _prefs?.getString(_keyLastSyncedAt);
    if (iso == null) return null;
    return DateTime.tryParse(iso);
  }

  Future<void> setLastSyncedAt(DateTime time) async {
    await init();
    await _prefs?.setString(_keyLastSyncedAt, time.toIso8601String());
  }
}

/// لقطة كاملة لجميع بيانات المستخدم (تُحفظ محلياً وتُزامن مع السحابة)
class LocalSnapshot {
  const LocalSnapshot({
    required this.books,
    required this.quranState,
    required this.counterState,
    required this.tasks,
    required this.notes,
    required this.calculatorHistory,
    required this.deletedIds,
    this.calculatorUpdatedAt,
    this.heartExercises = const [],
    this.documents = const [],
    this.designs = const [],
  });

  final List<BookModel> books;
  final QuranTrackerState quranState;
  final MatnCounterState counterState;
  final List<TaskModel> tasks;
  final List<NoteModel> notes;
  final List<String> calculatorHistory;
  final List<HeartExerciseModel> heartExercises;
  final List<WritingDocument> documents;
  final List<DesignProject> designs;

  /// آخر تعديل على سجل الحاسبة، ليغلب المسحُ الأحدثُ السجلَّ الأقدم في السحابة
  final DateTime? calculatorUpdatedAt;

  /// تتبع المعرفات المحذوفة محلياً لحذفها من السحابة أيضاً عند المزامنة
  final List<String> deletedIds;

  factory LocalSnapshot.empty() {
    final now = DateTime.now();
    return LocalSnapshot(
      books: const [],
      quranState: QuranTrackerState(updatedAt: now),
      counterState: MatnCounterState(updatedAt: now),
      tasks: const [],
      notes: const [],
      calculatorHistory: const [],
      deletedIds: const [],
    );
  }

  Map<String, dynamic> toJson({bool includeLocalPaths = true}) => {
        'books': books
            .map((b) => b.toJson(includeLocalPath: includeLocalPaths))
            .toList(),
        'quranState': quranState.toJson(),
        'counterState': counterState.toJson(),
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'notes': notes.map((n) => n.toJson()).toList(),
        'calculatorHistory': calculatorHistory,
        'heartExercises': heartExercises.map((e) => e.toJson()).toList(),
        'documents': documents.map((d) => d.toJson()).toList(),
        'designs': designs.map((d) => d.toJson()).toList(),
        'calculatorUpdatedAt': calculatorUpdatedAt?.toIso8601String(),
        'deletedIds': deletedIds,
      };

  factory LocalSnapshot.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawBooks = (json['books'] as List<dynamic>?) ?? const [];
    final rawTasks = (json['tasks'] as List<dynamic>?) ?? const [];
    final rawNotes = (json['notes'] as List<dynamic>?) ?? const [];
    final rawHistory = (json['calculatorHistory'] as List<dynamic>?) ?? const [];
    final rawDeleted = (json['deletedIds'] as List<dynamic>?) ?? const [];

    return LocalSnapshot(
      books: rawBooks
          .whereType<Map<String, dynamic>>()
          .map(BookModel.fromJson)
          .toList(),
      quranState: json['quranState'] is Map<String, dynamic>
          ? QuranTrackerState.fromJson(
              json['quranState'] as Map<String, dynamic>,
            )
          : QuranTrackerState(updatedAt: now),
      counterState: json['counterState'] is Map<String, dynamic>
          ? MatnCounterState.fromJson(
              json['counterState'] as Map<String, dynamic>,
            )
          : MatnCounterState(updatedAt: now),
      tasks: rawTasks
          .whereType<Map<String, dynamic>>()
          .map(TaskModel.fromJson)
          .toList(),
      notes: rawNotes
          .whereType<Map<String, dynamic>>()
          .map(NoteModel.fromJson)
          .toList(),
      calculatorHistory: rawHistory.whereType<String>().toList(),
      heartExercises: ((json['heartExercises'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HeartExerciseModel.fromJson)
          .toList(),
      documents: ((json['documents'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(WritingDocument.fromJson)
          .toList(),
      calculatorUpdatedAt:
          DateTime.tryParse(json['calculatorUpdatedAt'] as String? ?? ''),
      designs: ((json['designs'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DesignProject.fromJson)
          .toList(),
      deletedIds: rawDeleted.whereType<String>().toList(),
    );
  }
}
