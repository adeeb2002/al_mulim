import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/studio_doc.dart';
import '../../state/app_state.dart';
import '../../widgets/controller_scope.dart';
import 'studio_embeds.dart';

/// الفواصل تُدرج على سطر وحدها في الوسط
const List<String> separators = [
  '— تمهيد —', '— فصل —', '— باب —', '— مسألة —', '— تنبيه —',
  '— خاتمة —', '— 1 —', '*', '❖', '═════════════',
];

/// عبارات الترحّم والصلاة: الزخرفة إن وُجدت لها وإلا فالنص مصغّراً
const Map<String, String> honorifics = {
  '\uFDFA': 'صلى الله عليه وسلم ﷺ',
  'صلى الله عليه وسلم': 'بالصيغة الكاملة',
  '\uFD41': 'رضي الله عنه',
  '\uFD42': 'رضي الله عنها',
  '\uFD43': 'رضي الله عنهم',
  '\uFD44': 'رضي الله عنهما',
  '\uFD40': 'رحمه الله',
  'رحمها الله': 'رحمها الله',
  '\uFD4F': 'رحمهم الله',
  'حفظه الله': 'حفظه الله',
  'وفقه الله': 'وفقه الله',
  '\uFD47': 'عليه السلام',
};

const List<String> phrases = [
  'بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ', 'الحمد لله',
  'الحمد لله رب العالمين', 'الحمد لله وحده', 'قلتُ:', 'قال المؤلف:',
  'قال المصنف:', 'قال الشارح:', 'انتهى', 'اهـ', 'بتصرف', 'بمعناه',
  'في الأصل:', 'انظر:', 'راجع:', 'تتمة:', 'فائدة:', 'تنبيه:', 'قاعدة:',
  'ضابط:', 'خلاصة:', 'والله أعلم', 'أخرجه', 'رواه', 'صححه', 'ضعّفه',
  'متفق عليه', 'إسناده صحيح', 'في الصحيحين', 'اللهم آمين',
  'وصلى الله على نبينا محمد وعلى آله وصحبه أجمعين',
  'والحمد لله الذي بنعمته تتم الصالحات',
];

void insertText(QuillController controller, String text) {
  final selection = controller.selection;
  final at =
      selection.isValid ? selection.start : controller.document.length - 1;
  final length = selection.isValid ? selection.end - selection.start : 0;
  controller.replaceText(
    at,
    length,
    text,
    TextSelection.collapsed(offset: at + text.length),
  );
}

void insertPhrase(QuillController controller, String text) {
  if (separators.contains(text)) {
    final plain = controller.document.toPlainText();
    final at = controller.selection.isValid
        ? controller.selection.start
        : controller.document.length - 1;
    final lead = at > 0 && plain[at - 1] != '\n' ? '\n' : '';
    insertText(controller, '$lead$text\n');
    controller.formatText(
      at + lead.length,
      text.length + 1,
      Attribute.centerAlignment,
    );
    return;
  }
  final at = controller.selection.isValid
      ? controller.selection.start
      : controller.document.length - 1;
  insertText(controller, '$text ');
  // ما لا زخرفة له يُصغَّر ليشبه الزخارف
  if (honorifics.containsKey(text) && text.length > 1 && !text.startsWith('صلى')) {
    controller.formatText(
      at,
      text.length,
      Attribute.fromKeyValue(Attribute.size.key, 13),
    );
  }
}

typedef Phrase = ({String? id, String text, bool pinned, bool builtin});

/// الفواصل والعبارات مع ما أضافه المستخدم أو عدّله أو ثبّته
List<Phrase> allPhrases(AppState appState) {
  final items = appState.itemsOf('phrase');
  final list = <Phrase>[
    for (final base in [...separators, ...honorifics.keys, ...phrases])
      () {
        final own = items.where((i) => i['base'] == base).firstOrNull;
        return (
          id: own?['id'] as String?,
          text: own == null ? base : '${own['text']}',
          pinned: own?['pinned'] == true,
          builtin: true,
        );
      }(),
    for (final i in items)
      if (i['base'] == null)
        (
          id: i['id'] as String,
          text: '${i['text']}',
          pinned: i['pinned'] == true,
          builtin: false,
        ),
  ];
  return [...list.where((p) => p.pinned), ...list.where((p) => !p.pinned)];
}

Future<void> _phraseOptions(BuildContext context, Phrase phrase) async {
  final appState = context.read<AppState>();
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(phrase.text),
      children: [
        for (final entry in {
          'pin': phrase.pinned ? 'إلغاء التثبيت' : 'تثبيت',
          'edit': 'تعديل',
          if (phrase.id != null)
            'delete': phrase.builtin ? 'استعادة الأصل' : 'حذف',
        }.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, entry.key),
            child: Text(entry.value),
          ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  Map<String, dynamic> data(String text, bool pinned) => {
        'id': ?phrase.id,
        if (phrase.builtin && phrase.id == null) 'base': phrase.text,
        'text': text,
        'pinned': pinned,
      };
  if (action == 'delete') {
    await appState.deleteItem(phrase.id!);
  } else if (action == 'pin') {
    await appState.saveItem('phrase', data(phrase.text, !phrase.pinned));
  } else {
    final text = await askText(context, 'تعديل العبارة', initial: phrase.text);
    if (text == null || text.isEmpty) return;
    await appState.saveItem('phrase', data(text, phrase.pinned));
  }
}

void showPhrases(BuildContext context, QuillController controller) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * 0.65,
        child: Consumer<AppState>(
          builder: (ctx, appState, _) => ListView(
            padding: const EdgeInsets.all(14),
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: const Text('إضافة عبارة'),
                onPressed: () async {
                  final text = await askText(ctx, 'عبارة جديدة');
                  if (text == null || text.isEmpty) return;
                  await appState.saveItem('phrase', {
                    'text': text,
                    'pinned': false,
                  });
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('اضغط للإدراج، واضغط مطوّلاً للتثبيت أو التعديل.'),
              ),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final phrase in allPhrases(appState))
                    GestureDetector(
                      onLongPress: () => _phraseOptions(ctx, phrase),
                      child: ActionChip(
                        avatar: phrase.pinned
                            ? const Icon(Icons.push_pin_rounded, size: 14)
                            : null,
                        label: Text(
                          phrase.text,
                          style: const TextStyle(
                            fontFamily: AppConstants.fontFamily,
                            fontSize: 16,
                          ),
                        ),
                        tooltip: honorifics[phrase.text],
                        onPressed: () {
                          Navigator.pop(sheet);
                          insertPhrase(controller, phrase.text);
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// بحث واستبدال. shortcut: المطابقة حرفية بالتشكيل، طبّعها إن لزم.
void showFindReplace(BuildContext context, QuillController controller) {
  final find = TextEditingController();
  final replace = TextEditingController();
  var status = '';

  List<int> matches() => find.text.isEmpty
      ? const []
      : [
          for (final m in find.text.allMatches(controller.document.toPlainText()))
            m.start,
        ];

  void replaceAt(int at) => controller.replaceText(
        at,
        find.text.length,
        replace.text,
        TextSelection.collapsed(offset: at + replace.text.length),
      );

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: Colors.transparent,
    builder: (sheet) => ControllerScope(
      controllers: [find, replace],
      child: StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            14,
            MediaQuery.viewInsetsOf(ctx).bottom + 10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: find,
                decoration: const InputDecoration(labelText: 'بحث عن'),
              ),
              TextField(
                controller: replace,
                decoration: const InputDecoration(labelText: 'استبدال بـ'),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      final all = matches();
                      if (all.isEmpty) {
                        status = 'لا نتائج';
                        return;
                      }
                      final from = controller.selection.end;
                      final at =
                          all.firstWhere((m) => m >= from, orElse: () => all[0]);
                      controller.updateSelection(
                        TextSelection(
                          baseOffset: at,
                          extentOffset: at + find.text.length,
                        ),
                        ChangeSource.local,
                      );
                      status = '${all.indexOf(at) + 1} من ${all.length}';
                    }),
                    child: const Text('التالي'),
                  ),
                  TextButton(
                    onPressed: () {
                      final selection = controller.selection;
                      if (matches().contains(selection.start) &&
                          selection.end - selection.start == find.text.length) {
                        replaceAt(selection.start);
                      }
                    },
                    child: const Text('استبدال'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      final all = matches();
                      // من الآخر حتى لا تتحرك المواضع التي لم تُستبدل
                      all.reversed.forEach(replaceAt);
                      status = 'استُبدل ${all.length}';
                    }),
                    child: const Text('الكل'),
                  ),
                  const Spacer(),
                  Text(status),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// إعدادات الصفحة والتصدير، وتُرجع الإعدادات الجديدة
Future<Map<String, dynamic>?> editPageSettings(
  BuildContext context,
  Map<String, dynamic> current,
) {
  final s = {...defaultStudioSettings, ...current};
  final header = TextEditingController(text: '${s['header']}');
  final footer = TextEditingController(text: '${s['footer']}');
  final author = TextEditingController(text: '${s['author']}');

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => ControllerScope(
      controllers: [header, footer, author],
      child: StatefulBuilder(
        builder: (ctx, setState) {
          Widget choose<T>(String label, String key, Map<T, String> options) =>
              DropdownButtonFormField<T>(
                isExpanded: true,
                initialValue: options.containsKey(s[key])
                    ? s[key] as T
                    : options.keys.first,
                decoration: InputDecoration(labelText: label),
                items: [
                  for (final o in options.entries)
                    DropdownMenuItem(value: o.key, child: Text(o.value)),
                ],
                onChanged: (v) => s[key] = v,
              );

          Widget field(String label, TextEditingController c) => TextField(
                controller: c,
                decoration: InputDecoration(labelText: label),
              );

          return AlertDialog(
            title: const Text('إعدادات الصفحة'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    choose('الخط الافتراضي', 'font', const {
                      'NotoNaskhArabic': 'النسخ (Noto Naskh Arabic)',
                      'Amiri': 'الأميري (Amiri)',
                      'ArefRuqaa': 'الرقعة (Aref Ruqaa)',
                      'ReemKufi': 'الكوفي (Reem Kufi)',
                      'Traditional Arabic': 'Traditional Arabic',
                      'Simplified Arabic': 'Simplified Arabic',
                      'Sakkal Majalla': 'Sakkal Majalla',
                    }),
                    choose('مقاس الصفحة', 'pageSize', const {
                      'a4': 'A4 (21 × 29.7 سم)',
                      'a5': 'A5 (14.8 × 21 سم)',
                      'letter': 'Letter (21.6 × 27.9 سم)',
                    }),
                    choose('اتجاه الصفحة', 'orientation', const {
                      'portrait': 'عمودي',
                      'landscape': 'أفقي',
                    }),
                    choose('حجم الخط', 'size', {
                      for (final n in const [14, 16, 18, 20, 22, 24]) n: '$n',
                    }),
                    choose('تباعد الأسطر', 'lineSpacing', {
                      for (final n in const [1.0, 1.15, 1.5, 1.8, 2.0]) n: '$n',
                    }),
                    choose('تباعد الحروف', 'letterSpacing', {
                      0.0: 'عادي',
                      0.5: 'متسع قليلاً',
                      1.0: 'متسع',
                    }),
                    choose('الهوامش', 'margin', {
                      1.5: 'ضيقة (1.5 سم)',
                      2.0: 'متوسطة (2 سم)',
                      2.5: 'عادية (2.5 سم)',
                      3.0: 'واسعة (3 سم)',
                    }),
                    choose('الغلاف', 'cover', const {
                      'none': 'بلا غلاف',
                      'simple': 'غلاف بسيط',
                      'framed': 'غلاف مؤطَّر',
                    }),
                    field('المؤلف (للغلاف)', author),
                    field('ترويسة الصفحة', header),
                    field('تذييل الصفحة', footer),
                    SwitchListTile(
                      title: const Text('ترقيم الصفحات'),
                      value: s['pageNumbers'] == true,
                      onChanged: (v) => setState(() => s['pageNumbers'] = v),
                    ),
                    SwitchListTile(
                      title: const Text('إخفاء الرقم عن الصفحة الأولى'),
                      value: s['hideFirstPageNumber'] == true,
                      onChanged: (v) =>
                          setState(() => s['hideFirstPageNumber'] = v),
                    ),
                    SwitchListTile(
                      title: const Text('الحواشي في آخر المستند'),
                      value: s['endnotes'] == true,
                      onChanged: (v) => setState(() => s['endnotes'] = v),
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
                onPressed: () => Navigator.pop(ctx, {
                  ...s,
                  'header': header.text.trim(),
                  'footer': footer.text.trim(),
                  'author': author.text.trim(),
                }),
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// معاينة الصفحات على هيئة أوراق (تقسيم تقديري)
class StudioPreview extends StatelessWidget {
  const StudioPreview({
    super.key,
    required this.title,
    required this.ops,
    required this.settings,
  });

  final String title;
  final List<dynamic> ops;
  final Map<String, dynamic> settings;

  @override
  Widget build(BuildContext context) {
    final s = {...defaultStudioSettings, ...settings};
    final size = (s['size'] as num).toDouble() * 0.8;
    final base = TextStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: size,
      height: (s['lineSpacing'] as num).toDouble(),
      color: AppConstants.inkColor,
    );
    final width = MediaQuery.sizeOf(context).width - 24;
    final margin = width * (s['margin'] as num) / 21;
    final perLine = ((width - 2 * margin) / (size * 0.45)).floor().clamp(10, 200);
    final perPage =
        ((width * 1.414 - 2 * margin) / (size * (s['lineSpacing'] as num)))
            .floor()
            .clamp(8, 200);

    final pages = <List<Widget>>[[]];
    var used = 0;
    var note = 0;
    for (final block in parseDelta(ops)) {
      final Widget child;
      final int cost;
      if (block.type != 'p') {
        child = studioBlock(block.type, block.data!);
        cost = block.type == 'figure' ? perPage ~/ 3 : 4;
      } else {
        final header = block.attrs['header'] as int?;
        final text = [
          if (block.attrs['list'] != null) '• ',
          for (final run in block.runs)
            run.footnote == null ? run.text : ' (${++note}) ',
        ].join();
        child = SizedBox(
          width: double.infinity,
          child: Text(
            text,
            textAlign: switch (block.attrs['align']) {
              'center' => TextAlign.center,
              'right' => TextAlign.end,
              'justify' => TextAlign.justify,
              _ => TextAlign.start,
            },
            style: header == null
                ? base
                : base.copyWith(
                    fontSize: size + const [7, 4, 2][header - 1],
                    fontWeight: FontWeight.w700,
                  ),
          ),
        );
        cost = text.isEmpty ? 1 : (text.length / perLine).ceil();
      }
      if (used + cost > perPage && pages.last.isNotEmpty) {
        pages.add([]);
        used = 0;
      }
      pages.last.add(child);
      used += cost;
    }

    final cover = s['cover'];
    Widget sheet(List<Widget> children, {String? foot}) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          constraints: BoxConstraints(minHeight: width * 1.414),
          padding: EdgeInsets.all(margin),
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (foot != null && '${s['header']}'.isNotEmpty)
                Text('${s['header']}',
                    textAlign: TextAlign.center,
                    style: base.copyWith(fontSize: size * 0.7)),
              ...children,
              if (foot != null)
                Text(foot,
                    textAlign: TextAlign.center,
                    style: base.copyWith(fontSize: size * 0.7)),
            ],
          ),
        );

    return Scaffold(
      backgroundColor: const Color(0xFFE9EDEB),
      appBar: AppBar(title: const Text('معاينة الصفحات (تقديرية)')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (cover != 'none')
            sheet([
              SizedBox(height: width * 0.4),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: cover == 'framed'
                    ? BoxDecoration(
                        border: Border.all(
                          color: AppConstants.primaryDark,
                          width: 2,
                        ),
                      )
                    : null,
                child: Text(title,
                    textAlign: TextAlign.center,
                    style: base.copyWith(
                        fontSize: size * 2, fontWeight: FontWeight.w700)),
              ),
              Text('${s['author']}', textAlign: TextAlign.center, style: base),
            ]),
          for (var i = 0; i < pages.length; i++)
            sheet(
              pages[i],
              foot: [
                if ('${s['footer']}'.isNotEmpty) '${s['footer']}',
                if (s['pageNumbers'] == true) '— ${i + 1} —',
              ].join('  '),
            ),
        ],
      ),
    );
  }
}

Future<void> copyStudioText(String deltaJson) => Clipboard.setData(
      ClipboardData(text: studioText(jsonDecode(deltaJson) as List<dynamic>)),
    );
