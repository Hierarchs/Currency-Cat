import 'dart:math';

import 'package:conversion_cat/logic/baking.dart';
import 'package:conversion_cat/logic/conversion.dart';
import 'package:conversion_cat/logic/folder.dart';
import 'package:conversion_cat/logic/rates.dart';
import 'package:conversion_cat/logic/split.dart';
import 'package:flutter_test/flutter_test.dart';

Rates day(int d, {double jpy = 150}) => Rates(DateTime.utc(2026, 12, d), {
  'usd': 1, 'eur': .5, 'gbp': .4, 'jpy': jpy, //
  'xau': .00025, 'xag': .02, 'xpt': .001, 'xpd': .001,
});

var _id = 0;
SavedConversion saved(
  Conversion c, {
  int on = 1,
  Rates? rates,
  String note = '',
}) => SavedConversion.now(
  c,
  rates ?? day(on),
  id: ++_id,
  date: DateTime(2026, 12, on),
  note: note,
);
Conversion yen(double v) => Conversion(Kind.currency, v, 'JPY', 'USD');

const japan = Folder(id: 1, name: 'Japan', currency: 'USD');

void main() {
  test('adds up spending, each at the rate from its own day', () {
    final f = japan.adding([
      saved(yen(1500), on: 1),
      saved(yen(1500), on: 2, rates: day(2, jpy: 100)),
    ], day(3, jpy: 999));
    expect(f.spent, 25); // 10 + 15, whatever today's rate is.
    expect(f.spentLocally, '3,000 JPY');
    expect(f.items.first.date.day, 2);
  });

  test('counts either direction, metals and already-home money', () {
    final f = japan.adding([
      saved(const Conversion(Kind.currency, 20, 'USD', 'JPY')),
      saved(const Conversion(Kind.metals, 1, 'ozt', 'EUR', of: 'XAU')),
      saved(const Conversion(Kind.currency, 5, 'USD', 'USD')),
    ], day(1));
    expect(f.spent, 20 + 4000 + 5);
    expect(f.spentLocally, null);
  });

  test('a conversion that never involved the folder currency still counts', () {
    final f = japan
        .adding([
          saved(const Conversion(Kind.currency, 10, 'GBP', 'JPY')),
        ], day(1))
        .copyWith(currency: 'EUR');
    // Not valued yet in the new currency, until the rate is filled in.
    expect(f.hasSpending, false);
    final filled = f.copyWith(
      items: [for (final s in f.items) s.withCurrency('EUR', day(1))],
    );
    expect(filled.spent, 12.5);
  });

  test('the total always matches the rounded amounts in the list', () {
    final random = Random(3);
    for (var run = 0; run < 300; run++) {
      final f = japan.adding([
        for (var i = 0; i < 40; i++) saved(yen(random.nextInt(90000) + 1.0)),
      ], day(1, jpy: 156.37));
      final shown = f.items.fold(
        0,
        (t, s) =>
            t +
            (double.parse(f.valueOf(s).replaceAll(RegExp('[, USD]'), '')) * 100)
                .round(),
      );
      expect((f.spent * 100).round(), shown);
    }
  });

  test('adds up measurements, even in different units', () {
    final flour = ingredients.first.name;
    final f = japan.adding([
      saved(const Conversion(Kind.distance, 1, 'mi', 'km'), on: 1),
      saved(const Conversion(Kind.distance, 5, 'km', 'mi'), on: 2),
      saved(const Conversion(Kind.volume, 1, 'gal', 'l', system: 'uk')),
      saved(Conversion(Kind.baking, 1, 'cup', 'g', of: flour)),
      saved(Conversion(Kind.baking, 60, 'g', 'cup', of: flour)),
      saved(const Conversion(Kind.oven, 350, 'F', 'C')),
    ], day(1));
    expect(f.hasSpending, false);
    expect(f.measured, [
      ('Distance', '4.107 mi (6.609 km)'),
      ('Volume', '4.546 L (1 gal)'),
      (flour, '180 g'),
    ]);
  });

  test('survives saving, keeping its rates, and skips broken items', () {
    final f = japan.adding([
      saved(yen(1500), note: 'Ramen'),
      saved(const Conversion(Kind.weight, 2, 'kg', 'lb')),
    ], day(1));
    final back = Folder.tryDecode(f.encode())!;
    expect(back.encode(), f.encode());
    expect(back.spent, 10);
    expect(back.items.map((s) => s.note), contains('Ramen'));

    final broken = Folder.tryDecode(
      f.encode().replaceFirst('kind\\":\\"weight', 'kind\\":\\"mood'),
    )!;
    expect(broken.items, hasLength(1));
    expect(Folder.tryDecode('nope'), null);
  });

  test('summary is ready to paste into a chat', () {
    final f = japan.adding([saved(yen(1500), note: 'Ramen')], day(1));
    expect(
      f.summary,
      'Japan\nTotal spent: 10.00 USD\n\n1 Dec: Ramen, 1,500 JPY = 10.00 USD',
    );
  });

  BillSplit dinner({double bill = 9000, String title = 'Sushi'}) => BillSplit(
    id: 77,
    title: title,
    date: DateTime(2026, 12, 2),
    currency: 'JPY',
    bill: bill,
    people: const [SplitPerson('You'), SplitPerson('Alex'), SplitPerson('Sam')],
  );
  SavedConversion share(BillSplit s, int person) =>
      SavedConversion.ofSplit(s, person, 'USD', day(2), id: ++_id);

  test('a share of a bill counts toward the total', () {
    final f = japan.adding([saved(yen(1500)), share(dinner(), 0)], day(3));
    expect(f.spent, 10 + 20);
    expect(f.spentLocally, '4,500 JPY');
    expect(f.items.first.note, 'Sushi');
    expect(f.items.first.question, '3,000 JPY, your share');
    expect(
      share(dinner(), BillSplit.wholeBill).question,
      '9,000 JPY, whole bill',
    );
  });

  test('the same bill never counts twice in one folder', () {
    final f = japan.adding([share(dinner(), 0)], day(2)).adding([
      share(dinner(), BillSplit.wholeBill),
    ], day(2));
    expect(f.items, hasLength(1));
    expect(f.spent, 60);
  });

  test('a filed share follows edits to its bill, at the original rate', () {
    final item = share(dinner(), 1);
    final after = item.afterEdit(
      dinner(),
      dinner(bill: 18000, title: 'Big sushi'),
      day(9, jpy: 1),
    );
    expect(after.moneyIn('USD'), 40);
    expect((after.id, after.note), (item.id, 'Big sushi'));
    expect(
      item
          .copyWith(note: 'Mine')
          .afterEdit(dinner(), dinner(title: 'X'), day(9))
          .note,
      'Mine',
    );
    // Taken off the bill: what was filed stays.
    final two = BillSplit(
      id: 77,
      title: 'Sushi',
      date: DateTime(2026),
      currency: 'JPY',
      bill: 1,
      people: const [SplitPerson('You')],
    );
    expect(item.afterEdit(dinner(), two, day(9)), same(item));
    // Another bill entirely.
    expect(saved(yen(5)).afterEdit(dinner(), dinner(), day(9)).split, null);
  });

  test('bill shares survive saving', () {
    final f = japan.adding([share(dinner(), 1), saved(yen(100))], day(2));
    final back = Folder.tryDecode(f.encode())!;
    expect(back.encode(), f.encode());
    expect(back.holdsSplit(77), true);
    expect(back.items.first.question, "3,000 JPY, Alex's share");
  });
}
