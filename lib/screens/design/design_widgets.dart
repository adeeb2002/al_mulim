import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/writing/page_renderer.dart';

const _palette = [
  '#FFFFFF', '#1A2220', '#1B5E4A', '#B58A3A', '#B9382C', '#23476B', //
  '#6B2D3E', '#F6F4EC', '#E5EAE7', '#FFF59D', '#C8E6C9', '#BBDEFB',
];

/// اختيار لون من ألوان الهوية ثم الألوان العامة. يعيد '' لـ«بلا لون» و
/// null إن أُغلقت النافذة
Future<String?> pickColor(
  BuildContext context, {
  required List<String> brand,
  bool allowNone = true,
}) =>
    showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (allowNone)
                ActionChip(
                  label: const Text('بلا لون'),
                  onPressed: () => Navigator.pop(ctx, ''),
                ),
              for (final hex in {...brand, ..._palette})
                Semantics(
                  label: hex,
                  button: true,
                  child: InkWell(
                    onTap: () => Navigator.pop(ctx, hex),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: parseColor(hex),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppConstants.mutedInkColor),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

/// قائمة خيارات في ورقة سفلية
Future<T?> pickOption<T>(
  BuildContext context,
  String title,
  Map<T, String> options,
) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final e in options.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );

Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  int lines = 1,
}) =>
    showDialog<String>(
      context: context,
      builder: (ctx) => _TextDialog(title, initial, lines),
    );

class _TextDialog extends StatefulWidget {
  const _TextDialog(this.title, this.initial, this.lines);
  final String title;
  final String initial;
  final int lines;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _field,
          autofocus: true,
          minLines: widget.lines,
          maxLines: widget.lines == 1 ? 1 : 6,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, _field.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      );
}
