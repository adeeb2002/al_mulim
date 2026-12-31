import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../core/constants/app_constants.dart';
import '../../features/writing/writing_features.dart';
import '../../features/writing/writing_fonts.dart';

const _textColors = <String>[
  '#1A2220', '#B9382C', '#1B5E4A', '#23476B', '#6B2D3E', '#B58A3A', '#6A1B9A',
];
const _highlightColors = <String>[
  '#FFF59D', '#C8E6C9', '#BBDEFB', '#F8BBD0', '#FFE0B2', '#E1BEE7',
];

/// شريط أدوات المحرر. تنسيق الحروف يقع على التحديد وحده (أو على ما يُكتب
/// بعد المؤشر إن لم يُحدَّد شيء)، وتنسيق الفقرة على فقرات التحديد وحدها.
class EditorToolbar extends StatefulWidget {
  const EditorToolbar({
    super.key,
    required this.controller,
    required this.has,
    required this.onFind,
    required this.onInsertImage,
    required this.onInsertEmbed,
    required this.onLink,
    required this.onInsertTable,
    required this.onBookmark,
    required this.onComments,
  });

  final QuillController controller;
  final bool Function(WritingFeature) has;
  final VoidCallback onFind;
  final VoidCallback onInsertImage;
  final void Function(String type) onInsertEmbed;
  final VoidCallback onLink;
  final VoidCallback onInsertTable;
  final VoidCallback onBookmark;
  final VoidCallback onComments;

  @override
  State<EditorToolbar> createState() => _EditorToolbarState();
}

class _EditorToolbarState extends State<EditorToolbar> {
  /// التنسيق المنسوخ بناسخ التنسيق
  List<Attribute>? _copied;

  QuillController get _c => widget.controller;

  Map<String, Attribute> get _style => _c.getSelectionStyle().attributes;

  bool _isOn(Attribute a) => _style[a.key]?.value == a.value;

  void _toggle(Attribute a) =>
      _c.formatSelection(_isOn(a) ? Attribute.clone(a, null) : a);

  void _set(String key, Object? value) {
    final base = Attribute.fromKeyValue(key, value);
    if (base != null) _c.formatSelection(base);
  }

  Widget _button(
    IconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    bool active = false,
  }) =>
      IconButton(
        icon: Icon(icon, size: 21),
        tooltip: tooltip,
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          backgroundColor: active ? AppConstants.primaryLight : null,
          foregroundColor:
              active ? AppConstants.primaryColor : AppConstants.inkColor,
        ),
      );

  Widget _menu<T>(
    IconData icon,
    String tooltip,
    Map<T, Widget> items,
    void Function(T) onSelected,
  ) =>
      PopupMenuButton<T>(
        icon: Icon(icon, size: 21, color: AppConstants.inkColor),
        tooltip: tooltip,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final e in items.entries)
            PopupMenuItem<T>(value: e.key, child: e.value),
        ],
      );

  Widget _colorMenu(IconData icon, String tooltip, String key, List<String> all) =>
      _menu<String>(
        icon,
        tooltip,
        {
          '': const Text('بلا لون'),
          for (final hex in all)
            hex: Container(
              height: 24,
              color: Color(
                0xFF000000 | int.parse(hex.substring(1), radix: 16),
              ),
            ),
        },
        (hex) => _set(key, hex.isEmpty ? null : hex),
      );

  /// يكبّر كل مقطع محدد نسبةً إلى حجمه هو
  void _resize(int delta) {
    int next(Object? size, Object? header) {
      final current = double.tryParse('$size')?.round() ??
          const {1: 24, 2: 20, 3: 18}[header] ??
          16;
      return (current + delta).clamp(8, 72);
    }

    final selection = _c.selection;
    final header = _style[Attribute.header.key]?.value;
    if (selection.isCollapsed) {
      _set('size', '${next(_style['size']?.value, header)}');
      return;
    }
    var offset = selection.start;
    final slice =
        _c.document.toDelta().slice(selection.start, selection.end).toList();
    for (final op in slice) {
      final length = op.length ?? 0;
      _c.formatText(
        offset,
        length,
        Attribute.fromKeyValue(
          'size',
          '${next(op.attributes?['size'], header)}',
        ),
      );
      offset += length;
    }
  }

  void _paintFormat() {
    final copied = _copied;
    if (copied == null) {
      setState(() {
        _copied = [
          for (final a in _style.values)
            if (a.scope == AttributeScope.inline) a,
        ];
      });
      _notice('نُسخ التنسيق: حدّد النص المطلوب ثم اضغط الأداة ثانية.');
      return;
    }
    if (_c.selection.isCollapsed) {
      _notice('أُلغي ناسخ التنسيق.');
    } else {
      _clearInline();
      for (final a in copied) {
        _c.formatSelection(a);
      }
    }
    setState(() => _copied = null);
  }

  void _notice(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _clearInline() {
    final present = <String, Attribute>{
      for (final style in _c.getAllSelectionStyles()) ...style.attributes,
    };
    for (final a in present.values) {
      if (a.scope == AttributeScope.inline) {
        _c.formatSelection(Attribute.clone(a, null));
      }
    }
  }

  void _clearAll() {
    final present = <String, Attribute>{
      for (final style in _c.getAllSelectionStyles()) ...style.attributes,
    };
    for (final a in present.values) {
      _c.formatSelection(Attribute.clone(a, null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final has = widget.has;
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            _button(Icons.undo_rounded, 'تراجع', _c.hasUndo ? _c.undo : null),
            _button(Icons.redo_rounded, 'إعادة', _c.hasRedo ? _c.redo : null),
            if (has(WritingFeature.fontFamily))
              _menu<String>(
                Icons.font_download_outlined,
                'الخط',
                {
                  for (final f in writingFonts.entries)
                    f.key: Text(f.value, style: TextStyle(fontFamily: f.key)),
                },
                (family) => _set('font', family),
              ),
            if (has(WritingFeature.fontSize)) ...[
              _button(Icons.text_decrease_rounded, 'تصغير الخط', () => _resize(-2)),
              _button(Icons.text_increase_rounded, 'تكبير الخط', () => _resize(2)),
            ],
            if (has(WritingFeature.textStyles))
              for (final (icon, tip, attr) in [
                (Icons.format_bold_rounded, 'غامق', Attribute.bold),
                (Icons.format_italic_rounded, 'مائل', Attribute.italic),
                (Icons.format_underlined_rounded, 'تسطير', Attribute.underline),
                (Icons.strikethrough_s_rounded, 'يتوسطه خط', Attribute.strikeThrough),
              ])
                _button(icon, tip, () => _toggle(attr), active: _isOn(attr)),
            if (has(WritingFeature.colors)) ...[
              _colorMenu(Icons.format_color_text_rounded, 'لون النص', 'color', _textColors),
              _colorMenu(Icons.border_color_rounded, 'تظليل', 'background', _highlightColors),
            ],
            if (has(WritingFeature.formatPainter))
              _button(Icons.format_paint_outlined, 'ناسخ التنسيق', _paintFormat,
                  active: _copied != null),
            if (has(WritingFeature.clearFormat))
              _button(Icons.format_clear_rounded, 'مسح التنسيق', _clearAll),
            if (has(WritingFeature.headings))
              _menu<int>(
                Icons.title_rounded,
                'العناوين',
                const {
                  0: Text('نص عادي'),
                  1: Text('عنوان رئيس'),
                  2: Text('عنوان فرعي'),
                  3: Text('عنوان صغير'),
                },
                (level) => _set('header', level == 0 ? null : level),
              ),
            if (has(WritingFeature.alignment)) ...[
              // المحرر يعدّ البداية يميناً في العربية، و right هي النهاية (يسار)
              _button(Icons.format_align_right_rounded, 'محاذاة لليمين',
                  () => _set('align', null),
                  active: _style['align'] == null),
              for (final (icon, tip, attr) in [
                (Icons.format_align_center_rounded, 'توسيط', Attribute.centerAlignment),
                (Icons.format_align_left_rounded, 'محاذاة لليسار', Attribute.rightAlignment),
                (Icons.format_align_justify_rounded, 'ضبط', Attribute.justifyAlignment),
              ])
                _button(icon, tip, () => _c.formatSelection(attr), active: _isOn(attr)),
              _menu<double>(
                Icons.format_line_spacing_rounded,
                'تباعد أسطر الفقرة',
                {
                  0: const Text('حسب الصفحة'),
                  1.15: const Text('متقارب'),
                  1.5: const Text('سطر ونصف'),
                  2: const Text('مزدوج'),
                },
                (h) => _set('line-height', h == 0 ? null : h),
              ),
            ],
            if (has(WritingFeature.lists)) ...[
              _button(Icons.format_list_bulleted_rounded, 'قائمة نقطية',
                  () => _toggle(Attribute.ul), active: _isOn(Attribute.ul)),
              _button(Icons.format_list_numbered_rounded, 'قائمة رقمية',
                  () => _toggle(Attribute.ol), active: _isOn(Attribute.ol)),
              _button(Icons.format_indent_increase_rounded, 'زيادة المسافة البادئة',
                  () => _c.indentSelection(true)),
              _button(Icons.format_indent_decrease_rounded, 'إنقاص المسافة البادئة',
                  () => _c.indentSelection(false)),
            ],
            if (has(WritingFeature.links))
              _button(Icons.link_rounded, 'رابط', widget.onLink),
            if (has(WritingFeature.symbols))
              _menu<String>(
                Icons.auto_awesome_outlined,
                'عبارات ورموز',
                {
                  for (final s in writingPhrases)
                    s: Text(s, style: const TextStyle(fontFamilyFallback: writingFontFallback)),
                },
                (text) {
                  final at = _c.selection.start;
                  _c.replaceText(
                    at,
                    _c.selection.end - at,
                    text,
                    TextSelection.collapsed(offset: at + text.length),
                  );
                },
              ),
            if (has(WritingFeature.images))
              _button(Icons.image_outlined, 'إدراج صورة', widget.onInsertImage),
            if (has(WritingFeature.tables))
              _button(Icons.table_chart_outlined, 'إدراج جدول',
                  widget.onInsertTable),
            if (has(WritingFeature.bookmarks))
              _button(Icons.bookmark_add_outlined, 'إشارة مرجعية',
                  widget.onBookmark),
            if (has(WritingFeature.comments))
              _button(Icons.comment_outlined, 'التعليقات', widget.onComments),
            if (has(WritingFeature.dividers))
              _button(Icons.horizontal_rule_rounded, 'فاصل زخرفي',
                  () => widget.onInsertEmbed('divider')),
            if (has(WritingFeature.pageBreak))
              _button(Icons.insert_page_break_outlined, 'فاصل صفحة',
                  () => widget.onInsertEmbed('pagebreak')),
            if (has(WritingFeature.findReplace))
              _button(Icons.find_replace_rounded, 'بحث واستبدال', widget.onFind),
          ],
        ),
      ),
    );
  }
}
