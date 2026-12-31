import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../features/design/design_project.dart';
import '../../features/design/design_renderer.dart';
import '../../features/design/design_templates.dart';
import '../../features/writing/embeds.dart';
import '../../features/writing/writing_features.dart';
import '../../features/writing/writing_fonts.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';
import '../writing/table_editor.dart';
import 'design_canvas.dart';
import 'design_export_sheet.dart';
import 'design_widgets.dart';
import 'image_adjust_screen.dart';
import 'text_element_editor.dart';

/// محرر التصميم: صفحات وعناصر، مع حفظ تلقائي وتراجع وإعادة
class DesignEditorScreen extends StatefulWidget {
  const DesignEditorScreen({super.key, required this.designId});

  final String designId;

  @override
  State<DesignEditorScreen> createState() => _DesignEditorScreenState();
}

class _DesignEditorScreenState extends State<DesignEditorScreen>
    with WidgetsBindingObserver {
  static const _saveDelay = Duration(milliseconds: 600);
  static const _undoLimit = 100;

  late final AppState _app;
  late DesignProject _project;
  late final DesignRenderer _renderer;
  final List<String> _undo = [];
  final List<String> _redo = [];
  late String _current;

  int _page = 0;
  String? _selectedId;
  double _zoom = 1;
  Offset _pan = Offset.zero;
  bool _readOnly = false;
  bool _closing = false;
  bool _dirty = false;
  int _version = 0;
  Map<String, dynamic>? _copiedStyle;
  Timer? _debounce;
  Timer? _positionDebounce;

  DesignPage get _currentPage => _project.pages[_page];

  DesignElement? get _selected {
    for (final e in _currentPage.elements) {
      if (e.id == _selectedId) return e;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _app = context.read<AppState>();
    _project = _app.findDesign(widget.designId)!;
    _renderer = DesignRenderer(_app.writingDir);
    _current = jsonEncode(_project.toJson());
    final position = _app.designPosition(widget.designId);
    double read(String key, double base) =>
        (position[key] as num?)?.toDouble() ?? base;
    _page = read('page', 0).toInt().clamp(0, _project.pages.length - 1);
    _zoom = read('zoom', 1);
    _pan = Offset(read('panX', 0), read('panY', 0));
    _readOnly = position['readOnly'] == true;
    _prepare();
    unawaited(_savePosition());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _positionDebounce?.cancel();
    _renderer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    unawaited(_flush());
    unawaited(_savePosition());
  }

  /// يجهّز كل الصفحات (للمصغّرات) ثم يعيد الرسم
  Future<void> _prepare() async {
    await _renderer.prepare(_currentPage);
    if (mounted) setState(() => _version++);
    for (final page in List.of(_project.pages)) {
      await _renderer.prepare(page);
      if (!mounted) return;
    }
    setState(() => _version++);
  }

  /// بعد كل تعديل: خطوة تراجع، ثم حفظ
  void _commit() {
    final next = jsonEncode(_project.toJson());
    if (next == _current) return;
    _undo.add(_current);
    if (_undo.length > _undoLimit) _undo.removeAt(0);
    _redo.clear();
    _current = next;
    _changed();
  }

  void _changed() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(_saveDelay, _flush);
    setState(() => _version++);
    _prepare();
  }

  void _step(List<String> from, List<String> to) {
    if (from.isEmpty) return;
    to.add(_current);
    _current = from.removeLast();
    _project = DesignProject.fromJson(
      jsonDecode(_current) as Map<String, dynamic>,
    );
    _page = _page.clamp(0, _project.pages.length - 1);
    _changed();
  }

  Future<void> _flush() async {
    _debounce?.cancel();
    if (!_dirty) return;
    _dirty = false;
    await _app.saveDesign(_project);
  }

  Future<void> _savePosition() => _app.saveDesignSession(
        openId: _closing ? null : widget.designId,
        designId: widget.designId,
        position: {
          'page': _page,
          'zoom': _zoom,
          'panX': _pan.dx,
          'panY': _pan.dy,
          'readOnly': _readOnly,
        },
      );

  void _markPosition() {
    _positionDebounce?.cancel();
    _positionDebounce = Timer(_saveDelay, _savePosition);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    final navigator = Navigator.of(context);
    _positionDebounce?.cancel();
    await _flush();
    await _savePosition();
    navigator.pop();
  }

  void _goToPage(int index) {
    setState(() {
      _page = index.clamp(0, _project.pages.length - 1);
      _selectedId = null;
      _pan = Offset.zero;
    });
    _markPosition();
  }

  void _openLink(String url) {
    if (url.startsWith('page:')) {
      final index = _project.pages.indexWhere((p) => p.id == url.substring(5));
      if (index != -1) _goToPage(index);
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null) unawaited(launchUrl(uri).then((_) {}, onError: (_) {}));
  }

  List<String> get _brand => _app.brandKit.colors;

  // ============== الإضافة ==============

  void _add(DesignElement element) {
    _currentPage.elements.add(element);
    _selectedId = element.id;
    _commit();
  }

  /// إطار في وسط الصفحة داخل الهوامش
  Rect _slot(double width, double height) {
    final w = width.clamp(20.0, _project.width - _project.margin * 2);
    return Rect.fromLTWH(
      (_project.width - w) / 2,
      (_project.height - height) / 2,
      w,
      height,
    );
  }

  Future<void> _addMenu() async {
    final kind = await pickOption<String>(context, 'إضافة عنصر', const {
      'text': 'نص',
      'image': 'صورة من الجهاز',
      'shape': 'شكل أو زخرفة',
      'table': 'جدول',
    });
    if (kind == null || !mounted) return;
    switch (kind) {
      case 'text':
        _add(
          textElement(
            _slot(_project.width, 80),
            paragraph('اكتب هنا', _app.brandKit, size: 20),
          ),
        );
      case 'image':
        final messenger = ScaffoldMessenger.of(context);
        try {
          final picked = await FilePicker.pickFile(type: FileType.image);
          if (picked?.path == null) return;
          final name = await _app.importWritingImage(picked!.path!);
          if (!mounted) return;
          final r = _slot(220, 220);
          _add(DesignElement(
            type: ElementType.image,
            x: r.left,
            y: r.top,
            w: r.width,
            h: r.height,
            props: {'file': name},
          ));
        } catch (_) {
          messenger.showSnackBar(
            const SnackBar(content: Text('تعذّر إدراج الصورة.')),
          );
        }
      case 'shape':
        final shape = await pickOption(context, 'الأشكال', designShapes);
        if (shape == null) return;
        final flat = shape == 'line' || shape == 'ornament';
        _add(shapeElement(
          _slot(flat ? 240 : 120, flat ? 24 : 120),
          shape,
          _brand[0],
        ));
      case 'table':
        final table = await Navigator.of(context).push<TableData>(
          MaterialPageRoute(
            builder: (_) => TableEditorScreen(table: TableData.blank(3, 3)),
          ),
        );
        if (table == null) return;
        final r = _slot(_project.width, table.rows.length * 30);
        _add(DesignElement(
          type: ElementType.table,
          x: r.left,
          y: r.top,
          w: r.width,
          h: r.height,
          props: {'data': table.data},
        ));
    }
  }

  // ============== العنصر المحدد ==============

  Future<void> _edit(DesignElement e) async {
    if (e.locked) return;
    final navigator = Navigator.of(context);
    switch (e.type) {
      case ElementType.text:
        final ops = await navigator.push<List<dynamic>>(
          MaterialPageRoute(
            builder: (_) =>
                TextElementEditor(ops: (e.props['ops'] as List?) ?? const []),
          ),
        );
        if (ops == null) return;
        e.props['ops'] = ops;
      case ElementType.table:
        final table = await navigator.push<TableData>(
          MaterialPageRoute(
            builder: (_) =>
                TableEditorScreen(table: TableData.parse(e.props['data'])),
          ),
        );
        if (table == null) return;
        e.props['data'] = table.data;
      case ElementType.image:
        final props = await navigator.push<Map<String, dynamic>>(
          MaterialPageRoute(
            builder: (_) =>
                ImageAdjustScreen(element: e, renderer: _renderer),
          ),
        );
        if (props == null) return;
        e.props = props;
      case ElementType.shape:
        final color = await pickColor(context, brand: _brand, allowNone: false);
        if (color == null) return;
        e.props['color'] = color;
    }
    if (mounted) _commit();
  }

  static const _styleKeys = [
    'fill', 'stroke', 'strokeWidth', 'radius', 'shadow', 'color', 'outline', //
  ];

  Future<void> _appearance(DesignElement e) async {
    final choice = await pickOption<String>(context, 'المظهر', {
      if (e.type == ElementType.text) ...{
        'fill': 'لون خلفية الإطار',
        'shadow': e.props['shadow'] == true ? 'إزالة ظل النص' : 'ظل للنص',
        'radius': 'تدوير زوايا الإطار',
      },
      if (e.type == ElementType.shape) ...{
        'color': 'اللون',
        'outline': e.props['outline'] == true ? 'تعبئة الشكل' : 'حدود فقط',
      },
      if (e.type != ElementType.image) 'stroke': 'لون الحدود',
      if (e.type != ElementType.image) 'strokeWidth': 'سُمك الحدود',
      'opacity': 'الشفافية',
    });
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'shadow' || 'outline':
        e.props[choice] = e.props[choice] != true;
      case 'fill' || 'stroke' || 'color':
        final color = await pickColor(context,
            brand: _brand, allowNone: choice != 'color');
        if (color == null) return;
        color.isEmpty ? e.props.remove(choice) : e.props[choice] = color;
      case 'radius':
        final v = await pickOption(context, 'الزوايا',
            const {0: 'حادّة', 8: 'خفيفة', 18: 'مدوّرة', 40: 'شديدة التدوير'});
        if (v == null) return;
        e.props['radius'] = v;
      case 'strokeWidth':
        final v = await pickOption(context, 'السُمك',
            {0.8: 'رفيع', 1.5: 'متوسط', 3.0: 'عريض', 6.0: 'عريض جداً'});
        if (v == null) return;
        e.props['strokeWidth'] = v;
      case 'opacity':
        final v = await pickOption(context, 'الشفافية', {
          1.0: 'معتم',
          .75: '75٪',
          .5: '50٪',
          .25: '25٪',
          .1: '10٪',
        });
        if (v == null) return;
        e.opacity = v;
    }
    if (mounted) _commit();
  }

  void _paintStyle(DesignElement e) {
    final copied = _copiedStyle;
    if (copied == null) {
      setState(() => _copiedStyle = {
            'opacity': e.opacity,
            for (final k in _styleKeys)
              if (e.props[k] != null) k: e.props[k],
          });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نُسخ المظهر: حدّد عنصراً آخر واضغط الأداة ثانية.'),
        ),
      );
      return;
    }
    e.opacity = copied['opacity'] as double;
    for (final k in _styleKeys) {
      copied.containsKey(k) ? e.props[k] = copied[k] : e.props.remove(k);
    }
    _copiedStyle = null;
    _commit();
  }

  Future<void> _link(DesignElement e) async {
    final choice = await pickOption<String>(context, 'رابط العنصر', {
      '': 'بلا رابط',
      'url': 'رابط خارجي أو مسار ملف...',
      for (var i = 0; i < _project.pages.length; i++)
        'page:${_project.pages[i].id}': 'الصفحة ${i + 1}',
    });
    if (choice == null || !mounted) return;
    var link = choice;
    if (choice == 'url') {
      final url = await askText(context, 'الرابط', initial: e.link);
      if (url == null) return;
      link = url;
    }
    e.link = link;
    _commit();
  }

  Future<void> _comment({DesignElement? element}) async {
    final text = await askText(
      context,
      element == null ? 'ملاحظة على الصفحة' : 'ملاحظة على العنصر',
      initial: element?.comment ?? _currentPage.comment,
      lines: 3,
    );
    if (text == null) return;
    element == null ? _currentPage.comment = text : element.comment = text;
    _commit();
  }

  Future<void> _deleteElement(DesignElement e) async {
    final ok = await confirmAction(
      context,
      title: 'حذف العنصر',
      message: 'سيُحذف العنصر المحدد من الصفحة.',
    );
    if (!ok || !mounted) return;
    _currentPage.elements.remove(e);
    _selectedId = null;
    _commit();
  }

  void _duplicate(DesignElement e) => _add(
        e.duplicate()
          ..x = e.x + 12
          ..y = e.y + 12
          ..locked = false,
      );

  void _reorder(DesignElement e, {required bool front}) {
    _currentPage.elements.remove(e);
    front
        ? _currentPage.elements.add(e)
        : _currentPage.elements.insert(0, e);
    _commit();
  }

  // ============== الصفحات ==============

  Future<void> _addPage() async {
    var kind = 'blank';
    if (_app.hasFeature(WritingFeature.templates)) {
      final chosen = await pickOption(context, 'صفحة جديدة', pageTemplates);
      if (chosen == null) return;
      kind = chosen;
    }
    _project.pages.insert(
      _page + 1,
      buildTemplate(kind, _project, _app.brandKit),
    );
    _page++;
    _selectedId = null;
    _commit();
  }

  Future<void> _pageMenu() async {
    final choice = await pickOption<String>(context, 'الصفحة ${_page + 1}', {
      'duplicate': 'تكرار الصفحة',
      'background': 'لون الخلفية',
      'gradient': 'تدرج الخلفية',
      'pattern': 'نقش الخلفية',
      'number': _currentPage.noNumber ? 'ترقيم هذه الصفحة' : 'استثناؤها من الترقيم',
      'comment': 'ملاحظة على الصفحة',
      if (_project.pages.length > 1) 'delete': 'حذف الصفحة',
    });
    if (choice == null || !mounted) return;
    final background = _currentPage.background;
    switch (choice) {
      case 'duplicate':
        _project.pages.insert(_page + 1, _currentPage.duplicate());
        _page++;
        _selectedId = null;
      case 'background' || 'gradient':
        final key = choice == 'background' ? 'color' : 'color2';
        final color = await pickColor(context,
            brand: _brand, allowNone: key == 'color2');
        if (color == null) return;
        color.isEmpty ? background.remove(key) : background[key] = color;
      case 'pattern':
        final v = await pickOption(context, 'النقش', const {
          '': 'بلا نقش',
          'dots': 'نقاط',
          'lattice': 'شبكة',
          'stars': 'نجوم ثمانية',
        });
        if (v == null || !mounted) return;
        if (v.isEmpty) {
          background.remove('pattern');
          break;
        }
        final opacity = await pickOption(context, 'ظهور النقش',
            {0.08: 'خافت', 0.18: 'متوسط', 0.35: 'واضح'});
        if (opacity == null) return;
        background['pattern'] = v;
        background['patternOpacity'] = opacity;
      case 'number':
        _currentPage.noNumber = !_currentPage.noNumber;
      case 'comment':
        await _comment();
        return;
      case 'delete':
        final ok = await confirmAction(
          context,
          title: 'حذف الصفحة',
          message: 'ستُحذف الصفحة ${_page + 1} بما فيها.',
        );
        if (!ok) return;
        _project.pages.removeAt(_page);
        _page = _page.clamp(0, _project.pages.length - 1);
        _selectedId = null;
    }
    if (mounted) _commit();
  }

  void _movePage(int from, int to) {
    final current = _currentPage;
    _project.pages.insert(to, _project.pages.removeAt(from));
    _page = _project.pages.indexOf(current);
    _commit();
  }

  // ============== إعدادات المشروع ==============

  Future<void> _settings() async {
    final title = TextEditingController(text: _project.title);
    final width = TextEditingController(text: '${_project.width.round()}');
    final height = TextEditingController(text: '${_project.height.round()}');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setSheet) {
              final kit = _app.brandKit;
              void margin(double delta) => setSheet(
                    () => _project.margin =
                        (_project.margin + delta).clamp(0, 120),
                  );
              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(12),
                children: [
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in designSizes.entries)
                        ActionChip(
                          label: Text(s.key),
                          onPressed: () {
                            width.text = '${s.value.$1.round()}';
                            height.text = '${s.value.$2.round()}';
                          },
                        ),
                      ActionChip(
                        label: const Text('تبديل الاتجاه'),
                        onPressed: () {
                          final w = width.text;
                          width.text = height.text;
                          height.text = w;
                        },
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (final (c, label) in [
                        (width, 'العرض (نقطة)'),
                        (height, 'الارتفاع (نقطة)'),
                      ])
                        Expanded(
                          child: TextField(
                            controller: c,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: label),
                          ),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text('الهوامش: ${_project.margin.round()}'),
                      ),
                      IconButton(
                        tooltip: 'إنقاص الهامش',
                        icon: const Icon(Icons.remove),
                        onPressed: () => margin(-6),
                      ),
                      IconButton(
                        tooltip: 'زيادة الهامش',
                        icon: const Icon(Icons.add),
                        onPressed: () => margin(6),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('ترقيم الصفحات'),
                    value: _project.pageNumbers,
                    onChanged: (v) => setSheet(() => _project.pageNumbers = v),
                  ),
                  if (_project.pageNumbers)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final n in numberPositions.entries)
                          ChoiceChip(
                            label: Text(n.value),
                            selected: _project.numberPosition == n.key,
                            onSelected: (_) => setSheet(
                              () => _project.numberPosition = n.key,
                            ),
                          ),
                      ],
                    ),
                  if (_app.hasFeature(WritingFeature.brandKit)) ...[
                    const ListTile(
                      title: Text('الهوية البصرية'),
                      subtitle: Text('للقوالب والعناصر الجديدة'),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, label) in const [
                          'الأساسي',
                          'المميِّز',
                          'الخلفية',
                        ].indexed)
                          ActionChip(
                            avatar: CircleAvatar(
                              backgroundColor: Color(
                                0xFF000000 |
                                    int.parse(
                                      kit.colors[i].substring(1),
                                      radix: 16,
                                    ),
                              ),
                            ),
                            label: Text(label),
                            onPressed: () async {
                              final color = await pickColor(
                                ctx,
                                brand: kit.colors,
                                allowNone: false,
                              );
                              if (color == null) return;
                              await _app.setBrandKit(
                                BrandKit(
                                  colors: [...kit.colors]..[i] = color,
                                  font: kit.font,
                                ),
                              );
                              setSheet(() {});
                            },
                          ),
                        for (final f in writingFonts.entries)
                          ChoiceChip(
                            label: Text(
                              f.value,
                              style: TextStyle(fontFamily: f.key),
                            ),
                            selected: kit.font == f.key,
                            onSelected: (_) async {
                              await _app.setBrandKit(
                                BrandKit(colors: kit.colors, font: f.key),
                              );
                              setSheet(() {});
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (title.text.trim().isNotEmpty) _project.title = title.text.trim();
    _project
      ..width =
          (double.tryParse(width.text) ?? _project.width).clamp(100, 2000)
      ..height =
          (double.tryParse(height.text) ?? _project.height).clamp(100, 2000);
    // تُحرَّر الحقول بعد انتهاء حركة الإغلاق
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      title.dispose();
      width.dispose();
      height.dispose();
    });
    _commit();
  }

  // ============== الواجهة ==============

  Widget _tool(IconData icon, String label, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21),
              Text(label, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );

  Widget _tools() {
    final e = _selected;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: e == null
            ? [
                _tool(Icons.add_box_outlined, 'إضافة', _addMenu),
                _tool(Icons.wallpaper_outlined, 'الصفحة', _pageMenu),
                _tool(Icons.tune_rounded, 'إعدادات', _settings),
              ]
            : [
                if (!e.locked) ...[
                  _tool(Icons.edit_outlined, 'تحرير', () => _edit(e)),
                  _tool(Icons.palette_outlined, 'المظهر', () => _appearance(e)),
                  _tool(Icons.copy_rounded, 'تكرار', () => _duplicate(e)),
                  _tool(Icons.flip_to_front_rounded, 'للأمام',
                      () => _reorder(e, front: true)),
                  _tool(Icons.flip_to_back_rounded, 'للخلف',
                      () => _reorder(e, front: false)),
                  _tool(Icons.link_rounded, 'رابط', () => _link(e)),
                  _tool(Icons.comment_outlined, 'ملاحظة',
                      () => _comment(element: e)),
                  _tool(Icons.format_paint_outlined, 'نسخ المظهر',
                      () => _paintStyle(e)),
                  _tool(Icons.delete_outline_rounded, 'حذف',
                      () => _deleteElement(e)),
                ],
                _tool(
                  e.locked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  e.locked ? 'فك القفل' : 'قفل',
                  () {
                    e.locked = !e.locked;
                    _commit();
                  },
                ),
              ],
      ),
    );
  }

  Widget _pageStrip() => SizedBox(
        height: 84,
        child: Row(
          children: [
            Expanded(
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                itemCount: _project.pages.length,
                onReorderItem: _movePage,
                itemBuilder: (_, i) {
                  final item = Padding(
                    padding: const EdgeInsets.all(4),
                    child: InkWell(
                      onTap: () => _goToPage(i),
                      child: Column(
                        children: [
                          Expanded(
                            child: AspectRatio(
                              aspectRatio: _project.width / _project.height,
                              child: DecoratedBox(
                                position: DecorationPosition.foreground,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: i == _page
                                        ? AppConstants.primaryColor
                                        : AppConstants.mutedInkColor,
                                    width: i == _page ? 2.5 : 0.5,
                                  ),
                                ),
                                child: CustomPaint(
                                  painter: _Thumbnail(
                                    _renderer,
                                    _project,
                                    i,
                                    _version,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Text('${i + 1}', style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  );
                  return _readOnly
                      ? KeyedSubtree(
                          key: ValueKey(_project.pages[i].id), child: item)
                      : ReorderableDelayedDragStartListener(
                          key: ValueKey(_project.pages[i].id),
                          index: i,
                          child: item,
                        );
                },
              ),
            ),
            if (!_readOnly)
              IconButton(
                tooltip: 'صفحة جديدة',
                icon: const Icon(Icons.note_add_outlined),
                onPressed: _addPage,
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _close,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_project.title, style: const TextStyle(fontSize: 16)),
              Text(
                app.designStatus(widget.designId),
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
          actions: [
            if (!_readOnly) ...[
              IconButton(
                tooltip: 'تراجع',
                icon: const Icon(Icons.undo_rounded),
                onPressed: _undo.isEmpty ? null : () => _step(_undo, _redo),
              ),
              IconButton(
                tooltip: 'إعادة',
                icon: const Icon(Icons.redo_rounded),
                onPressed: _redo.isEmpty ? null : () => _step(_redo, _undo),
              ),
            ],
            IconButton(
              tooltip: _readOnly ? 'وضع التحرير' : 'وضع القراءة',
              icon: Icon(
                _readOnly ? Icons.edit_outlined : Icons.menu_book_outlined,
              ),
              onPressed: () {
                setState(() {
                  _readOnly = !_readOnly;
                  _selectedId = null;
                });
                _markPosition();
              },
            ),
            IconButton(
              tooltip: 'ملاءمة الصفحة',
              icon: const Icon(Icons.fit_screen_outlined),
              onPressed: () {
                setState(() {
                  _zoom = 1;
                  _pan = Offset.zero;
                });
                _markPosition();
              },
            ),
            IconButton(
              tooltip: 'تصدير',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () async {
                await _flush();
                if (context.mounted) await exportDesign(context, _project);
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: DesignCanvas(
                  project: _project,
                  pageIndex: _page,
                  renderer: _renderer,
                  version: _version,
                  selectedId: _selectedId,
                  zoom: _zoom,
                  pan: _pan,
                  readOnly: _readOnly,
                  snap: app.hasFeature(WritingFeature.snapGuides),
                  onSelect: (id) => setState(() => _selectedId = id),
                  onActivate: _edit,
                  onView: (zoom, pan) {
                    setState(() {
                      _zoom = zoom;
                      _pan = pan;
                    });
                    _markPosition();
                  },
                  onCommit: _commit,
                  onLink: _openLink,
                ),
              ),
              if (!_readOnly) _tools(),
              _pageStrip(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends CustomPainter {
  _Thumbnail(this.renderer, this.project, this.index, this.version);

  final DesignRenderer renderer;
  final DesignProject project;
  final int index;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / project.width);
    renderer.paintPage(canvas, project, index);
  }

  @override
  bool shouldRepaint(_Thumbnail old) =>
      old.version != version || old.index != index || old.project != project;
}
