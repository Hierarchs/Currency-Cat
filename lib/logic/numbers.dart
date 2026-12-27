import 'package:intl/intl.dart';

/// Reads what people actually type: `12.5`, `12,5`, `1,234.50`, `1/2`,
/// `1 1/2` and `1½`. Returns null when it isn't a non-negative number.
double? parseAmount(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  const glyphs = {
    '¼': '1/4', '½': '1/2', '¾': '3/4', '⅓': '1/3', '⅔': '2/3', '⅛': '1/8', //
    '⅜': '3/8', '⅝': '5/8', '⅞': '7/8',
  };
  glyphs.forEach((g, f) => s = s.replaceAll(g, ' $f'));
  s = s.trim();

  final frac = RegExp(r'^(?:(\d+)\s+)?(\d+)\s*/\s*(\d+)$').firstMatch(s);
  if (frac != null) {
    final den = double.parse(frac[3]!);
    if (den == 0) return null;
    return double.parse(frac[1] ?? '0') + double.parse(frac[2]!) / den;
  }

  s = s.replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^[\d.,]+$').hasMatch(s)) return null;
  final comma = s.lastIndexOf(','), dot = s.lastIndexOf('.');
  if (comma >= 0 && dot >= 0) {
    // Whichever comes last is the decimal point.
    s = comma > dot
        ? s.replaceAll('.', '').replaceAll(',', '.')
        : s.replaceAll(',', '');
  } else if (comma >= 0) {
    // "1,234" and "1,234,567" are thousands; "12,5" is a decimal comma.
    s = RegExp(r'^[1-9]\d{0,2}(,\d{3})+$').hasMatch(s)
        ? s.replaceAll(',', '')
        : s.replaceAll(',', '.');
  }
  final v = double.tryParse(s);
  return v != null && v.isFinite ? v : null;
}

/// Up to [digits] significant figures, never dropping whole-number digits.
String formatNumber(double v, {int digits = 6}) {
  if (v == 0) return '0';
  final a = v.abs();
  if (a >= 1e15 || a < 1e-9) {
    return v.toStringAsExponential(3);
  }
  var decimals = 0;
  for (var x = a; x < _pow10(digits - 1) && decimals < 14; x *= 10) {
    decimals++;
  }
  return NumberFormat(
    decimals == 0 ? '#,##0' : '#,##0.${'#' * decimals}',
    'en_US',
  ).format(v);
}

double _pow10(int n) {
  var r = 1.0;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

const _noCents = {
  'BIF', 'CLP', 'DJF', 'GNF', 'IDR', 'IRR', 'ISK', 'JPY', 'KMF', 'KRW', //
  'LAK', 'LBP', 'PYG', 'RWF', 'UGX', 'VND', 'VUV', 'XAF', 'XOF', 'XPF',
};

/// Money without a symbol. Tiny values keep enough digits to be useful.
String formatMoney(double v, String code) {
  if (v != 0 && v.abs() < 1) return formatNumber(v, digits: 4);
  final whole = _noCents.contains(code) && v.abs() >= 100;
  return NumberFormat(whole ? '#,##0' : '#,##0.00', 'en_US').format(v);
}

/// Decimal places people actually use when paying in a currency.
int currencyDecimals(String code) => _noCents.contains(code)
    ? 0
    : const {'BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'}.contains(code)
    ? 3
    : 2;

/// How many of the smallest coin make one unit: 100 for dollars, 1 for yen.
double cashScale(String code) => _pow10(currencyDecimals(code));

/// An amount you could hand over, always with the currency's full decimals.
String formatCash(double v, String code) => NumberFormat.decimalPatternDigits(
  locale: 'en_US',
  decimalDigits: currencyDecimals(code),
).format(v);

/// A number as someone would type it, which [parseAmount] reads back exactly.
String plainNumber(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toStringAsFixed(0);
  final s = v.toString();
  return s.contains('e') ? v.toStringAsFixed(12) : s;
}

/// Kitchen-friendly fraction ("1 ½") when [v] is close to one, else decimal.
String formatKitchen(double v) {
  final fr = <double, String>{
    0.0: '', 1 / 8: '⅛', 1 / 4: '¼', 1 / 3: '⅓', 3 / 8: '⅜', 1 / 2: '½', //
    5 / 8: '⅝', 2 / 3: '⅔', 3 / 4: '¾', 7 / 8: '⅞', 1.0: '',
  };
  for (final e in fr.entries) {
    final whole = v.floor() + (e.key == 1.0 ? 1 : 0);
    if (((v - v.floor()) - e.key).abs() < 0.005) {
      if (whole == 0 && e.value.isEmpty) break;
      return [
        if (whole > 0) formatNumber(whole.toDouble()),
        e.value,
      ].where((s) => s.isNotEmpty).join(' ');
    }
  }
  return formatNumber(v, digits: v < 10 ? 3 : 4);
}
