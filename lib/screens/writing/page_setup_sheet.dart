import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/writing/page_renderer.dart';
import '../../features/writing/writing_document.dart';
import '../../widgets/controller_scope.dart';

/// مقاس الصفحة واتجاهها وهوامشها والرأس والتذييل
Future<void> showPageSetupSheet(
  BuildContext context,
  PageSetup initial,
  ValueChanged<PageSetup> onChanged,
) {
  var setup = initial;
  final header = TextEditingController(text: setup.header);
  final footer = TextEditingController(text: setup.footer);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ControllerScope(
      controllers: [header, footer],
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          void apply(PageSetup next) {
            setSheet(() => setup = next);
            onChanged(next);
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  16, 14, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final size in PageSizeKind.values)
                        ChoiceChip(
                          label: Text(size.label),
                          selected: setup.size == size,
                          onSelected: (_) => apply(setup.copyWith(size: size)),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('اتجاه أفقي'),
                    value: setup.landscape,
                    onChanged: (v) => apply(setup.copyWith(landscape: v)),
                  ),
                  ListTile(
                    title: Text('الهامش: ${setup.margin.round()}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'تنقيص الهامش',
                          icon: const Icon(Icons.remove_rounded),
                          onPressed: () =>
                              apply(setup.copyWith(margin: setup.margin - 8)),
                        ),
                        IconButton(
                          tooltip: 'زيادة الهامش',
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () =>
                              apply(setup.copyWith(margin: setup.margin + 8)),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    title: const Text('تباعد الأسطر'),
                    subtitle: Slider(
                      value: setup.lineHeight.clamp(1.3, 2.4),
                      min: 1.3,
                      max: 2.4,
                      divisions: 11,
                      label: setup.lineHeight.toStringAsFixed(1),
                      onChanged: (v) => apply(setup.copyWith(lineHeight: v)),
                    ),
                  ),
                  ListTile(
                    title: const Text('المسافة بعد الفقرة'),
                    subtitle: Slider(
                      value: setup.paragraphSpacing.clamp(0, 24),
                      max: 24,
                      divisions: 12,
                      label: '${setup.paragraphSpacing.round()}',
                      onChanged: (v) =>
                          apply(setup.copyWith(paragraphSpacing: v)),
                    ),
                  ),
                  ListTile(
                    title: const Text('المسافة قبل الفقرة'),
                    subtitle: Slider(
                      value: setup.spacingBefore.clamp(0, 24),
                      max: 24,
                      divisions: 12,
                      label: '${setup.spacingBefore.round()}',
                      onChanged: (v) => apply(setup.copyWith(spacingBefore: v)),
                    ),
                  ),
                  ListTile(
                    title: const Text('المسافة البادئة للسطر الأول'),
                    subtitle: Slider(
                      value: setup.firstLineIndent.clamp(0, 48),
                      max: 48,
                      divisions: 8,
                      label: '${setup.firstLineIndent.round()}',
                      onChanged: (v) =>
                          apply(setup.copyWith(firstLineIndent: v)),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('ترقيم العناوين تلقائياً'),
                    subtitle: const Text('يظهر في المعاينة والتصدير'),
                    value: setup.numberHeadings,
                    onChanged: (v) => apply(setup.copyWith(numberHeadings: v)),
                  ),
                  for (final (i, label) in const [
                    'لون العنوان الرئيس',
                    'لون العنوان الفرعي',
                    'لون العنوان الصغير',
                  ].indexed)
                    ListTile(
                      title: Text(label),
                      subtitle: Wrap(
                        spacing: 8,
                        children: [
                          for (final hex in const [
                            '',
                            '#1B5E4A',
                            '#23476B',
                            '#6B2D3E',
                            '#B58A3A',
                            '#B9382C',
                          ])
                            ChoiceChip(
                              showCheckmark: false,
                              selected: setup.headingColors[i] == hex,
                              label: Icon(
                                Icons.circle,
                                size: 18,
                                color: parseColor(hex) ?? AppConstants.inkColor,
                              ),
                              onSelected: (_) => apply(setup.copyWith(
                                headingColors: [...setup.headingColors]
                                  ..[i] = hex,
                              )),
                            ),
                        ],
                      ),
                    ),
                  TextField(
                    controller: header,
                    decoration: const InputDecoration(labelText: 'رأس الصفحة'),
                    onChanged: (v) => apply(setup.copyWith(header: v)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: footer,
                    decoration: const InputDecoration(labelText: 'تذييل الصفحة'),
                    onChanged: (v) => apply(setup.copyWith(footer: v)),
                  ),
                  SwitchListTile(
                    title: const Text('ترقيم الصفحات'),
                    value: setup.pageNumbers,
                    onChanged: (v) => apply(setup.copyWith(pageNumbers: v)),
                  ),
                  SwitchListTile(
                    title: const Text('إخفاء الرأس والتذييل من الأولى'),
                    value: setup.hideOnFirstPage,
                    onChanged: (v) => apply(setup.copyWith(hideOnFirstPage: v)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
