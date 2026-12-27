import 'units.dart';

/// One day's rates. [perUsd] holds units per US dollar with lowercase keys;
/// metals are in troy ounces.
class Rates {
  const Rates(this.date, this.perUsd);
  final DateTime date;
  final Map<String, double> perUsd;

  /// Throws [FormatException] unless this is a complete, sane rate table, so
  /// a bad download can never replace good saved rates.
  factory Rates.fromJson(Object? json) {
    if (json is! Map || json['usd'] is! Map || json['date'] is! String) {
      throw const FormatException('Not a rate table');
    }
    final date = DateTime.parse('${json['date']}T00:00:00Z');
    final rates = <String, double>{
      for (final e in (json['usd'] as Map).entries)
        if (e.value is num && e.value > 0 && (e.value as num).isFinite)
          e.key as String: (e.value as num).toDouble(),
    };
    for (final k in ['usd', 'eur', 'gbp', 'jpy', 'xau', 'xag', 'xpt', 'xpd']) {
      if (!rates.containsKey(k)) throw FormatException('Missing $k');
    }
    return Rates(date, rates);
  }

  Map<String, Object> toJson() => {
    'date': date.toIso8601String().substring(0, 10),
    'usd': perUsd,
  };

  bool has(String code) => perUsd.containsKey(code.toLowerCase());

  /// How much one US dollar buys.
  double of(String code) => perUsd[code.toLowerCase()]!;

  double convert(double amount, String from, String to) =>
      amount * of(to) / of(from);
}

enum Metal {
  gold('Gold', 'XAU'),
  silver('Silver', 'XAG'),
  platinum('Platinum', 'XPT'),
  palladium('Palladium', 'XPD');

  const Metal(this.label, this.code);
  final String label, code;
}

const goldKarats = [24, 22, 18, 14];

/// Market value of [weight] of a metal. [purity] is 0 to 1.
double metalValue(
  Rates rates,
  Metal metal,
  double weight,
  Unit unit,
  double purity,
  String currency,
) => rates.convert(
  convertUnit(weight, unit, troyOunce) * purity,
  metal.code,
  currency,
);

/// How much metal of that [purity] an [amount] of money is worth.
double metalWeight(
  Rates rates,
  Metal metal,
  double amount,
  Unit unit,
  double purity,
  String currency,
) => convertUnit(
  rates.convert(amount, currency, metal.code) / purity,
  troyOunce,
  unit,
);
