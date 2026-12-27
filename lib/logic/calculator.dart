/// A pocket calculator. The expression is kept as the text the user sees, such
/// as "12×3.5+(4−1)", and [pressKey] keeps it well formed as keys come in.
library;

const calcOperators = '+−×÷';
final _endsValue = RegExp(r'[\d.)%]$');

/// The expression after pressing [key]: a digit, an operator, or one of
/// `.`, `%`, `( )`, `⌫` and `C`.
String pressKey(String expr, String key) {
  if (key == 'C') return '';
  if (key == '⌫') {
    return expr.isEmpty ? '' : expr.substring(0, expr.length - 1);
  }
  if (expr.length >= 60) return expr;
  final last = expr.isEmpty ? '' : expr[expr.length - 1];
  final number = RegExp(r'[\d.]*$').stringMatch(expr)!;

  if (key == '( )') {
    final open = '('.allMatches(expr).length - ')'.allMatches(expr).length;
    if (_endsValue.hasMatch(expr)) return open > 0 ? '$expr)' : '$expr×(';
    return '$expr(';
  }
  if (key == '%') return _endsValue.hasMatch(expr) ? '$expr%' : expr;
  if (calcOperators.contains(key)) {
    if (_endsValue.hasMatch(expr)) return '$expr$key';
    // A minus can start a number; anything else needs one before it.
    if (expr.isEmpty || last == '(') return key == '−' ? '$expr−' : expr;
    final before = expr.substring(0, expr.length - 1);
    if (key == '−' && (last == '×' || last == '÷')) return '$expr−';
    return _endsValue.hasMatch(before) ? '$before$key' : expr;
  }

  // Digits and the decimal point.
  if (last == ')' || last == '%') expr = '$expr×';
  if (key == '.') {
    if (number.contains('.')) return expr;
    return number.isEmpty ? '${expr}0.' : '$expr.';
  }
  if (number == '0') return expr.substring(0, expr.length - 1) + key;
  return '$expr$key';
}

/// The value of [expr], or null if there's nothing to work out, the answer is
/// too big, or it divides by zero. Unfinished ends, like "5+" or "(2×3", are
/// read as if they were tidied up first, so a live answer can be shown.
double? calculate(String expr) {
  var s = expr;
  while (s.isNotEmpty && '$calcOperators('.contains(s[s.length - 1])) {
    s = s.substring(0, s.length - 1);
  }
  if (s.isEmpty) return null;
  try {
    final v = _Parser(s).run();
    return v.isFinite && v.abs() < 1e15 ? v : null;
  } on FormatException {
    return null;
  }
}

/// [v] as plain digits, without the stray ends of binary arithmetic, so
/// 0.1+0.2 gives 0.3.
String calcText(double v) {
  // Doubles hold about 15 digits, so big numbers get fewer decimals.
  final whole = v.abs().truncate().toString().length;
  var s = v.toStringAsFixed((15 - whole).clamp(0, 10));
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s.replaceFirst('-', '−');
}

/// Adds thousands separators to every number, for display.
String prettyExpression(String expr) => expr
    .replaceAllMapped(RegExp(r'(\d+)(\.\d*)?'), (m) {
      final whole = m[1]!.replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+$)'),
        (_) => ',',
      );
      return '$whole${m[2] ?? ''}';
    })
    .replaceAllMapped(RegExp(r'(?<=[\d.)%])[+−×÷]'), (m) => ' ${m[0]} ');

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  String get _next => i < s.length ? s[i] : '';

  double run() {
    final v = _sum();
    if (i != s.length) throw const FormatException();
    return v;
  }

  double _sum() {
    var v = _product().$1;
    while (_next == '+' || _next == '−') {
      final sign = s[i++] == '+' ? 1 : -1;
      final (r, percent) = _product();
      // "200+10%" means 10% of the 200, as on a phone calculator.
      v += sign * (percent ? v * r : r);
    }
    return v;
  }

  /// The second value says whether this was nothing but a percentage.
  (double, bool) _product() {
    var (v, percent) = _value();
    while (_next == '×' || _next == '÷') {
      final times = s[i++] == '×';
      final r = _value().$1;
      v = times ? v * r : v / r;
      percent = false;
    }
    return (v, percent);
  }

  (double, bool) _value() {
    if (_next == '−') {
      i++;
      final (v, percent) = _value();
      return (-v, percent);
    }
    double v;
    if (_next == '(') {
      i++;
      v = _sum();
      if (_next == ')') {
        i++;
      } else if (i != s.length) {
        throw const FormatException();
      }
    } else {
      final start = i;
      while (_next.isNotEmpty && '0123456789.'.contains(_next)) {
        i++;
      }
      v = double.parse(s.substring(start, i));
    }
    var percent = false;
    while (_next == '%') {
      i++;
      v /= 100;
      percent = true;
    }
    return (v, percent);
  }
}
