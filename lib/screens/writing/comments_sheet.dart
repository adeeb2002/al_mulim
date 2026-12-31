import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/date_formatter.dart';
import '../../features/writing/embeds.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/controller_scope.dart';

/// التعليقات الجانبية: إضافة على النص المحدد، وانتقال إليه، وحذف
Future<void> showCommentsSheet(
  BuildContext context, {
  required List<DocComment> comments,
  required String quote,
  required int offset,
  required bool readOnly,
  required ValueChanged<List<DocComment>> onChanged,
  required ValueChanged<DocComment> onOpen,
}) {
  var all = comments;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          void update(List<DocComment> next) {
            setSheet(() => all = next);
            onChanged(next);
          }

          Future<void> add() async {
            final field = TextEditingController();
            final text = await showDialog<String>(
              context: ctx,
              builder: (d) => ControllerScope(
                controllers: [field],
                child: AlertDialog(
                  title: const Text('تعليق جديد'),
                  content: TextField(
                    controller: field,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 5,
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: const Text('إلغاء'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(d, field.text.trim()),
                      child: const Text('حفظ التعليق'),
                    ),
                  ],
                ),
              ),
            );
            if (text == null || text.isEmpty) return;
            update([
              ...all,
              DocComment(
                id: const Uuid().v4(),
                text: text,
                quote: quote,
                offset: offset,
                createdAt: DateTime.now(),
              ),
            ]);
          }

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(12),
            children: [
              if (!readOnly)
                OutlinedButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.add_comment_outlined),
                  label: Text(
                    quote.isEmpty ? 'تعليق جديد' : 'تعليق على النص المحدد',
                  ),
                ),
              if (all.isEmpty)
                const ListTile(title: Text('لا توجد تعليقات.')),
              for (final c in all)
                ListTile(
                  title: Text(c.text),
                  subtitle: Text(
                    [
                      if (c.quote.isNotEmpty) '«${c.quote}»',
                      DateFormatter.formatDateTimeShort(c.createdAt),
                    ].join('\n'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    onOpen(c);
                  },
                  trailing: readOnly
                      ? null
                      : IconButton(
                          tooltip: 'حذف التعليق',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            final ok = await confirmAction(
                              ctx,
                              title: 'حذف التعليق',
                              message: 'سيُحذف هذا التعليق.',
                            );
                            if (ok) {
                              update([
                                for (final o in all)
                                  if (o.id != c.id) o,
                              ]);
                            }
                          },
                        ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
