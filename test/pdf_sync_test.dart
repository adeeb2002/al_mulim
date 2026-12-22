import 'dart:io';

import 'package:al_mulim/models/book_model.dart';
import 'package:al_mulim/services/cloud_sync_service.dart';
import 'package:al_mulim/services/local_storage_service.dart';
import 'package:al_mulim/services/pdf_cloud_store.dart';
import 'package:al_mulim/state/app_state.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudSyncService {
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
  Future<SyncResult> syncSnapshot(LocalSnapshot local) async => SyncResult(
        status: SyncStatus.synced,
        mergedSnapshot: CloudSyncService.mergeSnapshots(local),
      );
}

class _Store extends PdfCloudStore {
  final Map<String, List<int>> files = {};
  String? failure;
  int uploadAttempts = 0;

  @override
  Future<void> upload(String path, File file, ProgressCallback onProgress) async {
    uploadAttempts++;
    if (failure != null) throw PdfTransferException(failure!);
    files[path] = await file.readAsBytes();
    onProgress(1);
  }

  @override
  Future<void> download(String path, File dest, ProgressCallback onProgress) async {
    if (failure != null) throw PdfTransferException(failure!);
    await dest.writeAsBytes(files[path]!);
    onProgress(1);
  }

  @override
  Future<void> delete(String path) async {
    if (failure != null) throw PdfTransferException(failure!);
    files.remove(path);
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 300));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('al_mulim_pdf');
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (_) async => null,
    );
  });

  Future<AppState> start(_Store store, {String network = 'wifi'}) async {
    final state = AppState(
      cloudSync: _Cloud(),
      pdfStore: store,
      connectivityCheck: () async => [
        network == 'wifi' ? ConnectivityResult.wifi : ConnectivityResult.mobile,
      ],
    );
    await state.initialize();
    await _settle();
    addTearDown(state.dispose);
    return state;
  }

  Future<BookModel> addBook(AppState state, [String name = 'a']) async {
    final source = File('${dir.path}/$name-src.pdf')..writeAsBytesSync([1, 2, 3]);
    return state.addPdfBook(
      sourcePath: source.path,
      title: name,
      collection: BookCollection.library,
    );
  }

  test('الكتاب يُرفع ثم يمكن إزالته من الجهاز وتنزيله', () async {
    final store = _Store();
    final state = await start(store);
    final id = (await addBook(state)).id;
    await state.syncNow();
    await _settle();

    expect(store.files.keys, ['users/u/pdfs/$id.pdf']);
    expect(state.pdfState(state.findBook(id)!), PdfFileState.synced);
    expect(state.findBook(id)!.fileSize, 3);

    await state.removeLocalPdf(id);
    expect(state.pdfState(state.findBook(id)!), PdfFileState.cloudOnly);

    expect(await state.downloadPdf(id), isTrue);
    expect(File(state.findBook(id)!.pdfPath!).readAsBytesSync(), [1, 2, 3]);
    final saved = await LocalStorageService().loadSnapshot();
    expect(saved.books.single.cloudPath, 'users/u/pdfs/$id.pdf');
  });

  test('على بيانات الهاتف لا يرفع تلقائياً إلا إذا سُمح', () async {
    final store = _Store();
    final state = await start(store, network: 'mobile');
    final id = (await addBook(state)).id;
    await state.syncNow();
    await _settle();
    expect(store.files, isEmpty);
    expect(state.pdfState(state.findBook(id)!), PdfFileState.notUploaded);

    await state.setPdfSyncOptions(wifiOnly: false);
    await _settle();
    expect(store.files, hasLength(1));
  });

  test('الفشل يظهر برسالة ولا يتكرر، والحذف ينتظر ثم يُنفّذ', () async {
    final store = _Store()..failure = 'غير مفعّل';
    final state = await start(store);
    final id = (await addBook(state)).id;
    await state.syncNow();
    await _settle();
    await state.syncNow();
    await _settle();
    expect(store.uploadAttempts, 1);
    expect(state.transferError(id), 'غير مفعّل');

    store.failure = null;
    expect(await state.uploadPdf(id), isTrue);
    store.failure = 'انقطع';
    await state.deleteBook(id);
    await _settle();
    expect(store.files, hasLength(1));

    store.failure = null;
    await state.syncNow();
    await _settle();
    expect(store.files, isEmpty);
  });

  test('الدمج لا يضيّع رابط الملف ولو كانت النسخة المحلية أحدث', () {
    BookModel book(DateTime at, {String? cloudPath, String? pdfPath}) =>
        BookModel(
          id: 'b',
          title: 't',
          author: '',
          type: BookType.pdf,
          collection: BookCollection.library,
          createdAt: at,
          updatedAt: at,
          cloudPath: cloudPath,
          pdfPath: pdfPath,
        );
    final local = LocalSnapshot.fromJson({
      'books': [book(DateTime(2026, 2), pdfPath: '/x.pdf').toJson()],
    });
    final merged = CloudSyncService.mergeSnapshots(
      local,
      remoteBooks: [
        book(DateTime(2026, 1), cloudPath: 'users/u/pdfs/b.pdf')
            .toJson(includeLocalPath: false),
      ],
    ).books.single;
    expect(merged.cloudPath, 'users/u/pdfs/b.pdf');
    expect(merged.pdfPath, '/x.pdf');
  });
}
