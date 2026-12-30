import 'package:conversion_cat/logic/baking.dart';
import 'package:conversion_cat/logic/numbers.dart';
import 'package:conversion_cat/logic/rates.dart';
import 'package:conversion_cat/logic/units.dart';
import 'package:flutter_test/flutter_test.dart';

final rates = Rates(DateTime.utc(2026), {
  'usd': 1, 'eur': .5, 'gbp': .4, 'jpy': 150, //
  'xau': .00025, 'xag': .02, 'xpt': .001, 'xpd': .001,
});

void main() {
  test('parses the ways people type numbers', () {
    const cases = {
      '12.5': 12.5, '12,5': 12.5, '1,234': 1234.0, '1,234.50': 1234.5, //
      '1.234,50': 1234.5, '1 234': 1234.0, '0,125': .125, '1/2': .5,
      '1 1/2': 1.5, '1½': 1.5, '2 ¼': 2.25, '5.': 5.0, '.5': .5,
    };
    cases.forEach((s, v) => expect(parseAmount(s), v, reason: s));
    for (final s in ['', ' ', '.', '1/0', '1.2.3', '-4', 'abc', '/']) {
      expect(parseAmount(s), null, reason: s);
    }
  });

  test('formats numbers', () {
    expect(formatNumber(0), '0');
    expect(formatNumber(2.2046226), '2.20462');
    expect(formatNumber(1234567.8), '1,234,568');
    expect(formatNumber(.000001), '0.000001');
    expect(formatMoney(1234.5, 'USD'), '1,234.50');
    expect(formatMoney(16191.67, 'JPY'), '16,192');
    expect(formatMoney(.0062, 'USD'), '0.0062');
    expect(formatKitchen(1.5), '1 ½');
    expect(formatKitchen(1 / 3), '⅓');
    expect(formatKitchen(1.999), '2');
    expect(formatKitchen(.001), '0.001');
  });

  test('converts units', () {
    double conv(List<Unit> l, double v, String a, String b) => convertUnit(
      v,
      l.firstWhere((u) => u.id == a),
      l.firstWhere((u) => u.id == b),
    );
    expect(conv(weightUnits, 1, 'kg', 'lb'), closeTo(2.204623, 1e-6));
    expect(conv(weightUnits, 1, 'st', 'lb'), closeTo(14, 1e-9));
    expect(conv(distanceUnits, 1, 'mi', 'km'), closeTo(1.609344, 1e-9));
    expect(conv(distanceUnits, 1, 'mi', 'ft'), closeTo(5280, 1e-6));
    expect(conv(usVolumeUnits, 1, 'gal', 'l'), closeTo(3.785412, 1e-6));
    expect(conv(usVolumeUnits, 1, 'gal', 'cup'), closeTo(16, 1e-6));
    expect(conv(ukVolumeUnits, 1, 'gal', 'l'), closeTo(4.54609, 1e-9));
    expect(conv(ukVolumeUnits, 1, 'gal', 'pt'), closeTo(8, 1e-9));
  });

  test('converts currency through USD', () {
    expect(rates.convert(10, 'EUR', 'USD'), 20);
    expect(rates.convert(10, 'EUR', 'JPY'), 3000);
  });

  test('values metals both ways, with purity', () {
    double value(double w, Unit u, double p) =>
        metalValue(rates, Metal.gold, w, u, p, 'USD');
    expect(value(1, troyOunce, 1), closeTo(4000, 1e-6));
    expect(value(31.1034768, metalWeightUnits[0], 1), closeTo(4000, 1e-6));
    expect(value(1, troyOunce, 18 / 24), closeTo(3000, 1e-6));
    expect(
      metalWeight(rates, Metal.gold, 3000, troyOunce, 18 / 24, 'USD'),
      closeTo(1, 1e-9),
    );
  });

  test('converts baking measures', () {
    Ingredient ing(String n) =>
        ingredients.firstWhere((i) => i.name.startsWith(n));
    double g(String i, MeasureSystem s) =>
        convertIngredient(1, 'cup', 'g', ing(i), s);
    expect(g('All-purpose', MeasureSystem.us), closeTo(120, 1e-9));
    expect(g('Granulated', MeasureSystem.us), closeTo(198, 1e-9));
    expect(g('Water', MeasureSystem.metric), closeTo(250, 1e-9));
    expect(
      convertIngredient(1, 'cup', 'tbsp', ing('Butter'), MeasureSystem.us),
      closeTo(16, 1e-6),
    );
    expect(fToC(350).round(), 177);
    expect(nearestGasMark(fToC(350))!.gas, '4');
    expect(nearestGasMark(20), null);
  });
}
