import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:conversion_cat/logic/language.dart';
import 'package:conversion_cat/logic/photo_text.dart';
import 'package:conversion_cat/logic/receipt.dart';
import 'package:flutter_test/flutter_test.dart';

/// What Google's reader found in a picture of a made-up receipt, menu or sign.
/// See test/photos/README.md.
PhotoText photo(String name) => PhotoText.fromJson(
  jsonDecode(File('test/photos/$name.json').readAsStringSync()),
);

/// A straight, well read photo with these rows. Prices go after a `|`.
PhotoText typed(String rows) {
  PhotoLine line(String text, double x, double y) => PhotoLine(text, [
    Offset(x, y),
    Offset(x + text.length * 12, y),
    Offset(x + text.length * 12, y + 24),
    Offset(x, y + 24),
  ]);
  return PhotoText(const Size(800, 1200), [
    for (final (i, row) in rows.trim().split('\n').indexed)
      [
        for (final (part, text) in row.split('|').indexed)
          if (text.trim().isNotEmpty)
            line(text.trim(), part == 0 ? 20 : 600, 20 + i * 34),
      ],
  ]);
}

/// Everything the user would see, as text.
String read(PhotoText p, {String usual = 'USD'}) {
  final r = readReceipt(p, usual: usual);
  String n(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  return [
    '${r.title} (${r.currency})',
    for (final i in r.items) '${i.name}: ${n(i.amount)}',
    if (r.tax != 0) 'tax ${n(r.tax)}',
    if (r.tip != 0) 'tip ${n(r.tip)}',
    'total ${r.total == null ? 'unknown' : n(r.total!)}',
  ].join('\n');
}

void main() {
  // The numbers were checked against what's printed in each picture.
  const receipts = {
    'us_diner': '''
Blue Door Diner (USD)
1 Cheeseburger: 14.50
2 Fish Tacos: 27
1 Caesar Salad: 11.25
3 Iced Tea: 10.50
1 Key Lime Pie: 8
tax 6.32
total 77.57''',
    'us_grocery': '''
Fresh Mart (USD)
Org Bananas: 1.29
Whole Milk 1Gal: 4.19
Pasta Sauce: 7
Paper Towels: 8.99
Store Coupon: -2
Greek Yogurt: 5.49
tax 0.63
total 25.59''',
    'us_gratuity': '''
Harvest Table (USD)
Burrata: 16
Roast Chicken: 29
Short Rib: 34
Side Fries: 9
Glass Pinot Noir: 15
Glass Pinot Noir: 15
tax 10.47
tip 21.24
total 149.71''',
    'us_short': '''
City Parking & Cafe (null)
Coffee: 3.75
Bagel w/ cream cheese: 5.25
Orange juice: 4.50
total 13.50''',
    'uk_pub': '''
The Old Mill (GBP)
2x Fish & Chips: 31.90
1x Sunday Roast: 18.50
2 x Pint Bitter: 11.60
1x Lemonade: 2.95
tip 8.12
total 73.07''',
    'german_bakery': '''
Bäckerei Sommer (EUR)
3 Brezel: 3.60
1 Apfelstrudel: 4.20
2 Cappuccino: 7.80
1 Vollkornbrot: 4.95
total 20.55''',
    'french_cafe': '''
Café Des Arts (EUR)
2 Plat du jour: 33
1 Soupe à l'oignon: 9.50
1 Crème brûlée: 7.80
1 Carafe vin rouge: 14
total 64.30''',
    'spanish_bar': '''
Bar La Plaza (EUR)
2 Tortilla española: 9
1 Jamón ibérico: 16.50
4 Caña: 10
1 Patatas bravas: 6.50
total 42''',
    // Two of the yen signs were read as a 4.
    'japanese_receipt': '''
さくら食堂 (JPY)
ラーメン: 980
鮫子 2点: 960
生ビール: 650
枝豆: 380
tax 297
total 3267''',
    // The words for subtotal and total were both misread.
    'chinese_receipt': '''
老北京面馆 (CNY)
炸酱面: 28
宫保鸡丁: 46
酸辣汤: 18
米饭 x2: 6
tip 9.80
total 107.80''',
    'korean_receipt': '''
한강식당 (KRW)
비빔밥: 11000
불고기: 18000
김치찌개: 9500
콜라 2: 4000
total 42500''',
    // From here on, the rules were written before these were read.
    'us_market': '''
Greenleaf Market (null)
Oat Milk: 4.99
Eggs Lg: 3.79
Avocado: 3.96
Chkn Thigh: 8.06
Sparkling Wtr 12Pk: 6.49
Bottle Dep: 1.20
total 28.49''',
    'us_trattoria': '''
Trattoria Nonna (null)
Margherita Pizza: 18
Rigatoni alla Vodka: 24
Branzino: 36
Tiramisu (2): 22
House Red Btl: 42
Espresso X3: 12
tax 13.67
tip 30.80
total 198.47''',
    'us_bbq': '''
Big Sky Bbq (null)
Brisket Plate: 21
add mac & cheese: 3.50
Pulled Pork Sand: 13.75
Ribs - Full Rack: 32
Kids Meal: 8.50
Lemonade: 3.25
Lemonade: 3.25
tax 6.83
tip 17
total 109.08''',
    'uk_cafe': '''
The Copper Kettle (GBP)
Flat White: 3.60
Flat White: 3.60
Avo Toast: 9.50
Full English: 12.95
Orange Juice: 4.20
total 33.85''',
    'german_inn': '''
Gasthaus Zur Post (EUR)
2x Schweinebraten: 29.80
1x Käsespätzle: 12.50
3x Helles 0,5l: 13.80
1x Apfelschorle: 3.90
Rabatt: -5
total 55''',
    'french_bakery': '''
Boulangerie Martin (null)
Baguette Tradition x2: 2.60
Croissant x4: 5.20
Pain Au Chocolat x2: 3
Tarte Citron: 4.50
total 15.30''',
    'mexican_restaurant': '''
El Rincón de Oaxaca (MXN)
3 Tacos al pastor: 105
2 Tlayuda mixta: 290
4 Agua de jamaica: 140
1 Mezcal: 95
tip 94.50
total 724.50''',
    'japanese_shop': '''
コンビニみどり (JPY)
おにぎり鮭: 150
お茶600ml: 160
サンドイッチ: 320
ホットコーヒー: 120
total 750''',
    'chinese_restaurant': '''
蜀香园 (CNY)
麻婆豆腐: 32
水煮鱼: 88
回锅肉: 46
蒜蓉西兰花: 26
酸梅汤x4: 32
优惠: -24
total 200''',
    'korean_cafe': '''
카페 온기 (KRW)
아메리카노 2: 9000
카페라떼: 5500
치즈케이크: 7000
total 21500''',
    // And these came later still, and are harder.
    'us_grill': '''
Seaside Grill (USD)
Clam Chowder: 9
2 Lobster Roll: 58
Kids Pasta: 8.50
2 Draft Beer: 15
tax 6.34
total 96.84''',
    // Two of the prices, a single digit each, weren't found at all.
    'us_taproom': '''
Corner Taproom (null)
Burger: 14
IPA Pint: 8
tax 3.51
total 42.51''',
    'spanish_market': '''
Mercado Central (EUR)
2 Cana: 5
1 Calamares: 12.80
3 Croquetas: 5.70
1 Pan: 1.20
total 24.70''',
    'uk_grocer': '''
High St Grocer (GBP)
Semi Skimmed 2Pt: 1.45
Sourdough: 2.80
Bananas 0.842kg: 0.93
Mature Cheddar: 3.75
Tomato Soup: 1.10
Tomato Soup: 1.10
MultibUy: 2 for: -0.40
total 10.73''',
    'japanese_supermarket': '''
スーパーさとう (JPY)
牛乳: 198
食バン: 148
りんご3コ: 398
値引: -50
豆腐: 88
tax 62
total 844''',
    'korean_restaurant': '''
서울불고기 (KRW)
돼지갈비 2: 36000
물냉면 1: 10000
소주 3: 15000
total 61000''',
    'german_restaurant': '''
Zum Goldenen Hirsch (EUR)
Wiener Schnitzel: 18.90
Kinderteller: 8.50
Mineralwasser 0,75: 6.20
Weißbier: 4.80
tip 3.60
total 42''',
    'french_bistro': '''
Le Petit Zinc (EUR)
3 x Formule midi: 56.70
1 x Vin blanc 25cl: 8
3 x Café: 7.50
total 72.20''',
    // The last ones, once more written down before they were read. Only 折 is
    // 拆 here, since that's what the reader made of it.
    'us_noodles': '''
Lucky Noodle House (USD)
1x Pho Dac Biet: 15.95
1x Bun Bo Hue: 16.50
2x Spring Rolls: 13
Extra peanut sauce: 0.75
1x Thai Iced Tea: 5.25
tax 4.63
tip 10.29
total 66.37''',
    'us_hardware': '''
Ace Hardware Co (USD)
Wood Screws 2In: 8.99
Paint Roller: 12.49
Led Bulb 4Pk: 15.99
Member Discount: -3.75
tax 2.36
total 36.08''',
    'uk_lunch': '''
Pret Corner (GBP)
Tuna Baguette: 4.75
Porridge: 3.25
Cappuccino: 3.95
Cookie: 2.10
total 14.05''',
    'german_supermarket': '''
Edeka Bauer (EUR)
Bio Milch 1,5%: 1.29
Vollkornnudeln: 0.99
Gouda jung: 3.49
Pfand: 0.25
Orangensaft: 2.19
total 8.21''',
    'spanish_restaurant': '''
Restaurante Mar Azul (EUR)
1 Paella mixta (2 pax): 34
1 Ensalada: 8.50
1 Agua 1L: 2.80
2 Café solo: 3
1 Flan casero: 4.20
total 52.50''',
    'japanese_pub': '''
居酒屋 花火 (JPY)
お通し x4: 1200
刺身盛り合わせ: 1980
唐揚げ: 680
生ビール x5: 3250
ハイボール: 480
tax 834
tip 759
total 9183''',
    'chinese_cafe': '''
星辰咖啡 (CNY)
拿铁(大): 28
美式咖啡: 22
芝士蛋糕: 35
会员拆扣: -8.50
total 76.50''',
    'korean_supermarket': '''
행복마트 (KRW)
우유 1L: 2980
계란 30구: 7490
라면 5개입: 4250
할인: -1000
total 13720''',
  };
  for (final MapEntry(key: name, value: expected) in receipts.entries) {
    test('reads $name', () => expect(read(photo(name)), expected.trim()));
  }

  test('a dollar sign means the dollars you use', () {
    final p = typed('Diner\nSoup | \$4.00\nTotal | \$4.00');
    expect(readReceipt(p, usual: 'CAD').currency, 'CAD');
    expect(readReceipt(p, usual: 'EUR').currency, 'USD');
  });

  test('no total, only a total, or nothing at all', () {
    expect(read(typed('Cafe\nTea | 2.50\nCake | 4.00')), '''
Cafe (null)
Tea: 2.50
Cake: 4
total unknown''');
    expect(read(typed('City Taxi\nTotal | 18.40\nTip | 3.00')), '''
City Taxi (null)
Everything: 18.40
total 18.40''');
    expect(
      readReceipt(typed('Please do not touch'), usual: 'USD').isEmpty,
      true,
    );
    expect(
      readReceipt(const PhotoText(Size(10, 10), []), usual: 'USD').isEmpty,
      true,
    );
  });

  test('keeps the printed total when a price was misread', () {
    final r = readReceipt(
      typed(
        'Cafe\nTea | 2.50\nCake | 9.00\nSubtotal | 6.50\nTax | 0.65\nTotal | 7.15',
      ),
      usual: 'USD',
    );
    expect((r.total, r.tax, r.items.length), (7.15, .65, 2));
  });

  test('dates, times, phone numbers and percents are not prices', () {
    expect(
      read(
        typed('''
Cafe
27.12.2026 | 18.30
Tel | 555 0142
Alcohol | 13.5%
Wine | 6.00
Total | 6.00'''),
      ),
      '''
Cafe (null)
Wine: 6
total 6''',
    );
  });

  test('tax as a percent gives back the same cents', () {
    expect(percentFor(632, 7125), 8.87);
    expect(percentFor(1425, 7125), 20);
    expect(percentFor(0, 7125), 0);
    for (final (part, whole) in [(1, 999999), (77, 1), (863, 10473), (5, 3)]) {
      expect((whole * percentFor(part, whole) / 100).round(), part);
    }
  });

  group('who had what', () {
    test('adds up what each had, and shares the rest', () {
      expect(
        receiptShares(
          [14.5, 27, 18.5],
          [
            {0},
            {1},
            {},
          ],
          2,
          100,
        ),
        [23.75, 36.25],
      );
      expect(
        receiptShares(
          [10],
          [
            {0, 1, 2},
          ],
          3,
          100,
        ),
        [3.34, 3.33, 3.33],
      );
      expect(receiptShares([1000], [{}], 3, 1), [334, 333, 333]);
    });

    test('a discount comes off in proportion', () {
      expect(
        receiptShares(
          [30, 10, -4],
          [
            {0},
            {1},
            {},
          ],
          2,
          100,
        ),
        [27, 9],
      );
      expect(
        receiptShares(
          [30, 10, -4],
          [
            {0},
            {1},
            {1},
          ],
          2,
          100,
        ),
        [30, 6],
      );
    });

    test('ignores people who were taken off again', () {
      expect(
        receiptShares(
          [10, 6],
          [
            {4},
            {0, 4},
          ],
          2,
          100,
        ),
        [11, 5],
      );
    });

    test('always adds up to the bill', () {
      for (var n = 2; n < 9; n++) {
        final amounts = [for (var i = 1; i < 12; i++) i * 3.37, -2.5];
        final who = [
          for (var i = 1; i < 13; i++) {if (i % 3 > 0) i % n},
        ];
        final shares = receiptShares(amounts, who, n, 100);
        int cents(double v) => (v * 100).round();
        expect(
          shares.fold(0, (sum, s) => sum + cents(s)),
          amounts.fold(0, (sum, a) => sum + cents(a)),
        );
      }
    });
  });

  group('photos', () {
    List<String> pieces(String name) => [
      for (final p in photoPieces(photo(name))) p.text,
    ];

    test('joins sentences, but keeps dishes and prices apart', () {
      expect(pieces('spanish_menu'), [
        'MENÚ DEL DÍA',
        'Sopa de lentejas',
        'Pollo asado con patatas',
        'Merluza a la plancha',
        'Arroz con leche',
        'El menú incluye pan, aguay café. Pregunte al camarero por los platos '
            'sin gluten.',
      ]);
      expect(pieces('english_sign'), [
        'Museum closed on Mondays.',
        'Please leave large bags at the front desk.',
      ]);
      expect(pieces('chinese_sign'), hasLength(3));
      expect(pieces('korean_menu'), ['김치볶음밥', '된장찌개', '물은 셀프입니다']);
    });

    test('puts words cut in two back together', () {
      final p = typed('Bitte nicht auf die Rasen-\nflächen treten');
      expect(
        photoPieces(PhotoText(p.size, [p.lines.toList()])).single.text,
        'Bitte nicht auf die Rasenflächen treten',
      );
    });

    test('tells the language', () {
      for (final (name, language) in [
        ('spanish_menu', Language.spanish),
        ('french_sign', Language.french),
        ('german_sign', Language.german),
        ('english_sign', Language.english),
        ('japanese_menu', Language.japanese),
        ('chinese_sign', Language.mandarin),
        ('korean_menu', Language.korean),
        ('japanese_receipt_as_chinese', Language.japanese),
      ]) {
        expect(photoLanguage(photo(name)), language, reason: name);
      }
      expect(photoLanguage(typed('12.50\n13.00')), null);
      // Mostly English, with the Chinese for it.
      final sign = typed('請勿吸煙\nNo smoking anywhere in this building');
      expect(photoLanguage(sign), isNot(Language.mandarin));
      expect(photoLanguage(sign, expected: Script.chinese), Language.mandarin);
    });

    test('knows when the wrong reader was used', () {
      expect(mostlyNumbers(photo('japanese_receipt_as_latin')), true);
      for (final name in receipts.keys) {
        final asian = RegExp('japanese|chinese|korean').hasMatch(name);
        if (!asian) expect(mostlyNumbers(photo(name)), false, reason: name);
      }
      int letters(String name, Script s) => lettersIn(photo(name), s);
      expect(
        letters('korean_receipt', Script.korean),
        greaterThan(letters('korean_receipt_as_japanese', Script.japanese)),
      );
      expect(
        letters('japanese_receipt', Script.japanese),
        greaterThan(letters('japanese_receipt_as_chinese', Script.chinese)),
      );
      expect(letters('chinese_receipt_as_japanese', Script.japanese), 0);
    });
  });
}
