import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:conversion_cat/data/home_widget.dart';
import 'package:conversion_cat/logic/baking.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/numbers.dart';
import 'package:conversion_cat/logic/rates.dart';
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

void main() {
  // The Android tests check the widget's own answers against this file. After
  // a deliberate change to how answers look, delete it and run this again.
  test('the widget is tested against what the app really says', () {
    final random = Random(7);
    final decks = [
      for (final list in [_conversions, _more])
        {
          'deck': encodeDeck(list, _rates),
          'cards': [
            for (final c in list)
              {
                'sides': [
                  for (final side in [c, c.swapped])
                    {
                      'preset': [
                        '${side.amountShown} ${side.fromSymbol}',
                        side.answer(_rates),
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
              },
          ],
        },
    ];
    final file = File('android/app/src/test/resources/widget_cases.json');
    final now = const JsonEncoder.withIndent(' ').convert(decks);
    if (!file.existsSync()) file.writeAsStringSync('$now\n');
    expect(file.readAsStringSync().trim(), now);
  });

  test('without favorites it starts with the home page suggestions', () {
    final deck = jsonDecode(encodeDeck([], _rates)) as List;
    expect(deck, hasLength(starterConversions.length));
    expect(deck.first['title'], 'Rates from 27 Dec');
  });

  test('leaves out favorites without a rate, and stops at twelve', () {
    final deck = jsonDecode(
      encodeDeck([
        const Conversion(Kind.currency, 1, 'USD', 'XXX'),
        for (var i = 1; i < 20; i++)
          Conversion(Kind.distance, i.toDouble(), 'km', 'mi'),
      ], _rates),
    );
    expect(deck, hasLength(12));
    expect(deck.first['plain'], '1');
    expect(deck.first['title'], 'Distance');
  });

  test('titles say what the units leave out', () {
    String title(Conversion c) =>
        (jsonDecode(encodeDeck([c], _rates)) as List).single['title'];
    expect(title(_conversions[5]), '18k gold, 27 Dec');
    expect(title(_conversions[6]), 'Silver, 27 Dec');
    expect(title(_conversions[8]), _flour);
    expect(title(_conversions[9]), '$_honey (UK)');
    expect(title(_more.last), 'Volume (UK)');
  });

  test('taps on the widget open the conversion, and junk is ignored', () {
    Uri tap(String c) =>
        Uri(scheme: 'conversioncat', host: 'open', queryParameters: {'c': c});
    for (final c in [..._conversions, ..._more]) {
      expect(decodeWidgetTap(tap(c.encode())), c);
      expect(parseAmount(c.amountText), closeTo(c.amount, 1e-9));
    }
    expect(decodeWidgetTap(tap('{"kind":"rm -rf"}')), null);
    expect(decodeWidgetTap(Uri.parse('conversioncat://open')), null);
  });
}
