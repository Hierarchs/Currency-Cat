import 'package:conversion_cat/logic/baking.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/numbers.dart';
import 'package:conversion_cat/logic/rates.dart';
import 'package:flutter_test/flutter_test.dart';

final rates = Rates(DateTime.utc(2026), {
  'usd': 1, 'eur': .5, 'gbp': .4, 'jpy': 150, //
  'xau': .00025, 'xag': .02, 'xpt': .001, 'xpd': .001,
});
final flour = ingredients.first.name;

final cases = <(Conversion, String, String)>[
  (const Conversion(Kind.currency, 100, 'USD', 'EUR'), '100 USD', '50.00 EUR'),
  (
    const Conversion(Kind.metals, 1, 'ozt', 'USD', of: 'XAU', karat: 18),
    '1 oz t 18k gold',
    '3,000.00 USD',
  ),
  (
    const Conversion(Kind.metals, 100, 'USD', 'ozt', of: 'XAG'),
    '100 USD in silver',
    '2 oz t',
  ),
  (
    Conversion(Kind.baking, 1.5, 'cup', 'g', of: flour),
    '1 ½ cup all-purpose (plain) flour',
    '180 g',
  ),
  (
    Conversion(Kind.baking, 60, 'g', 'cup', of: flour, system: 'metric'),
    '60 g all-purpose (plain) flour (metric)',
    '0.473 cup',
  ),
  (const Conversion(Kind.oven, 350, 'F', 'C'), '350 °F', '177 °C'),
  (const Conversion(Kind.weight, 1, 'st', 'lb'), '1 st', '14 lb'),
  (const Conversion(Kind.distance, 5, 'km', 'mi'), '5 km', '3.10686 mi'),
  (
    const Conversion(Kind.volume, 1, 'gal', 'l', system: 'uk'),
    '1 gal (UK)',
    '4.54609 L',
  ),
];

void main() {
  test('favorites read clearly and survive being saved', () {
    for (final (c, question, answer) in cases) {
      expect(c.question, question);
      expect(c.answer(rates), answer);
      expect(Conversion.tryDecode(c.encode()), c);
      expect(c.usableWith(rates), true);
    }
  });

  test('amounts go back into the text box exactly', () {
    for (final a in [
      100.0,
      1.5,
      1 / 3,
      .333,
      0.1,
      1234.56,
      1e-7,
      123456789.25,
    ]) {
      for (final c in [
        Conversion(Kind.baking, a, 'cup', 'g', of: flour),
        Conversion(Kind.weight, a, 'kg', 'lb'),
      ]) {
        expect(parseAmount(c.amountText), closeTo(a, 1e-9), reason: '$a');
      }
    }
  });

  test('unreadable or unknown saved favorites are skipped', () {
    final good = cases.last.$1.encode();
    for (final bad in [
      '',
      '{}',
      'not json',
      good.replaceFirst('volume', 'time'),
      good.replaceFirst('"gal"', '"bucket"'),
    ]) {
      expect(Conversion.tryDecode(bad), null, reason: bad);
    }
    expect(
      const Conversion(Kind.currency, 1, 'USD', 'ZZZ').usableWith(rates),
      false,
    );
  });
}
