import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/studio_doc.dart';
import '../../widgets/controller_scope.dart';
import 'writing_theme.dart';

const _font = TextStyle(fontFamily: AppConstants.fontFamily, height: 1.6);
const boxKinds = ['فائدة', 'تنبيه', 'قاعدة', 'خلاصة'];

/// يدرج عنصراً مضمَّناً في موضع المؤشر، والمستقل منه على سطر وحده
void insertEmbed(
  QuillController controller,
  String type,
  String data, {
  bool block = true,
}) {
  final selection = controller.selection;
  var at = selection.start < 0 ? controller.document.length - 1 : selection.start;
  final length = selection.isValid ? selection.end - selection.start : 0;
  if (block && at > 0 && controller.document.toPlainText()[at - 1] != '\n') {
    controller.replaceText(at, 0, '\n', TextSelection.collapsed(offset: at + 1));
    at++;
  }
  controller.replaceText(
    at,
    length,
    Embeddable(type, data),
    TextSelection.collapsed(offset: at + 1),
  );
  if (block) {
    controller.replaceText(
      at + 1,
      0,
      '\n',
      TextSelection.collapsed(offset: at + 2),
    );
  }
}

/// نص متعدد الأسطر، ويُرجع null عند الإلغاء
Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  String? hint,
  int lines = 4,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [controller],
      child: AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: lines,
          style: _font.copyWith(fontSize: 16),
          decoration: InputDecoration(hintText: hint, hintMaxLines: 4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('حسناً'),
          ),
        ],
      ),
    ),
  );
}

/// محرر جدول تفاعلي: إضافة/حذف صفوف وأعمدة وتلوين صف العناوين والخلية
Future<String?> askTable(BuildContext context, [String? data]) async {
  Map<String, dynamic> decoded = {};
  if (data != null) {
    try {
      decoded = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {}
  }
  final rows = decoded.containsKey('rows')
      ? tableRows(decoded).map((r) => [...r]).toList()
      : [
          ['عنوان 1', 'عنوان 2'],
          ['', ''],
        ];
  int? headerColor = decoded['headerColor'] as int? ?? 0xFFE8F3EF;
  final cellControllers = <List<TextEditingController>>[
    for (final r in rows) [for (final c in r) TextEditingController(text: c)],
  ];

  void disposeAll() {
    for (final row in cellControllers) {
      for (final c in row) {
        c.dispose();
      }
    }
  }

  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final colCount = cellControllers.isEmpty
            ? 1
            : cellControllers.first.length;
        return AlertDialog(
          title: const Text('محرر الجدول'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('صف'),
                        onPressed: () => setState(() {
                          cellControllers.add([
                            for (var i = 0; i < colCount; i++)
                              TextEditingController(),
                          ]);
                        }),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.remove_rounded, size: 16),
                        label: const Text('صف'),
                        onPressed: cellControllers.length > 1
                            ? () => setState(() {
                                  final removed = cellControllers.removeLast();
                                  for (final c in removed) {
                                    c.dispose();
                                  }
                                })
                            : null,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('عمود'),
                        onPressed: () => setState(() {
                          for (final row in cellControllers) {
                            row.add(TextEditingController());
                          }
                        }),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.remove_rounded, size: 16),
                        label: const Text('عمود'),
                        onPressed: colCount > 1
                            ? () => setState(() {
                                  for (final row in cellControllers) {
                                    row.removeLast().dispose();
                                  }
                                })
                            : null,
                      ),
                      IconButton(
                        tooltip: 'لون صف العنوان',
                        icon: const Icon(Icons.format_color_fill_rounded, size: 18),
                        onPressed: () async {
                          final picked = await pickStudioColor(
                            ctx,
                            title: 'لون صف العنوان',
                            colors: studioHighlightColors,
                          );
                          if (picked != null) {
                            setState(() {
                              headerColor = picked == Colors.transparent
                                  ? null
                                  : picked.toARGB32();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Table(
                      defaultColumnWidth: const FixedColumnWidth(100),
                      border: TableBorder.all(color: AppConstants.borderColor),
                      children: [
                        for (var r = 0; r < cellControllers.length; r++)
                          TableRow(
                            decoration: r == 0 && headerColor != null
                                ? BoxDecoration(color: Color(headerColor!))
                                : null,
                            children: [
                              for (var c = 0; c < cellControllers[r].length; c++)
                                Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: TextField(
                                    controller: cellControllers[r][c],
                                    style: _font.copyWith(fontSize: 13),
                                    textAlign: TextAlign.center,
                                    decoration: const InputDecoration.collapsed(
                                      hintText: '…',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                final out = jsonEncode({
                  'rows': [
                    for (final row in cellControllers)
                      [for (final c in row) c.text.trim()],
                  ],
                  if (headerColor != null) 'headerColor': headerColor,
                });
                Navigator.pop(ctx, out);
              },
              child: const Text('حفظ الجدول'),
            ),
          ],
        );
      },
    ),
  );
  disposeAll();
  return result;
}

/// صورة من الجهاز بأبعادها الأصلية. تبقى على هذا الجهاز ولا تُزامَن.
Future<String?> pickFigure() async {
  final picked = await FilePicker.pickFile(type: FileType.image);
  final path = picked?.path;
  if (path == null) return null;
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  final image = await ui.ImageDescriptor.encoded(buffer);
  final data = jsonEncode({
    'path': path,
    'w': image.width,
    'h': image.height,
    'width': 0.75,
    'align': 'center',
  });
  image.dispose();
  buffer.dispose();
  return data;
}

/// عرض العنصر المستقل، للمحرر ولمعاينة الصفحات
Widget studioBlock(String type, Map<String, dynamic> data) {
  switch (type) {
    case 'table':
      final rows = tableRows(data);
      final columns = rows.fold(1, (n, r) => r.length > n ? r.length : n);
      final headerBg = data['headerColor'] as int?;
      return Table(
        border: TableBorder.all(color: AppConstants.borderColor),
        children: [
          for (var r = 0; r < rows.length; r++)
            TableRow(
              decoration: r == 0 && headerBg != null
                  ? BoxDecoration(color: Color(headerBg))
                  : null,
              children: [
                for (var i = 0; i < columns; i++)
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      i < rows[r].length ? rows[r][i] : '',
                      textAlign: TextAlign.center,
                      style: _font.copyWith(
                        color: AppConstants.inkColor,
                        fontWeight: r == 0 ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      );
    case 'link':
      final label = '${data['label'] ?? data['url'] ?? 'رابط'}';
      final url = '${data['url'] ?? ''}';
      final isBookmark = data['kind'] == 'bookmark';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppConstants.primaryLight.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppConstants.primaryColor.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isBookmark ? Icons.bookmark_outline_rounded : Icons.link_rounded,
              size: 16,
              color: AppConstants.primaryColor,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                url.isEmpty ? label : '$label — $url',
                style: _font.copyWith(
                  fontSize: 13.5,
                  color: AppConstants.primaryDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    case 'box':
      final warning = data['kind'] == 'تنبيه';
      final accent =
          warning ? AppConstants.goldAccent : AppConstants.primaryColor;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${data['kind']}: ',
                style: TextStyle(color: accent, fontWeight: FontWeight.w700),
              ),
              TextSpan(text: '${data['text']}'),
            ],
          ),
          style: _font.copyWith(fontSize: 16, color: AppConstants.inkColor),
        ),
      );
    case 'divider':
      final colorValue = data['color'] as int? ?? 0xFF1B5E4A;
      return VectorDivider(
        style: '${data['style'] ?? 'diamond'}',
        color: Color(colorValue),
      );
    case 'pageBreak':
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(child: Divider(thickness: 1, color: AppConstants.borderColor)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'فاصل صفحة',
                style: TextStyle(
                  fontFamily: AppConstants.fontFamily,
                  fontSize: 11.5,
                  color: AppConstants.mutedInkColor,
                ),
              ),
            ),
            Expanded(child: Divider(thickness: 1, color: AppConstants.borderColor)),
          ],
        ),
      );
    default:
      return Align(
        alignment: switch (data['align']) {
          'right' => Alignment.centerRight,
          'left' => Alignment.centerLeft,
          _ => Alignment.center,
        },
        child: FractionallySizedBox(
          widthFactor: (data['width'] as num).toDouble(),
          child: Image.file(
            File('${data['path']}'),
            errorBuilder: (_, _, _) =>
                const Text('الصورة غير متوفرة على هذا الجهاز'),
          ),
        ),
      );
  }
}

class _BlockBuilder extends EmbedBuilder {
  const _BlockBuilder(this.key);

  @override
  final String key;

  @override
  Widget build(BuildContext context, EmbedContext embed) {
    final controller = embed.controller;
    final offset = embed.node.documentOffset;
    final data = '${embed.node.value.data}';

    void replace(String next) => controller.replaceText(
          offset,
          1,
          Embeddable(key, next),
          TextSelection.collapsed(offset: offset + 1),
        );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showModalBottomSheet<void>(
        context: context,
        builder: (ctx) {
          final map = jsonDecode(data) as Map<String, dynamic>;
          void set(String field, Object value) {
            Navigator.pop(ctx);
            replace(jsonEncode({...map, field: value}));
          }

          return SafeArea(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const SizedBox(width: double.infinity),
                if (key == 'figure') ...[
                  for (final w in const [0.25, 0.5, 0.75, 1.0])
                    ChoiceChip(
                      label: Text('${(w * 100).round()}%'),
                      selected: map['width'] == w,
                      onSelected: (_) => set('width', w),
                    ),
                  for (final a in const {
                    'right': 'يمين',
                    'center': 'وسط',
                    'left': 'يسار',
                  }.entries)
                    ChoiceChip(
                      label: Text(a.value),
                      selected: map['align'] == a.key,
                      onSelected: (_) => set('align', a.key),
                    ),
                ] else
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('تعديل'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      if (key == 'table') {
                        final next = await askTable(context, data);
                        if (next != null) replace(next);
                      } else {
                        final text = await askText(
                          context,
                          '${map['kind']}',
                          initial: '${map['text']}',
                          lines: 8,
                        );
                        if (text != null) {
                          replace(jsonEncode({...map, 'text': text}));
                        }
                      }
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('حذف'),
                  onTap: () {
                    Navigator.pop(ctx);
                    controller.replaceText(
                      offset,
                      1,
                      '',
                      TextSelection.collapsed(offset: offset),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: studioBlock(key, jsonDecode(data) as Map<String, dynamic>),
      ),
    );
  }
}

class _FootnoteBuilder extends EmbedBuilder {
  const _FootnoteBuilder();

  @override
  String get key => 'footnote';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embed) {
    final controller = embed.controller;
    final offset = embed.node.documentOffset;
    var number = 1;
    var at = 0;
    for (final op in controller.document.toDelta().toJson()) {
      final insert = op['insert'];
      if (at >= offset) break;
      if (insert is Map && insert.containsKey('footnote')) number++;
      at += insert is String ? insert.length : 1;
    }
    return GestureDetector(
      onTap: () async {
        final text = await askText(
          context,
          'الحاشية ($number) — امسح النص لحذفها',
          initial: '${embed.node.value.data}',
        );
        if (text == null) return;
        controller.replaceText(
          offset,
          1,
          text.isEmpty ? '' : Embeddable('footnote', text),
          TextSelection.collapsed(offset: offset),
        );
      },
      child: Text(
        ' ($number) ',
        style: _font.copyWith(
          fontSize: 12,
          color: AppConstants.primaryColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

const List<EmbedBuilder> studioEmbedBuilders = [
  _BlockBuilder('table'),
  _BlockBuilder('box'),
  _BlockBuilder('figure'),
  _BlockBuilder('divider'),
  _BlockBuilder('pageBreak'),
  _BlockBuilder('link'),
  _FootnoteBuilder(),
];
