import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';

const List<String> presetArts = [
  'العقيدة', 'التفسير', 'علوم القرآن', 'الحديث', 'المصطلح', 'الفقه',
  'أصول الفقه', 'السيرة', 'التزكية', 'اللغة العربية', 'النحو', 'البلاغة',
  'التاريخ', 'التراجم',
];

/// الفنون تُحفظ في حقل التصنيف مفصولةً بفاصلة عربية
List<String> splitArts(String value) => value
    .split(RegExp('[،,]'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

/// حقل اختيار فن أو أكثر للكتاب
class ArtsField extends StatelessWidget {
  const ArtsField({super.key, required this.controller});

  final TextEditingController controller;

  Future<void> _pick(BuildContext context) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => _ArtsDialog(initial: splitArts(controller.text)),
    );
    if (result != null) controller.text = result.join('، ');
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        readOnly: true,
        onTap: () => _pick(context),
        maxLines: null,
        style: const TextStyle(fontFamily: AppConstants.fontFamily),
        decoration: const InputDecoration(
          labelText: 'الفنون',
          hintText: 'اختر فناً أو أكثر',
          suffixIcon: Icon(Icons.arrow_drop_down_rounded),
        ),
      );
}

class _ArtsDialog extends StatefulWidget {
  const _ArtsDialog({required this.initial});
  final List<String> initial;

  @override
  State<_ArtsDialog> createState() => _ArtsDialogState();
}

class _ArtsDialogState extends State<_ArtsDialog> {
  late final Set<String> _selected = {...widget.initial};
  late final List<String> _all = {...presetArts, ...widget.initial}.toList();
  final _custom = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _addCustom() {
    final names = splitArts(_custom.text);
    setState(() {
      for (final name in names) {
        if (!_all.contains(name)) _all.add(name);
        _selected.add(name);
      }
      _custom.clear();
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('فنون الكتاب'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final art in _all)
                    FilterChip(
                      label: Text(art),
                      selected: _selected.contains(art),
                      showCheckmark: false,
                      onSelected: (on) => setState(
                        () => on ? _selected.add(art) : _selected.remove(art),
                      ),
                    ),
                ],
              ),
              TextField(
                controller: _custom,
                onSubmitted: (_) => _addCustom(),
                decoration: InputDecoration(
                  hintText: 'فن آخر',
                  suffixIcon: IconButton(
                    tooltip: 'إضافة الفن',
                    icon: const Icon(Icons.add_rounded),
                    onPressed: _addCustom,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              _addCustom();
              // بترتيب القائمة لا بترتيب الضغط
              Navigator.pop(context, _all.where(_selected.contains).toList());
            },
            child: const Text('تم'),
          ),
        ],
      );
}
