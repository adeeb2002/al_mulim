part of 'app_state.dart';

/// حالة ملف PDF بالنسبة للجهاز والسحابة
enum PdfFileState {
  /// على الجهاز، ولا توجد سحابة (غير مسجّل أو كتاب نصي)
  localOnly,
  notUploaded,
  uploading,
  downloading,
  synced,
  cloudOnly,
  missing,
}

/// رفع ملفات PDF وتنزيلها وحذفها من السحابة
mixin PdfSync on ChangeNotifier {
  AppState get _app => this as AppState;

  final Map<String, double> _progress = {};
  final Set<String> _downloading = {};
  final Map<String, String> _errors = {};
  bool _uploadingQueue = false;

  bool _autoUpload = true;
  bool _wifiOnly = true;
  bool get pdfAutoUpload => _autoUpload;
  bool get pdfWifiOnly => _wifiOnly;

  bool get isPdfCloudReady => _app.isFirebaseConfigured && _app._user != null;

  double? transferProgress(String bookId) => _progress[bookId];
  String? transferError(String bookId) => _errors[bookId];

  /// أول عملية نقل جارية، لعرضها أعلى المكتبة
  ({BookModel book, double progress, bool downloading})? get activeTransfer {
    for (final entry in _progress.entries) {
      final book = _app.findBook(entry.key);
      if (book == null) continue;
      return (
        book: book,
        progress: entry.value,
        downloading: _downloading.contains(entry.key),
      );
    }
    return null;
  }

  bool hasLocalPdf(BookModel book) {
    final path = book.pdfPath;
    return path != null && path.isNotEmpty && File(path).existsSync();
  }

  bool _isInCloud(BookModel book) {
    final user = _app._user;
    return user != null &&
        book.cloudPath == PdfCloudStore.pathFor(user.uid, book.id);
  }

  PdfFileState pdfState(BookModel book) {
    if (_progress.containsKey(book.id)) {
      return _downloading.contains(book.id)
          ? PdfFileState.downloading
          : PdfFileState.uploading;
    }
    final local = hasLocalPdf(book);
    if (book.type != BookType.pdf || !isPdfCloudReady) {
      return local || book.type != BookType.pdf
          ? PdfFileState.localOnly
          : PdfFileState.missing;
    }
    if (_isInCloud(book)) {
      return local ? PdfFileState.synced : PdfFileState.cloudOnly;
    }
    return local ? PdfFileState.notUploaded : PdfFileState.missing;
  }

  Future<void> setPdfSyncOptions({bool? autoUpload, bool? wifiOnly}) async {
    _autoUpload = autoUpload ?? _autoUpload;
    _wifiOnly = wifiOnly ?? _wifiOnly;
    notifyListeners();
    await _app._localStorage.savePdfSyncOptions(
      autoUpload: _autoUpload,
      wifiOnly: _wifiOnly,
    );
    _errors.clear();
    await uploadPendingPdfs();
  }

  Future<bool> _networkAllowsUpload() async {
    if (!_wifiOnly) return true;
    try {
      final results = await _app._connectivityCheck();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }

  /// يرفع تباعاً ما لم يُرفع بعد. يتوقف عند أول فشل لأن سببه عام غالباً.
  Future<void> uploadPendingPdfs() async {
    if (_uploadingQueue || !_autoUpload || !isPdfCloudReady) return;
    _uploadingQueue = true;
    try {
      while (_autoUpload && isPdfCloudReady && await _networkAllowsUpload()) {
        final next = _app._books.where(
          (b) =>
              pdfState(b) == PdfFileState.notUploaded &&
              !_errors.containsKey(b.id),
        );
        if (next.isEmpty || !await uploadPdf(next.first.id)) break;
      }
    } finally {
      _uploadingQueue = false;
    }
  }

  Future<bool> uploadPdf(String bookId) async {
    final book = _app.findBook(bookId);
    final user = _app._user;
    if (book == null || user == null || !hasLocalPdf(book)) return false;
    if (_progress.containsKey(bookId)) return false;

    final file = File(book.pdfPath!);
    final size = await file.length();
    if (size >= PdfCloudStore.maxBytes) {
      _errors[bookId] = 'الملف أكبر من 200 ميغابايت، سيبقى على هذا الجهاز.';
      notifyListeners();
      return true; // لا يمنع رفع بقية الكتب
    }

    final path = PdfCloudStore.pathFor(user.uid, bookId);
    final ok = await _transfer(
      bookId,
      (onProgress) => _app._pdfStore.upload(path, file, onProgress),
    );
    if (!ok) return false;

    final index = _app._books.indexWhere((b) => b.id == bookId);
    if (index == -1) {
      // حُذف الكتاب أثناء الرفع
      await _queueCloudDelete(path);
      return true;
    }
    // لا نغيّر updatedAt حتى لا يتبدل ترتيب الرف
    _app._books[index] =
        _app._books[index].copyWith(cloudPath: path, fileSize: size);
    await _app._persistAndScheduleSync();
    return true;
  }

  Future<bool> downloadPdf(String bookId) async {
    final book = _app.findBook(bookId);
    if (book == null || !_isInCloud(book)) return false;
    if (_progress.containsKey(bookId)) return false;

    final destination = await _app._localStorage.pdfFileFor(bookId);
    _downloading.add(bookId);
    final ok = await _transfer(
      bookId,
      (onProgress) =>
          _app._pdfStore.download(book.cloudPath!, destination, onProgress),
    );
    _downloading.remove(bookId);

    final index = _app._books.indexWhere((b) => b.id == bookId);
    if (!ok || index == -1) {
      if (index == -1) await _app._localStorage.deletePdfFile(destination.path);
      notifyListeners();
      return false;
    }
    _app._books[index] =
        _app._books[index].copyWith(pdfPath: destination.path);
    await _app._persistAndScheduleSync();
    return true;
  }

  /// تحرير مساحة الجهاز مع بقاء الملف في السحابة
  Future<void> removeLocalPdf(String bookId) async {
    final index = _app._books.indexWhere((b) => b.id == bookId);
    if (index == -1 || !_isInCloud(_app._books[index])) return;
    final path = _app._books[index].pdfPath;
    _app._books[index] = _app._books[index].copyWith(clearPdfPath: true);
    await _app._persistAndScheduleSync();
    await _app._localStorage.deletePdfFile(path);
  }

  Future<bool> _transfer(
    String bookId,
    Future<void> Function(ProgressCallback) run,
  ) async {
    _errors.remove(bookId);
    _progress[bookId] = 0;
    notifyListeners();
    try {
      await run((value) {
        // تحديث الواجهة كل 1% يكفي
        if (value - (_progress[bookId] ?? 0) < 0.01 && value < 1) return;
        _progress[bookId] = value.clamp(0.0, 1.0);
        notifyListeners();
      });
      return true;
    } on PdfTransferException catch (e) {
      _errors[bookId] = e.message;
      return false;
    } catch (_) {
      _errors[bookId] = 'تعذّر نقل الملف.';
      return false;
    } finally {
      _progress.remove(bookId);
      notifyListeners();
    }
  }

  Future<void> _queueCloudDelete(String path) async {
    await _app._localStorage.setPendingPdfDeletes(
      {..._app._localStorage.pendingPdfDeletes, path}.toList(),
    );
    await _flushCloudDeletes();
  }

  /// حذف ما ينتظر الحذف من السحابة؛ ما يفشل يُعاد لاحقاً
  Future<void> _flushCloudDeletes() async {
    final user = _app._user;
    if (user == null || !_app.isFirebaseConfigured) return;
    final own = 'users/${user.uid}/';
    for (final path in _app._localStorage.pendingPdfDeletes) {
      if (!path.startsWith(own)) continue;
      try {
        await _app._pdfStore.delete(path);
      } catch (_) {
        continue;
      }
      await _app._localStorage.setPendingPdfDeletes(
        _app._localStorage.pendingPdfDeletes..remove(path),
      );
    }
  }

  /// بعد كل مزامنة ناجحة أو عودة الاتصال
  Future<void> _runPdfSync() async {
    await _flushCloudDeletes();
    await uploadPendingPdfs();
  }
}
