part of 'app_state.dart';

/// مستندات قسم «الكتابة» وميزاته وموضع الاستكمال
mixin WritingState on ChangeNotifier {
  AppState get _self => this as AppState;

  List<WritingDocument> _documents = [];
  List<WritingDocument> get documents =>
      [..._documents]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  WritingDocument? findDocument(String id) {
    for (final d in _documents) {
      if (d.id == id) return d;
    }
    return null;
  }

  Future<WritingDocument> addDocument({
    String title = '',
    List<dynamic>? ops,
    PageSetup setup = const PageSetup(),
    List<DocComment> comments = const [],
  }) async {
    final now = DateTime.now();
    final doc = WritingDocument(
      id: _self._uuid.v4(),
      title: title.trim().isEmpty ? 'مستند بلا عنوان' : title.trim(),
      ops: ops ??
          const [
            {'insert': '\n'}
          ],
      setup: setup,
      comments: comments,
      createdAt: now,
      updatedAt: now,
    );
    _documents = [doc, ..._documents];
    await _self._persistAndScheduleSync();
    return doc;
  }

  /// يحفظ فقط إن تغيّر شيء، فلا تغلب نسخةٌ لم تُعدَّل نسخةً أحدث من جهاز آخر
  Future<void> saveDocument(
    String id, {
    String? title,
    List<dynamic>? ops,
    PageSetup? setup,
    List<DocComment>? comments,
  }) async {
    final index = _documents.indexWhere((d) => d.id == id);
    if (index == -1) return;
    final current = _documents[index];
    final next = current.copyWith(
      title: title,
      ops: ops,
      setup: setup,
      comments: comments,
    );
    if (jsonEncode(next.toJson()) == jsonEncode(current.toJson())) return;
    _documents[index] = next.copyWith(updatedAt: DateTime.now());
    await _self._persistAndScheduleSync();
  }

  Future<void> deleteDocument(String id) async {
    _documents.removeWhere((d) => d.id == id);
    _self._deletedIds.add(id);
    await _self._persistAndScheduleSync();
  }

  /// حالة حفظ المستند كما تظهر للمستخدم
  String documentStatus(String id) {
    final doc = findDocument(id);
    if (doc == null) return '';
    if (!_self.isFirebaseConfigured || _self._user == null) {
      return 'محفوظ على الجهاز';
    }
    if (!_isDocumentPending(doc)) return 'محفوظ سحابياً';
    return _documentsWaitingForWifi ? 'بانتظار الواي فاي' : 'بانتظار المزامنة';
  }

  bool _isDocumentPending(WritingDocument doc) => _isPending(doc.updatedAt);

  bool _isPending(DateTime updatedAt) {
    final synced = _documentsSyncedAt;
    return synced == null || updatedAt.isAfter(synced);
  }

  // ============== المزامنة عبر الواي فاي فقط ==============

  bool _documentsWifiOnly = false;
  bool _documentsWaitingForWifi = false;
  DateTime? _documentsSyncedAt;
  bool get documentsWifiOnly => _documentsWifiOnly;

  Future<void> setDocumentsWifiOnly(bool value) async {
    _documentsWifiOnly = value;
    notifyListeners();
    await _self._localStorage.setDocumentsWifiOnly(value);
    if (!value) await _self.syncNow();
  }

  /// هل تُرفع المستندات في هذه المزامنة؟
  Future<bool> _mayUploadDocuments() async {
    if (!_documentsWifiOnly) return true;
    try {
      final results = await _self._connectivityCheck();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }

  Directory get writingDir => _self._localStorage.writingDir;

  Future<String> importWritingImage(String sourcePath) =>
      _self._localStorage.importWritingImage(sourcePath, _self._uuid.v4());

  // ============== ميزات القسم ==============

  Set<String> _disabledFeatures = {};

  bool hasFeature(WritingFeature f) => !_disabledFeatures.contains(f.name);

  Future<void> setFeature(WritingFeature f, bool enabled) async {
    enabled ? _disabledFeatures.remove(f.name) : _disabledFeatures.add(f.name);
    notifyListeners();
    await _self._localStorage.setDisabledWritingFeatures(
      _disabledFeatures.toList(),
    );
  }

  // ============== استكمال آخر موضع ==============

  Map<String, dynamic> _session = {};

  /// المستند المفتوح عند آخر إغلاق (null إن خرج المستخدم منه بنفسه)
  String? get openDocumentId => _session['open'] as String?;

  Map<String, dynamic> documentPosition(String id) {
    final all = _session['docs'];
    final entry = all is Map ? all[id] : null;
    return entry is Map ? Map<String, dynamic>.from(entry) : const {};
  }

  /// لا تُنبّه الواجهة: موضع التمرير يتغير باستمرار
  Future<void> saveWritingSession({
    required String? openId,
    String? documentId,
    Map<String, dynamic>? position,
  }) {
    final docs = Map<String, dynamic>.from(_session['docs'] as Map? ?? {});
    if (documentId != null && position != null) docs[documentId] = position;
    _session = {..._session, 'open': openId, 'docs': docs};
    return _self._localStorage.saveWritingSession(_session);
  }
}
