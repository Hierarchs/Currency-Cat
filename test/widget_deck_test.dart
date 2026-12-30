import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:conversion_cat/data/home_widget.dart';
import 'package:conversion_cat/logic/baking.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/numbers.dart';
import 'package:conversion_cat/logic/rates.dart';
import 'package:conversion_cat/logic/units.dart';
import 'package:conversion_cat/logic/widget_deck.dart';
import 'package:flutter_test/flutter_test.dart';

final _rates = Rates(DateTime.utc(2026, 12, 27), const {
  'usd': 1, 'eur': .93236, 'gbp': .7814, 'jpy': 161.92, 'kwd': .30771, //
  'krw': 1391.35, 'aed': 3.6725, 'btc': .0000104, 'irr': 42105.7,
  'xau': .00027475, 'xag': .0331, 'xpt': .00102, 'xpd': .00098,
});

final _flour = ingredients.first.name, _honey = ingredients[12].name;

/// At least one of everything that's worked out or written differently.
final _conversions = [
  const Conversion(Kind.currency, 100, 'USD', 'JPY'),
  const Conversion(Kind.currency, 2400, 'JPY', 'USD'),
  const Conversion(Kind.currency, 12.5, 'EUR', 'KWD'),
  const Conversion(Kind.currency, 1, 'AED', 'USD'),
  const Conversion(Kind.currency, 50000, 'KRW', 'BTC'),
  const Conversion(Kind.metals, 10, 'g', 'USD', of: 'XAU', karat: 18),
  const Conversion(Kind.metals, 5000, 'IRR', 'ozt', of: 'XAG'),
  const Conversion(Kind.metals, 1, 'kg', 'JPY', of: 'XPT'),
  Conversion(Kind.baking, 1.5, 'cup', 'g', of: _flour),
  Conversion(Kind.baking, 1 / 3, 'cup', 'tbsp', of: _honey, system: 'uk'),
  Conversion(Kind.baking, 250, 'ml', 'oz', of: _honey, system: 'metric'),
  const Conversion(Kind.oven, 350, 'F', 'C'),
];
final _more = [
  const Conversion(Kind.weight, 1, 'kg', 'lb'),
  const Conversion(Kind.weight, 11, 'st', 'mg'),
  const Conversion(Kind.distance, 5, 'km', 'mi'),
  const Conversion(Kind.distance, 6, 'ft', 'mm'),
  const Conversion(Kind.volume, 1, 'l', 'gal'),
  const Conversion(Kind.volume, .5, 'cup', 'floz', system: 'uk'),
];

const _typed = [
  '0', '1', '2', '3', '10', '32', '100', '212', '350', '999.995', '1234.56', //
  '0.', '0.001', '0.125', '0.25', '0.5', '1.005', '1.115', '2.675', '12.5',
  '33.335', '9999999999', '1250000',
];

/// Things that can be picked on the widget itself: every pair of units, and
/// some of the ingredients, metals and currencies.
List<Conversion> _picks() {
  const money = ['USD', 'EUR', 'JPY', 'KWD', 'IRR'];
  return [
    for (final a in money)
      for (final b in money)
        if (a != b) Conversion(Kind.currency, 1, a, b),
    for (final kind in [Kind.weight, Kind.distance, Kind.volume])
      for (final system in kind == Kind.volume ? ['us', 'uk'] : ['us'])
        for (final a in unitsFor(kind, system: system))
          for (final b in unitsFor(kind, system: system))
            if (a != b) Conversion(kind, 1, a.id, b.id, system: system),
    for (final system in MeasureSystem.values)
      for (final a in kitchenUnits.keys)
        for (final b in kitchenUnits.keys)
          if (a != b)
            for (final of in [_flour, _honey])
              Conversion(Kind.baking, 1, a, b, of: of, system: system.name),
    for (final u in metalWeightUnits)
      for (final code in money)
        for (final (of, karat) in const [
          ('XAU', 24), ('XAU', 14), ('XAG', 24), ('XPD', 24), //
        ]) ...[
          Conversion(Kind.metals, 1, u.id, code, of: of, karat: karat),
          Conversion(Kind.metals, 1, code, u.id, of: of, karat: karat),
        ],
    const Conversion(Kind.oven, 1, 'F', 'C'),
    const Conversion(Kind.oven, 1, 'C', 'F'),
  ];
}

void main() {
  // The Android tests check the widget's own answers against this file. After
  // a deliberate change to how answers look, delete it and run this again.
  test('the widget is tested against what the app really says', () {
    final random = Random(7);
    final cases = {
      'decks': [
        for (final list in [_conversions, _more])
          {
            'deck': encodeDeck(list, _rates, pinned: ['THB', 'USD', 'KWD']),
            'favorites': [
              for (final c in list)
                [
                  for (final side in [c, c.swapped])
                    {
                      'preset': [
                        '${side.amountShown} ${side.fromSymbol}',
                        side.answer(_rates),
                        side.each(_rates),
                      ],
                      'typed': {
                        for (final t in [
                          ..._typed,
                          for (var i = 0; i < 12; i++)
                            '${random.nextInt(pow(10, 1 + i % 7).toInt())}'
                                '.${random.nextInt(100)}',
                        ])
                          t: side
                              .withAmount(
                                double.parse(t.endsWith('.') ? '${t}0' : t),
                              )
                              .answer(_rates),
                      },
                    },
                ],
            ],
          },
      ],
      'picks': [
        for (final c in _picks())
          [
            c.encode(),
            for (final v in [1, 12.5, 350])
              c.withAmount(v + 0.0).answer(_rates),
            c.each(_rates),
          ],
      ],
    };
    final file = File('android/app/src/test/resources/widget_cases.json');
    final now = const JsonEncoder.withIndent(' ').convert(cases);
    if (!file.existsSync()) file.writeAsStringSync('$now\n');
    expect(file.readAsStringSync().trim(), now);
  });

  Map<String, dynamic> deck(
    List<Conversion> favorites, {
    List<String> pinned = const [],
    Map<String, String> choices = const {},
  }) => jsonDecode(
    encodeDeck(
      favorites,
      _rates,
      pinned: pinned,
      choice: (key, fallback) => choices[key] ?? fallback,
    ),
  );
  Map<String, dynamic> job(Map<String, dynamic> deck, String id) =>
      (deck['jobs'] as List).singleWhere((j) => j['id'] == id);

  test('without favorites it starts with the home page suggestions', () {
    final d = deck([]);
    expect(d['favorites'], hasLength(starterConversions.length));
    expect(d['day'], '27 Dec');
    expect(d['date'], '2026-12-27');
  });

  test('leaves out favorites without a rate, and stops at twelve', () {
    final d = deck([
      const Conversion(Kind.currency, 1, 'USD', 'XXX'),
      for (var i = 1; i < 20; i++)
        Conversion(Kind.distance, i.toDouble(), 'km', 'mi'),
    ]);
    expect(d['favorites'], hasLength(12));
    expect(d['favorites'][0]['plain'], '1');
    expect(d['favorites'][0]['job'], 'distance');
  });

  test('pinned currencies come first, and none are missing', () {
    final d = deck([], pinned: ['KWD', 'XXX', 'JPY']);
    final money = [for (final m in d['money']) m['id']];
    expect(money.take(4), ['KWD', 'JPY', 'USD', 'EUR']);
    expect(money, containsAll(['AED', 'IRR']));
    expect(money.toSet(), hasLength(money.length));
    // Only some fit on the widget, but every pin is one of them.
    expect(d['offered'], lessThan(money.length));
    expect(d['offered'], greaterThanOrEqualTo(3));
  });

  test('every converter starts the way it was last used in the app', () {
    final d = deck(
      [],
      choices: {
        'from': 'GBP', 'to': 'JPY', 'metal_currency': 'EUR', //
        'weight_from': 'st', 'weight_to': 'kg', 'distance_from': 'junk',
        'volume_system': 'uk', 'baking_system': 'metric',
      },
    );
    List<Object?> ends(String id) => [job(d, id)['from'], job(d, id)['to']];
    expect(ends('currency'), ['GBP', 'JPY']);
    expect(ends('weight'), ['st', 'kg']);
    expect(ends('distance'), ['km', 'mi']);
    expect(ends('metals'), ['ozt', 'EUR']);
    expect(job(d, 'volume-uk')['title'], 'Volume (UK)');
    expect(job(d, 'baking-metric')['title'], 'Ingredients (metric)');
    expect(
      [
        for (final j in d['jobs'])
          if (j['listed']) j['title'],
      ],
      [
        'Currency', 'Ingredients (metric)', 'Volume (UK)', 'Oven', 'Weight', //
        'Distance', 'Metals',
      ],
    );
    // The first suggestion uses US cups, so those are there without being
    // offered.
    expect(job(d, 'baking-us')['listed'], false);
    // Never the same currency twice.
    final same = deck([], choices: {'from': 'EUR', 'to': 'EUR'});
    expect(job(same, 'currency')['to'], 'USD');
  });

  test('taps on the widget open the conversion, and junk is ignored', () {
    Uri tap(String c) =>
        Uri(scheme: 'conversioncat', host: 'open', queryParameters: {'c': c});
    for (final c in [..._conversions, ..._more]) {
      expect((decodeWidgetTap(tap(c.encode())) as ConversionTap).conversion, c);
      expect(parseAmount(c.amountText), closeTo(c.amount, 1e-9));
    }
    expect(decodeWidgetTap(tap('{"kind":"rm -rf"}')), null);
    expect(decodeWidgetTap(Uri.parse('conversioncat://open')), null);
    expect(
      decodeWidgetTap(Uri.parse('conversioncat://settings')),
      isA<SettingsTap>(),
    );
  });
}
