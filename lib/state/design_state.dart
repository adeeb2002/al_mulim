part of 'app_state.dart';

/// مشاريع قسم «التصميم»
mixin DesignState on ChangeNotifier, WritingState {
  List<DesignProject> _designs = [];
  Map<String, dynamic> _designKit = {};

  List<DesignProject> get designs =>
      [..._designs]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// نسخة للتحرير: المخزَّن لا يتغير إلا بالحفظ
  DesignProject? findDesign(String id) {
    for (final d in _designs) {
      if (d.id == id) return d.clone();
    }
    return null;
  }

  Future<DesignProject> addDesign(DesignProject source) async {
    final now = DateTime.now();
    final project = DesignProject.fromJson({
      ...source.clone().toJson(),
      'id': _self._uuid.v4(),
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    });
    _designs = [project, ..._designs];
    await _self._persistAndScheduleSync();
    return project.clone();
  }

  Future<void> saveDesign(DesignProject project) async {
    final index = _designs.indexWhere((d) => d.id == project.id);
    if (index == -1) return;
    final next = project.clone()..updatedAt = _designs[index].updatedAt;
    if (jsonEncode(next.toJson()) == jsonEncode(_designs[index].toJson())) {
      return;
    }
    _designs[index] = next..updatedAt = DateTime.now();
    await _self._persistAndScheduleSync();
  }

  Future<void> deleteDesign(String id) async {
    _designs.removeWhere((d) => d.id == id);
    _self._deletedIds.add(id);
    await _self._persistAndScheduleSync();
  }

  String designStatus(String id) {
    final index = _designs.indexWhere((d) => d.id == id);
    if (index == -1) return '';
    if (!_self.isFirebaseConfigured || _self._user == null) {
      return 'محفوظ على الجهاز';
    }
    if (!_isPending(_designs[index].updatedAt)) return 'محفوظ سحابياً';
    return _documentsWaitingForWifi ? 'بانتظار الواي فاي' : 'بانتظار المزامنة';
  }

  // ============== استكمال آخر موضع ==============

  String? get openDesignId => _session['design'] as String?;
  bool get designTabOpen => _session['designTab'] == true;

  Map<String, dynamic> designPosition(String id) {
    final all = _session['designs'];
    final entry = all is Map ? all[id] : null;
    return entry is Map ? Map<String, dynamic>.from(entry) : const {};
  }

  Future<void> saveDesignSession({
    required String? openId,
    String? designId,
    Map<String, dynamic>? position,
  }) {
    final all = Map<String, dynamic>.from(_session['designs'] as Map? ?? {});
    if (designId != null && position != null) all[designId] = position;
    _session = {..._session, 'design': openId, 'designs': all};
    return _self._localStorage.saveWritingSession(_session);
  }

  Future<void> setDesignTab(bool value) {
    _session = {..._session, 'designTab': value};
    notifyListeners();
    return _self._localStorage.saveWritingSession(_session);
  }

  // ============== الهوية وأنماط النصوص ==============

  BrandKit get brandKit => BrandKit.fromJson(
        Map<String, dynamic>.from(_designKit['brand'] as Map? ?? {}),
      );

  Future<void> setBrandKit(BrandKit kit) =>
      _saveKit({..._designKit, 'brand': kit.toJson()});

  /// أنماط نصية محفوظة: الاسم ← تنسيق الحروف
  Map<String, Map<String, dynamic>> get textStylesKit => {
        for (final e in (_designKit['styles'] as Map? ?? {}).entries)
          '${e.key}': Map<String, dynamic>.from(e.value as Map),
      };

  Future<void> saveTextStyle(String name, Map<String, dynamic>? attributes) {
    final all = textStylesKit;
    attributes == null ? all.remove(name) : all[name] = attributes;
    return _saveKit({..._designKit, 'styles': all});
  }

  Future<void> _saveKit(Map<String, dynamic> kit) {
    _designKit = kit;
    notifyListeners();
    return _self._localStorage.saveDesignKit(kit);
  }
}
