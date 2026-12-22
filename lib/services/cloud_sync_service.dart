import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/book_model.dart';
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

  /// مزامنة ثنائية الاتجاه بين اللقطة المحلية وCloud Firestore مع دمج ذكي حسب updatedAt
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
      final stateDoc = userDoc.collection('meta').doc('state');

      // 1) جلب البيانات السحابية
      final remoteBooksSnap = await booksCol.get();
      final remoteTasksSnap = await tasksCol.get();
      final remoteNotesSnap = await notesCol.get();
      final remoteStateSnap = await stateDoc.get();

      // حفظ المسارات المحلية لملفات PDF حسب المعرّف حتى لا تُفقد عند الدمج
      final localPdfPaths = <String, String?>{
        for (final b in local.books) b.id: b.pdfPath,
      };
      final deletedSet = local.deletedIds.toSet();

      // 2) دمج الكتب (المكتبة ومصنفاتي)
      final mergedBooks = <String, BookModel>{};
      for (final b in local.books) {
        mergedBooks[b.id] = b;
      }
      for (final doc in remoteBooksSnap.docs) {
        if (deletedSet.contains(doc.id)) continue;
        final remote = BookModel.fromJson(
          doc.data(),
          localPdfPath: localPdfPaths[doc.id],
        );
        final existing = mergedBooks[remote.id];
        if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
          mergedBooks[remote.id] = remote.copyWith(cloudSynced: true);
        }
      }

      // 3) دمج المهام
      final mergedTasks = <String, TaskModel>{};
      for (final t in local.tasks) {
        mergedTasks[t.id] = t;
      }
      for (final doc in remoteTasksSnap.docs) {
        if (deletedSet.contains(doc.id)) continue;
        final remote = TaskModel.fromJson(doc.data());
        final existing = mergedTasks[remote.id];
        if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
          mergedTasks[remote.id] = remote;
        }
      }

      // 4) دمج الملاحظات
      final mergedNotes = <String, NoteModel>{};
      for (final n in local.notes) {
        mergedNotes[n.id] = n;
      }
      for (final doc in remoteNotesSnap.docs) {
        if (deletedSet.contains(doc.id)) continue;
        final remote = NoteModel.fromJson(doc.data());
        final existing = mergedNotes[remote.id];
        if (existing == null || remote.updatedAt.isAfter(existing.updatedAt)) {
          mergedNotes[remote.id] = remote;
        }
      }

      // 5) دمج حالة القرآن وعداد التكرار وسجل الحاسبة
      QuranTrackerState mergedQuran = local.quranState;
      MatnCounterState mergedCounter = local.counterState;
      List<String> mergedCalcHistory = local.calculatorHistory;

      if (remoteStateSnap.exists && remoteStateSnap.data() != null) {
        final data = remoteStateSnap.data()!;
        if (data['quranState'] is Map<String, dynamic>) {
          final remoteQuran = QuranTrackerState.fromJson(
            data['quranState'] as Map<String, dynamic>,
          );
          if (remoteQuran.updatedAt.isAfter(local.quranState.updatedAt)) {
            mergedQuran = remoteQuran;
          }
        }
        if (data['counterState'] is Map<String, dynamic>) {
          final remoteCounter = MatnCounterState.fromJson(
            data['counterState'] as Map<String, dynamic>,
          );
          if (remoteCounter.updatedAt.isAfter(local.counterState.updatedAt)) {
            mergedCounter = remoteCounter;
          }
        }
        if (data['calculatorHistory'] is List<dynamic> &&
            local.calculatorHistory.isEmpty) {
          mergedCalcHistory = (data['calculatorHistory'] as List<dynamic>)
              .whereType<String>()
              .toList();
        }
      }

      // 6) رفع التعديلات والمحذوفات إلى Firestore عبر WriteBatch
      final batch = _firestore!.batch();
      for (final delId in deletedSet) {
        batch.delete(booksCol.doc(delId));
        batch.delete(tasksCol.doc(delId));
        batch.delete(notesCol.doc(delId));
      }
      for (final book in mergedBooks.values) {
        batch.set(
          booksCol.doc(book.id),
          book.toJson(includeLocalPath: false),
          SetOptions(merge: true),
        );
      }
      for (final task in mergedTasks.values) {
        batch.set(tasksCol.doc(task.id), task.toJson(), SetOptions(merge: true));
      }
      for (final note in mergedNotes.values) {
        batch.set(notesCol.doc(note.id), note.toJson(), SetOptions(merge: true));
      }
      batch.set(
        stateDoc,
        {
          'quranState': mergedQuran.toJson(),
          'counterState': mergedCounter.toJson(),
          'calculatorHistory': mergedCalcHistory.take(40).toList(),
          'updatedAt': DateTime.now().toIso8601String(),
        },
        SetOptions(merge: true),
      );
      await batch.commit();

      final mergedSnapshot = LocalSnapshot(
        books: mergedBooks.values.map((b) => b.copyWith(cloudSynced: true)).toList(),
        quranState: mergedQuran,
        counterState: mergedCounter,
        tasks: mergedTasks.values.toList(),
        notes: mergedNotes.values.toList(),
        calculatorHistory: mergedCalcHistory,
        deletedIds: const [],
      );

      return SyncResult(
        status: SyncStatus.synced,
        message: 'تمت المزامنة السحابية بنجاح.',
        mergedSnapshot: mergedSnapshot,
      );
    } catch (_) {
      return const SyncResult(
        status: SyncStatus.pendingUpload,
        message: 'تم الحفظ محلياً، وستتم المزامنة تلقائياً عند توفر الاتصال.',
      );
    }
  }
}
