/// محرك حساب رياضي آمن وسريع (بدون eval) للآلة الحاسبة المدمجة
abstract final class CalculatorEngine {
  /// تقييم تعبير رياضي يدعم: + - × ÷ * / % ( ) والأرقام العشرية
  static double? evaluate(String rawExpression) {
    final normalized = rawExpression
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('٫', '.')
        .replaceAll('،', '')
        .replaceAll(' ', '')
        .trim();

    if (normalized.isEmpty) return null;

    try {
      final parser = _ExpressionParser(normalized);
      final result = parser.parseExpression();
      if (!parser.isAtEnd || result.isNaN || result.isInfinite) {
        return null;
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  static String formatNumber(double value) {
    if (value == -0.0) value = 0.0;
    if (value == value.roundToDouble() && value.abs() < 1e14) {
      return value.toInt().toString();
    }
    final fixed = value.toStringAsFixed(10);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}

class _ExpressionParser {
  _ExpressionParser(this.input);

  final String input;
  int _pos = 0;

  bool get isAtEnd => _pos >= input.length;

  String get _current => input[_pos];

  double parseExpression() {
    double value = _parseTerm();
    while (!isAtEnd && (_current == '+' || _current == '-')) {
      final op = _current;
      _pos++;
      final right = _parseTerm();
      value = op == '+' ? value + right : value - right;
    }
    return value;
  }

  double _parseTerm() {
    double value = _parseUnary();
    while (!isAtEnd && (_current == '*' || _current == '/')) {
      final op = _current;
      _pos++;
      final right = _parseUnary();
      if (op == '*') {
        value *= right;
      } else {
        if (right == 0) throw const FormatException('division by zero');
        value /= right;
      }
    }
    return value;
  }

  double _parseUnary() {
    if (!isAtEnd && _current == '+') {
      _pos++;
      return _parseUnary();
    }
    if (!isAtEnd && _current == '-') {
      _pos++;
      return -_parseUnary();
    }
    double value = _parsePrimary();
    while (!isAtEnd && _current == '%') {
      _pos++;
      value /= 100.0;
    }
    return value;
  }

  double _parsePrimary() {
    if (isAtEnd) throw const FormatException('unexpected end');

    if (_current == '(') {
      _pos++;
      final value = parseExpression();
      if (isAtEnd || _current != ')') {
        throw const FormatException('missing closing parenthesis');
      }
      _pos++;
      return value;
    }

    final start = _pos;
    bool hasDot = false;
    while (!isAtEnd) {
      final ch = _current;
      if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        _pos++;
      } else if (ch == '.' && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }

    if (_pos == start) {
      throw const FormatException('expected number');
    }

    return double.parse(input.substring(start, _pos));
  }
}
