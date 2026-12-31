import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../features/writing/text_search.dart';

class FindReplaceBar extends StatefulWidget {
  const FindReplaceBar({
    super.key,
    required this.controller,
    required this.onClose,
  });

  final QuillController controller;
  final VoidCallback onClose;

  @override
  State<FindReplaceBar> createState() => _FindReplaceBarState();
}

class _FindReplaceBarState extends State<FindReplaceBar> {
  final _find = TextEditingController();
  final _replace = TextEditingController();

  QuillController get _c => widget.controller;

  @override
  void dispose() {
    _find.dispose();
    _replace.dispose();
    super.dispose();
  }

  List<(int, int)> get _matches =>
      findMatches(_c.document.toPlainText(), _find.text);

  void _select((int, int) m) => _c.updateSelection(
        TextSelection(baseOffset: m.$1, extentOffset: m.$2),
        ChangeSource.local,
      );

  void _next() {
    final matches = _matches;
    if (matches.isEmpty) {
      _notice('لا توجد نتائج.');
      return;
    }
    _select(
      matches.firstWhere(
        (m) => m.$1 >= _c.selection.end,
        orElse: () => matches.first,
      ),
    );
  }

  void _replaceOne() {
    final selected = (_c.selection.start, _c.selection.end);
    if (_matches.contains(selected)) {
      _c.replaceText(
        selected.$1,
        selected.$2 - selected.$1,
        _replace.text,
        TextSelection.collapsed(offset: selected.$1 + _replace.text.length),
      );
    }
    _next();
  }

  void _replaceAll() {
    final matches = _matches;
    // من الآخر إلى الأول فلا تتزحزح المواضع
    for (final (start, end) in matches.reversed) {
      _c.replaceText(start, end - start, _replace.text,
          TextSelection.collapsed(offset: start + _replace.text.length));
    }
    _notice('استُبدل ${matches.length} موضعاً.');
  }

  void _notice(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _find,
                    autofocus: true,
                    decoration: const InputDecoration(
                        isDense: true, hintText: 'ابحث عن...'),
                    onSubmitted: (_) => _next(),
                  ),
                ),
                TextButton(onPressed: _next, child: const Text('التالي')),
                IconButton(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'إغلاق البحث',
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _replace,
                    decoration: const InputDecoration(
                        isDense: true, hintText: 'استبدل بـ...'),
                  ),
                ),
                TextButton(onPressed: _replaceOne, child: const Text('استبدال')),
                TextButton(onPressed: _replaceAll, child: const Text('الكل')),
              ],
            ),
          ],
        ),
      );
}
