import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../features/design/design_project.dart';
import '../features/writing/writing_document.dart';
import '../models/book_model.dart';
import '../models/heart_exercise_model.dart';
import '../models/matn_session_model.dart';
import '../models/note_model.dart';
import '../models/quran_wird_model.dart';
import '../models/task_model.dart';
import 'local_storage_service.dart';

enum SyncStatus {
  offlineLocal,
  notSignedIn,
  syncing,
  synced,
  pendingUpload,
  error,
}

class CloudUserProfile {
  const CloudUserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.photoUrl,
  });

  final String uid;
  final String displayName;
  final String email;
  final String? photoUrl;
}

class SyncResult {
  const SyncResult({
    required this.status,
    this.message,
    this.mergedSnapshot,
  });

  final SyncStatus status;
  final String? message;
  final LocalSnapshot? mergedSnapshot;
}

/// خدمة تسجيل الدخول عبر جوجل والمزامنة السحابية (Firebase Auth + Cloud Firestore)
/// تعمل بسلاسة في وضع Offline-First وتتعرف تلقائياً على توفر ملفات ربط Firebase.
class CloudSyncService {
  bool _firebaseAvailable = false;
  bool _googleSignInInitialized = false;

  FirebaseAuth? _auth;
  FirebaseFirestore? _firestore;

  bool get isFirebaseConfigured => _firebaseAvailable;

  /// يُطفأ حين تكون مزامنة المستندات على الواي فاي فقط والشبكة غيرها
  bool uploadDocuments = true;

  CloudUserProfile? get currentUser {
    final user = _auth?.currentUser;
    if (user == null) return null;
    return CloudUserProfile(
      uid: user.uid,
      displayName: user.displayName ?? 'طالب علم',
      email: user.email ?? '',
      photoUrl: user.photoURL,
    );
  }

  /// تهيئة Firebase بأمان دون تعطيل التطبيق في حال عدم إضافة ملفات الإعداد بعد
  Future<bool> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _auth = FirebaseAuth.instance;
      _firestore = FirebaseFirestore.instance;
      // تفعيل التخزين المؤقت المحلي في Firestore لدعم العمل دون إنترنت
      _firestore!.settings = const Settings(persistenceEnabled: true);
      _firebaseAvailable = true;

      if (!_googleSignInInitialized) {
        await GoogleSignIn.instance.initialize();
        _googleSignInInitialized = true;
      }
      return true;
    } catch (_) {
      _firebaseAvailable = false;
      return false;
    }
  }

  /// تسجيل الدخول عبر حساب Google
  Future<({CloudUserProfile? user, String? error})> signInWithGoogle() async {
    if (!_firebaseAvailable || _auth == null) {
      return (
        user: null,
        error:
            'العمل المحلي (Offline) مفعّل حالياً. لتفعيل حساب جوجل والمزامنة السحابية، أضف ملفات ربط Firebase (google-services.json / GoogleService-Info.plist).',
      );
    }

    try {
      if (!_googleSignInInitialized) {
        await GoogleSignIn.instance.initialize();
        _googleSignInInitialized = true;
      }

      final GoogleSignInAccount account =
          await GoogleSignIn.instance.authenticate();
      final String? idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return (
          user: null,
          error: 'تعذّر الحصول على رمز التحقق من حساب جوجل.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred = await _auth!.signInWithCredential(credential);
      final fbUser = userCred.user;
      if (fbUser == null) {
        return (user: null, error: 'تعذّر إتمام تسجيل الدخول.');
      }

      return (
        user: CloudUserProfile(
          uid: fbUser.uid,
          displayName: fbUser.displayName ?? account.displayName ?? 'طالب علم',
          email: fbUser.email ?? account.email,
          photoUrl: fbUser.photoURL ?? account.photoUrl,
        ),
        error: null,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return (user: null, error: null);
      }
      return (user: null, error: 'تعذّر تسجيل الدخول عبر جوجل: ${e.description ?? e.code.name}');
    } catch (_) {
      return (user: null, error: 'حدث خطأ أثناء تسجيل الدخول. تأكد من الاتصال بالإنترنت.');
    }
  }

  Future<void> signOut() async {
    try {
      if (_googleSignInInitialized) {
        await GoogleSignIn.instance.signOut();
      }
      await _auth?.signOut();
    } catch (_) {
      // تجاهل الأخطاء أثناء تسجيل الخروج
    }
  }

  /// حد المستند الواحد في Firestore هو 1 ميغابايت (مع هامش أمان)
  static const int _maxDocBytes = 900000;
  static const int _maxBatchBytes = 4000000;
  static const int _maxBatchWrites = 400;

  @visibleForTesting
  static bool fitsInCloud(BookModel book) =>
      _sizeOf(book.toJson(includeLocalPath: false)) <= _maxDocBytes;

  static int _sizeOf(Map<String, dynamic> data) =>
      utf8.encode(jsonEncode(data)).length;

  /// Firestore لا يقبل المصفوفات المتداخلة، فيُرفع محتوى المستند نصاً
  static Map<String, dynamic> _documentToCloud(WritingDocument d) =>
      d.toJson()..['ops'] = jsonEncode(d.ops);

  static WritingDocument _documentFromCloud(Map<String, dynamic> data) =>
      WritingDocument.fromJson({
        ...data,
        if (data['ops'] is String) 'ops': jsonDecode(data['ops'] as String),
      });

  static Map<String, dynamic> _designToCloud(DesignProject d) =>
      d.toJson()..['pages'] = jsonEncode(d.toJson()['pages']);

  static DesignProject _designFromCloud(Map<String, dynamic> data) =>
      DesignProject.fromJson({
        ...data,
        if (data['pages'] is String) 'pages': jsonDecode(data['pages'] as String),
      });

  /// دمج اللقطة المحلية مع السحابية: الأحدث (updatedAt) يغلب، والحذف من أي
  /// جهاز (شواهد الحذف) يغلب على الجميع.
  @visibleForTesting
  static LocalSnapshot mergeSnapshots(
    LocalSnapshot local, {
    Iterable<Map<String, dynamic>> remoteBooks = const [],
    Iterable<Map<String, dynamic>> remoteTasks = const [],
    Iterable<Map<String, dynamic>> remoteNotes = const [],
    Iterable<Map<String, dynamic>> remoteExercises = const [],
    Iterable<Map<String, dynamic>> remoteDocuments = const [],
    Iterable<Map<String, dynamic>> remoteDesigns = const [],
    Map<String, dynamic>? remoteState,
    Set<String> remoteDeletedIds = const {},
  }) {
    final deleted = {...local.deletedIds, ...remoteDeletedIds};

    final books = {for (final b in local.books) b.id: b};
    for (final data in remoteBooks) {
      final existing = books[data['id']];
      final remote = BookModel.fromJson(data, localPdfPath: existing?.pdfPath);
      final winner =
          existing == null || remote.updatedAt.isAfter(existing.updatedAt)
              ? remote
              : existing;
      // رابط الملف المرفوع لا يضيع أياً كانت النسخة الأحدث
      books[remote.id] = winner.copyWith(
        cloudPath: remote.cloudPath ?? existing?.cloudPath,
        fileSize: remote.fileSize ?? existing?.fileSize,
      );
    }

    final tasks = {for (final t in local.tasks) t.id: t};
    for (final data in remoteTasks) {
      final remote = TaskModel.fromJson(data);
      final existing = tasks[remote.id];
      if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
        tasks[remote.id] = remote;
      }
    }

    final notes = {for (final n in local.notes) n.id: n};
    for (final data in remoteNotes) {
      final remote = NoteModel.fromJson(data);
      final existing = notes[remote.id];
      if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
        notes[remote.id] = remote;
      }
    }

    final exercises = {for (final e in local.heartExercises) e.id: e};
    for (final data in remoteExercises) {
      final remote = HeartExerciseModel.fromJson(data);
      final existing = exercises[remote.id];
      if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
        exercises[remote.id] = remote;
      }
    }

    final documents = {for (final d in local.documents) d.id: d};
    for (final data in remoteDocuments) {
      final remote = _documentFromCloud(data);
      final existing = documents[remote.id];
      if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
        documents[remote.id] = remote;
      }
    }
    documents.removeWhere((id, _) => deleted.contains(id));

    final designs = {for (final d in local.designs) d.id: d};
    for (final data in remoteDesigns) {
      final remote = _designFromCloud(data);
      final existing = designs[remote.id];
      if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
        designs[remote.id] = remote;
      }
    }
    designs.removeWhere((id, _) => deleted.contains(id));

    books.removeWhere((id, _) => deleted.contains(id));
    exercises.removeWhere((id, _) => deleted.contains(id));
    tasks.removeWhere((id, _) => deleted.contains(id));
    notes.removeWhere((id, _) => deleted.contains(id));

    var quran = local.quranState;
    var counter = local.counterState;
    var history = local.calculatorHistory;
    var historyAt = local.calculatorUpdatedAt;
    if (remoteState != null) {
      final rawQuran = remoteState['quranState'];
      if (rawQuran is Map<String, dynamic>) {
        final remote = QuranTrackerState.fromJson(rawQuran);
        if (remote.updatedAt.isAfter(quran.updatedAt)) quran = remote;
      }
      final rawCounter = remoteState['counterState'];
      if (rawCounter is Map<String, dynamic>) {
        final remote = MatnCounterState.fromJson(rawCounter);
        if (remote.updatedAt.isAfter(counter.updatedAt)) counter = remote;
      }
      final rawHistory = remoteState['calculatorHistory'];
      final remoteAt = DateTime.tryParse(
        remoteState['calculatorUpdatedAt'] as String? ?? '',
      );
      // بيانات قديمة بلا تاريخ: نأخذ السحابي فقط إن لم يُعدَّل المحلي قط
      final remoteWins = historyAt == null
          ? remoteAt != null || history.isEmpty
          : remoteAt != null && remoteAt.isAfter(historyAt);
      if (rawHistory is List<dynamic> && remoteWins) {
        history = rawHistory.whereType<String>().toList();
        historyAt = remoteAt;
      }
    }

    return LocalSnapshot(
      books: books.values.map((b) => b.copyWith(cloudSynced: true)).toList(),
      quranState: quran,
      counterState: counter,
      tasks: tasks.values.toList(),
      notes: notes.values.toList(),
      calculatorHistory: history,
      heartExercises: exercises.values.toList(),
      calculatorUpdatedAt: historyAt,
      deletedIds: const [],
      documents: documents.values.toList(),
      designs: designs.values.toList(),
    );
  }

  /// مزامنة ثنائية الاتجاه بين اللقطة المحلية وCloud Firestore
  Future<SyncResult> syncSnapshot(LocalSnapshot local) async {
    if (!_firebaseAvailable || _firestore == null) {
      return const SyncResult(
        status: SyncStatus.offlineLocal,
        message: 'البيانات محفوظة محلياً (وضع Offline).',
      );
    }

    final user = _auth?.currentUser;
    if (user == null) {
      return const SyncResult(
        status: SyncStatus.notSignedIn,
        message: 'سجّل الدخول بحساب جوجل للمزامنة السحابية التلقائية.',
      );
    }

    try {
      final userDoc = _firestore!.collection('users').doc(user.uid);
      final booksCol = userDoc.collection('books');
      final tasksCol = userDoc.collection('tasks');
      final notesCol = userDoc.collection('notes');
      final heartCol = userDoc.collection('heart');
      final documentsCol = userDoc.collection('documents');
      final designsCol = userDoc.collection('designs');
      final deletedCol = userDoc.collection('deleted');
      final stateDoc = userDoc.collection('meta').doc('state');

      // 1) جلب البيانات السحابية. الطلب الأول من الخادم مباشرة للتأكد من
      // الوصول الفعلي إليه، وإلا بقيت التعديلات في الانتظار
      final remoteState = await stateDoc.get(
        const GetOptions(source: Source.server),
      );
      final remoteBooks = await booksCol.get();
      final remoteTasks = await tasksCol.get();
      final remoteNotes = await notesCol.get();
      final remoteHeart = await heartCol.get();
      final remoteDeleted = await deletedCol.get();
      final remoteDocuments = await documentsCol.get();
      final remoteDesigns = await designsCol.get();

      // 2) الدمج
      final merged = mergeSnapshots(
        local,
        remoteBooks: remoteBooks.docs.map((d) => d.data()),
        remoteTasks: remoteTasks.docs.map((d) => d.data()),
        remoteNotes: remoteNotes.docs.map((d) => d.data()),
        remoteExercises: remoteHeart.docs.map((d) => d.data()),
        remoteState: remoteState.data(),
        remoteDocuments: remoteDocuments.docs.map((d) => d.data()),
        remoteDesigns: remoteDesigns.docs.map((d) => d.data()),
        remoteDeletedIds: remoteDeleted.docs.map((d) => d.id).toSet(),
      );

      // 3) الرفع على دفعات لا تتجاوز حدود Firestore
      var batch = _firestore!.batch();
      var writes = 0;
      var bytes = 0;
      Future<void> reserve(int size) async {
        if (writes > 0 &&
            (writes >= _maxBatchWrites || bytes + size > _maxBatchBytes)) {
          await batch.commit();
          batch = _firestore!.batch();
          writes = 0;
          bytes = 0;
        }
        writes++;
        bytes += size;
      }

      Future<void> put(
        DocumentReference<Map<String, dynamic>> doc,
        Map<String, dynamic> data,
      ) async {
        await reserve(_sizeOf(data));
        batch.set(doc, data, SetOptions(merge: true));
      }

      final deletedAt = DateTime.now().toIso8601String();
      for (final id in local.deletedIds.toSet()) {
        await put(deletedCol.doc(id), {'deletedAt': deletedAt});
        for (final col in [
          booksCol,
          tasksCol,
          notesCol,
          heartCol,
          documentsCol,
          designsCol,
        ]) {
          await reserve(0);
          batch.delete(col.doc(id));
        }
      }
      final tooLarge = <String>[];
      for (final book in merged.books) {
        if (!fitsInCloud(book)) {
          tooLarge.add(book.title);
          continue;
        }
        await put(booksCol.doc(book.id), book.toJson(includeLocalPath: false));
      }
      for (final task in merged.tasks) {
        await put(tasksCol.doc(task.id), task.toJson());
      }
      for (final note in merged.notes) {
        await put(notesCol.doc(note.id), note.toJson());
      }
      for (final exercise in merged.heartExercises) {
        await put(heartCol.doc(exercise.id), exercise.toJson());
      }
      for (final document in [if (uploadDocuments) ...merged.documents]) {
        final data = _documentToCloud(document);
        if (_sizeOf(data) > _maxDocBytes) {
          tooLarge.add(document.title);
          continue;
        }
        // استبدال كامل لا دمج، ليصل محتوى المستند كما هو
        await reserve(_sizeOf(data));
        batch.set(documentsCol.doc(document.id), data);
      }
      for (final design in [if (uploadDocuments) ...merged.designs]) {
        final data = _designToCloud(design);
        if (_sizeOf(data) > _maxDocBytes) {
          tooLarge.add(design.title);
          continue;
        }
        await reserve(_sizeOf(data));
        batch.set(designsCol.doc(design.id), data);
      }
      await put(stateDoc, {
        'quranState': merged.quranState.toJson(),
        'counterState': merged.counterState.toJson(),
        'calculatorHistory': merged.calculatorHistory.take(40).toList(),
        if (merged.calculatorUpdatedAt != null)
          'calculatorUpdatedAt':
              merged.calculatorUpdatedAt!.toIso8601String(),
        'updatedAt': deletedAt,
      });
      await batch.commit();

      return SyncResult(
        status: SyncStatus.synced,
        message: tooLarge.isEmpty
            ? 'تمت المزامنة السحابية بنجاح.'
            : 'تمت المزامنة، عدا ملفات أكبر من حد السحابة وهي محفوظة على هذا الجهاز فقط: ${tooLarge.join('، ')}',
        mergedSnapshot: merged,
      );
    } catch (_) {
      return const SyncResult(
        status: SyncStatus.pendingUpload,
        message: 'تم الحفظ محلياً، وستتم المزامنة تلقائياً عند توفر الاتصال.',
      );
    }
  }
}
