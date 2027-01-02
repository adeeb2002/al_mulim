import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_formatter.dart';
import '../state/app_state.dart';
import 'controller_scope.dart';
import 'tashkeel_text_field.dart';

/// قيمة «category» للكتاب غير المصنّف تحت فن
const String noArt = 'عام';
const List<String> _defaultArts = ['الفقه', 'العقيدة', 'التزكية'];

/// تحويل نص الفنون (مفصول بـ «،») إلى مجموعة مرتبة
Set<String> parseArts(String raw) => raw
    .split(RegExp(r'\s*[،,]\s*'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty && s != noArt)
    .toSet();

String joinArts(Set<String> arts) =>
    arts.isEmpty ? noArt : arts.join('، ');

/// الفنون المتاحة: الأساسية وما أنشأه المستخدم وما على الكتب فعلاً
List<String> allArts(AppState appState) => {
      ..._defaultArts,
      for (final a in appState.itemsOf('art')) '${a['title']}',
      for (final b in appState.allBooks) ...parseArts(b.category),
    }.toList();

/// نافذة «فن جديد»
Future<String?> askNewArt(BuildContext context) async {
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [controller],
      child: AlertDialog(
        title: const Text('فن جديد'),
        content: TashkeelTextField(
          controller: controller,
          labelText: 'اسم الفن',
          hintText: 'مثال: أصول الفقه',
          fontSize: 16,
          lineHeight: 1.6,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(ctx, value);
            },
            child: const Text('تم'),
          ),
        ],
      ),
    ),
  );
  if (name != null && context.mounted) {
    final appState = context.read<AppState>();
    if (!allArts(appState).contains(name)) {
      await appState.saveItem('art', {'title': name});
    }
  }
  return name;
}

/// اختيار فن أو أكثر للكتاب عبر تحديد متعدد مع زر «تم» اختياري
class ArtPicker extends StatelessWidget {
  const ArtPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.onDone,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final arts = allArts(context.watch<AppState>());
    final selected = parseArts(value);
    final options = {noArt, ...arts, ...selected};

    void toggle(String art) {
      if (art == noArt) {
        onChanged(noArt);
        return;
      }
      final next = {...selected};
      if (next.contains(art)) {
        next.remove(art);
      } else {
        next.add(art);
      }
      onChanged(joinArts(next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final art in options)
              FilterChip(
                label: Text(art == noArt ? 'غير مصنّف' : art),
                selected: art == noArt ? selected.isEmpty : selected.contains(art),
                onSelected: (_) => toggle(art),
              ),
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 17),
              label: const Text('فن جديد'),
              onPressed: () async {
                final name = await askNewArt(context);
                if (name != null) {
                  onChanged(joinArts({...selected, name}));
                }
              },
            ),
          ],
        ),
        if (onDone != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ElevatedButton.icon(
              onPressed: onDone,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('تم'),
            ),
          ),
        ],
      ],
    );
  }
}

/// زر إرفاق غلاف مع معاينته
class CoverPicker extends StatelessWidget {
  const CoverPicker({super.key, required this.path, required this.onChanged});

  final String? path;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (path != null && File(path!).existsSync()) ...[
          Image.file(File(path!), width: 46, height: 66, fit: BoxFit.cover),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.image_outlined, size: 19),
            label: const Text('إرفاق غلاف للكتاب'),
            onPressed: () async {
              final picked = await FilePicker.pickFile(type: FileType.image);
              if (picked?.path != null) onChanged(picked!.path!);
            },
          ),
        ),
      ],
    );
  }
}

/// «كتاب له ورد»: المقدار اليومي وإجمالي الصفحات وصفحة البدء
class WirdFields extends StatefulWidget {
  const WirdFields({
    super.key,
    required this.daily,
    required this.total,
    this.startPage,
  });

  /// يبقى فارغاً ما دام الخيار مغلقاً
  final TextEditingController daily;
  final TextEditingController total;
  final TextEditingController? startPage;

  @override
  State<WirdFields> createState() => _WirdFieldsState();
}

class _WirdFieldsState extends State<WirdFields> {
  Widget _number(TextEditingController controller, String label) => TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final on = widget.daily.text.isNotEmpty;
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('كتاب له ورد'),
          value: on,
          onChanged: (v) => setState(() => widget.daily.text = v ? '10' : ''),
        ),
        if (on) ...[
          _number(widget.daily, 'مقدار الصفحات اليومي'),
          if (widget.startPage != null)
            _number(widget.startPage!, 'البدء من صفحة (اختياري)'),
          _number(widget.total, 'إجمالي صفحات الكتاب (لتاريخ الانتهاء)'),
        ],
      ],
    );
  }
}

/// يبدأ ورد القراءة لكتاب من اليوم (مع خيار البدء من صفحة محددة)
Future<void> startWird(
  AppState appState,
  String bookId,
  String title,
  int daily,
  int? total, {
  int? startPage,
}) =>
    appState.saveItem('wird', {
      'title': title,
      'bookId': bookId,
      'daily': daily,
      'total': total != null && total > 0 ? total : null,
      if (startPage != null && startPage > 1) 'startPage': startPage,
      'start': DateFormatter.dayKey(DateTime.now()),
      'pausedDays': 0,
    });

typedef BookDetails = ({
  String title,
  String author,
  String category,

  /// مسار صورة اختيرت الآن، أو الغلاف الحالي كما هو
  String? coverPath,
  int? wirdDaily,
  int? wirdTotal,
  int? wirdStartPage,
});

/// نافذة بيانات الكتاب عند الإضافة أو التعديل
Future<BookDetails?> askBookDetails(
  BuildContext context, {
  required String heading,
  String title = '',
  String author = '',
  String category = noArt,
  String? coverPath,
  String confirmLabel = 'إضافة للرف',
  bool askWird = false,
}) {
  final daily = TextEditingController();
  final total = TextEditingController();
  final startPage = TextEditingController();
  final titleController = TextEditingController(text: title);
  final authorController = TextEditingController(text: author);
  var art = category;
  var cover = coverPath;

  return showDialog<BookDetails>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [titleController, authorController, daily, total, startPage],
      child: StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(heading),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TashkeelTextField(
                    controller: titleController,
                    labelText: 'عنوان الكتاب',
                    fontSize: 16,
                    lineHeight: 1.65,
                  ),
                  const SizedBox(height: 10),
                  TashkeelTextField(
                    controller: authorController,
                    labelText: 'المؤلف (اختياري)',
                    fontSize: 15,
                    lineHeight: 1.6,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'الفن (يمكن اختيار أكثر من فن)',
                    style: TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ArtPicker(
                    value: art,
                    onChanged: (v) => setState(() => art = v),
                  ),
                  const SizedBox(height: 12),
                  CoverPicker(
                    path: cover,
                    onChanged: (v) => setState(() => cover = v),
                  ),
                  if (askWird)
                    WirdFields(
                      daily: daily,
                      total: total,
                      startPage: startPage,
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
              onPressed: () => Navigator.pop(ctx, (
                title: titleController.text,
                author: authorController.text,
                category: art,
                coverPath: cover,
                wirdDaily: int.tryParse(daily.text),
                wirdTotal: int.tryParse(total.text),
                wirdStartPage: int.tryParse(startPage.text),
              )),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    ),
  );
}
