import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/writing/embeds.dart';
import '../../features/writing/page_renderer.dart';
import '../../widgets/confirm_dialog.dart';

const _cellColors = [null, '#FFF59D', '#C8E6C9', '#BBDEFB', '#F8BBD0', '#E5EAE7'];

/// تحرير خلايا الجدول وصفوفه وأعمدته وألوانه. يعيد null عند الإلغاء
class TableEditorScreen extends StatefulWidget {
  const TableEditorScreen({super.key, required this.table});

  final TableData table;

  @override
  State<TableEditorScreen> createState() => _TableEditorScreenState();
}

class _Cell {
  _Cell(String text, this.color) : controller = TextEditingController(text: text);
  final TextEditingController controller;
  final focus = FocusNode();
  String? color;

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _TableEditorScreenState extends State<TableEditorScreen> {
  late final List<List<_Cell>> _rows = [
    for (final row in widget.table.rows)
      [for (final c in row) _Cell(c.text, c.color)],
  ];
  final List<_Cell> _removed = [];

  /// الخلية المحددة: الصف والعمود
  int _row = 0;
  int _column = 0;

  @override
  void dispose() {
    for (final cell in [..._rows.expand((r) => r), ..._removed]) {
      cell.dispose();
    }
    super.dispose();
  }

  void _addRow() => setState(() {
        _rows.insert(_row + 1, [
          for (var i = 0; i < _rows.first.length; i++) _Cell('', null),
        ]);
      });

  void _addColumn() => setState(() {
        for (final row in _rows) {
          row.insert(_column + 1, _Cell('', null));
        }
      });

  Future<void> _remove({required bool row}) async {
    if ((row ? _rows.length : _rows.first.length) <= 1) return;
    final ok = await confirmAction(
      context,
      title: row ? 'حذف الصف' : 'حذف العمود',
      message: row
          ? 'سيُحذف الصف المحدد بما فيه.'
          : 'سيُحذف العمود المحدد بما فيه.',
    );
    if (!ok || !mounted) return;
    setState(() {
      if (row) {
        _removed.addAll(_rows.removeAt(_row));
        _row = _row.clamp(0, _rows.length - 1);
      } else {
        for (final r in _rows) {
          _removed.add(r.removeAt(_column));
        }
        _column = _column.clamp(0, _rows.first.length - 1);
      }
    });
  }

  void _save() => Navigator.pop(
        context,
        TableData([
          for (final row in _rows)
            [for (final c in row) (text: c.controller.text, color: c.color)],
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('الجدول'),
          actions: [TextButton(onPressed: _save, child: const Text('تم'))],
        ),
        body: Column(
          children: [
            Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: _addRow, child: const Text('+ صف')),
                TextButton(onPressed: _addColumn, child: const Text('+ عمود')),
                TextButton(
                  onPressed: () => _remove(row: true),
                  child: const Text('حذف الصف'),
                ),
                TextButton(
                  onPressed: () => _remove(row: false),
                  child: const Text('حذف العمود'),
                ),
                for (final color in _cellColors)
                  IconButton(
                    tooltip: color == null ? 'خلية بلا لون' : 'لون الخلية',
                    icon: Icon(
                      color == null ? Icons.format_color_reset : Icons.circle,
                      color: parseColor(color),
                    ),
                    onPressed: () =>
                        setState(() => _rows[_row][_column].color = color),
                  ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(12),
                  child: Table(
                    border: TableBorder.all(color: AppConstants.mutedInkColor),
                    defaultColumnWidth: const FixedColumnWidth(140),
                    children: [
                      for (var r = 0; r < _rows.length; r++)
                        TableRow(
                          children: [
                            for (var c = 0; c < _rows[r].length; c++)
                              ColoredBox(
                                color: parseColor(_rows[r][c].color) ??
                                    Colors.transparent,
                                child: Focus(
                                  onFocusChange: (has) {
                                    if (has) {
                                      _row = r;
                                      _column = c;
                                    }
                                  },
                                  child: TextField(
                                    key: ObjectKey(_rows[r][c]),
                                    controller: _rows[r][c].controller,
                                    focusNode: _rows[r][c].focus,
                                    maxLines: null,
                                    textAlign: TextAlign.center,
                                    decoration: const InputDecoration(
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
