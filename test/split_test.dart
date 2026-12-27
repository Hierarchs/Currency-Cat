import 'dart:math';

import 'package:conversion_cat/logic/numbers.dart';
import 'package:conversion_cat/logic/split.dart';
import 'package:flutter_test/flutter_test.dart';

BillSplit split(
  double bill,
  List<double> values, {
  SplitMode mode = SplitMode.equal,
  double tax = 0,
  double tip = 0,
  String currency = 'USD',
}) => BillSplit(
  id: 1,
  title: 'Dinner',
  date: DateTime(2026, 12, 27),
  currency: currency,
  bill: bill,
  taxPercent: tax,
  tipPercent: tip,
  mode: mode,
  people: [for (final (i, v) in values.indexed) SplitPerson('P${i + 1}', v)],
);

int cents(double v, String currency) =>
    (v * pow(10, currencyDecimals(currency))).round();

void main() {
  test('splits equally and hands out the odd cent', () {
    expect(split(90, [0, 0, 0]).shares, [30, 30, 30]);
    expect(split(100, [0, 0, 0]).shares, [33.34, 33.33, 33.33]);
    expect(split(1000, [0, 0, 0], currency: 'JPY').shares, [334, 333, 333]);
    expect(split(1, [0, 0, 0], currency: 'KWD').shares, [.334, .333, .333]);
  });

  test('tip and tax are both worked out on the bill', () {
    final s = split(80, [0, 0], tax: 10, tip: 20);
    expect((s.tax, s.tip, s.total), (8, 16, 104));
    expect(s.shares, [52, 52]);
  });

  test('by amount: tip and tax follow what each person had', () {
    final s = split(50, [20, 30], mode: SplitMode.amounts, tip: 20);
    expect(s.isComplete, true);
    expect(s.shares, [24, 36]);
    expect(split(50, [20.1, 29.9], mode: SplitMode.amounts).shares, [
      20.1,
      29.9,
    ]);
  });

  test('says what is left to assign, and will not call it complete', () {
    final short = split(50, [20, 10], mode: SplitMode.amounts);
    expect((short.unassigned, short.isComplete), (20, false));
    expect(short.shares, [20, 10]);
    final over = split(50, [70, 40], mode: SplitMode.percent);
    expect((over.unassigned, over.isComplete), (-10, false));
    expect(split(0, [0, 0]).isComplete, false);
    expect(split(50, [0, 0], mode: SplitMode.percent).shares, [0, 0]);
  });

  test('by percent', () {
    final s = split(80, [50, 25, 25], mode: SplitMode.percent);
    expect(s.shares, [40, 20, 20]);
    expect(
      split(10, [33.33, 33.33, 33.34], mode: SplitMode.percent).isComplete,
      true,
    );
  });

  test('shares always add up to exactly the total', () {
    final random = Random(7);
    var complete = 0;
    for (var run = 0; run < 30000; run++) {
      final currency = ['USD', 'JPY', 'KWD'][run % 3];
      final scale = pow(10, currencyDecimals(currency));
      final n = 2 + random.nextInt(12);
      final mode = SplitMode.values[random.nextInt(3)];
      final had = [for (var i = 0; i < n; i++) random.nextInt(500000) / scale];
      final parts = [
        for (var i = 0; i < n - 1; i++) random.nextInt(10000 ~/ n),
      ];
      final percents = [
        for (final p in parts) p / 100,
        (10000 - parts.fold(0, (a, b) => a + b)) / 100,
      ];
      final s = split(
        mode == SplitMode.amounts
            ? had.fold(0.0, (a, b) => a + b)
            : (1 + random.nextInt(90000000)) / scale,
        mode == SplitMode.percent ? percents : had,
        mode: mode,
        tax: random.nextInt(2500) / 100,
        tip: random.nextInt(30).toDouble(),
        currency: currency,
      );
      if (!s.isComplete) continue;
      complete++;
      expect(
        s.shares.fold(0, (a, b) => a + cents(b, currency)),
        cents(s.total, currency),
        reason: s.encode(),
      );
      expect(s.shares.every((v) => v >= 0), true);
    }
    expect(complete, greaterThan(29000));
  });

  test('survives saving, and skips what it cannot read', () {
    final s = split(50, [20, 30], mode: SplitMode.amounts, tip: 12.5, tax: 8);
    final back = BillSplit.tryDecode(s.encode())!;
    expect(back.encode(), s.encode());
    expect(back.shares, s.shares);
    for (final bad in ['', '{}', s.encode().replaceFirst('amounts', 'dice')]) {
      expect(BillSplit.tryDecode(bad), null);
    }
  });

  test('summary is ready to paste into a chat', () {
    expect(
      split(100, [0, 0], tip: 20).summary,
      'Dinner, 27 Dec 2026\n'
      'Total: 120.00 USD\n'
      'P1: 60.00 USD\n'
      'P2: 60.00 USD',
    );
  });
}
