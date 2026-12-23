import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/calculator_engine.dart';
import '../../state/app_state.dart';
import '../../widgets/confirm_dialog.dart';

/// قسم الآلة الحاسبة المدمجة والسريعة داخل التطبيق
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _expression = '';
  String _previewResult = '';

  void _onKey(String key, AppState appState) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'C') {
        _expression = '';
        _previewResult = '';
        return;
      }
      if (key == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
        _updatePreview();
        return;
      }
      if (key == '=') {
        final result = CalculatorEngine.evaluate(_expression);
        if (result == null) {
          _previewResult = 'تعبير غير صحيح';
          return;
        }
        final formatted = CalculatorEngine.formatNumber(result);
        appState.addCalculatorHistory('$_expression = $formatted');
        _expression = formatted;
        _previewResult = '';
        return;
      }
      if (key == '()') {
        final open = _expression.split('(').length - 1;
        final close = _expression.split(')').length - 1;
        _expression += (open > close &&
                _expression.isNotEmpty &&
                !'+-×÷('.contains(_expression[_expression.length - 1]))
            ? ')'
            : '(';
        _updatePreview();
        return;
      }
      _expression += key;
      _updatePreview();
    });
  }

  void _updatePreview() {
    if (_expression.isEmpty) {
      _previewResult = '';
      return;
    }
    final result = CalculatorEngine.evaluate(_expression);
    _previewResult = result == null ? '' : CalculatorEngine.formatNumber(result);
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final history = appState.calculatorHistory;

    const rows = [
      ['C', '()', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '−'],
      ['1', '2', '3', '+'],
      ['0', '.', '⌫', '='],
    ];

    return Column(
      children: [
        // شريط السجل المختصر
        if (history.isNotEmpty)
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              children: [
                ActionChip(
                  avatar: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: const Text('مسح السجل'),
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'مسح سجل الحاسبة',
                      message: 'ستُحذف كل العمليات المسجلة.',
                    );
                    if (ok) await appState.clearCalculatorHistory();
                  },
                ),
                const SizedBox(width: 8),
                for (final entry in history.take(10)) ...[
                  ActionChip(
                    label: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(entry),
                    ),
                    onPressed: () {
                      final parts = entry.split('=');
                      if (parts.length == 2) {
                        setState(() {
                          _expression = parts[1].trim();
                          _previewResult = '';
                        });
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),

        // شاشة العرض (LTR لحماية ترتيب الأرقام والعلامات الرياضية)
        Expanded(
          flex: 3,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppConstants.surfaceSubtle,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppConstants.borderColor),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _expression.isEmpty ? '0' : _expression,
                      style: const TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.inkColor,
                        height: 1.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _previewResult,
                    style: const TextStyle(
                      fontFamily: AppConstants.fontFamily,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: AppConstants.primaryColor,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // لوحة المفاتيح
        Expanded(
          flex: 5,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
              child: Column(
                children: [
                  for (final row in rows)
                    Expanded(
                      child: Row(
                        children: [
                          for (final key in row)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(5),
                                child: _CalcButton(
                                  label: key,
                                  onTap: () => _onKey(key, appState),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CalcButton extends StatelessWidget {
  const _CalcButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEquals = label == '=';
    final isOperator = '÷×−+%()'.contains(label);
    final isClear = label == 'C';

    final Color bg;
    final Color fg;
    if (isEquals) {
      bg = AppConstants.primaryColor;
      fg = Colors.white;
    } else if (isClear) {
      bg = const Color(0xFFFDECEB);
      fg = AppConstants.dangerColor;
    } else if (isOperator) {
      bg = AppConstants.primaryLight;
      fg = AppConstants.primaryDark;
    } else {
      bg = AppConstants.pureWhite;
      fg = AppConstants.inkColor;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isEquals ? Colors.transparent : AppConstants.borderColor,
            ),
          ),
          alignment: Alignment.center,
          child: label == '⌫'
              ? Icon(Icons.backspace_outlined, color: fg, size: 22)
              : Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppConstants.fontFamily,
                    fontSize: isOperator ? 22 : 24,
                    fontWeight: FontWeight.w700,
                    color: fg,
                    height: 1.2,
                  ),
                ),
        ),
      ),
    );
  }
}
