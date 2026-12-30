import 'dart:convert';

import 'package:intl/intl.dart';

import 'numbers.dart';

enum SplitMode {
  equal('Equally'),
  amounts('By amount'),
  percent('By percent');

  const SplitMode(this.label);
  final String label;
}

class SplitPerson {
  const SplitPerson(this.name, [this.value = 0]);
  final String name;

  /// What they had, or their percent. Unused when splitting equally.
  final double value;
}

/// Shares [cents] out by weight, without losing any. Leftover cents go to
/// whoever was rounded down the most.
List<int> shareOut(int cents, List<num> weights) {
  final sum = weights.fold(0.0, (a, b) => a + b);
  if (sum <= 0) return List.filled(weights.length, 0);
  // As doubles, because big whole numbers would overflow.
  final exact = [for (final w in weights) cents * w.toDouble() / sum];
  final shares = [for (final e in exact) e.floor()];
  int lost(int i) => ((exact[i] - shares[i]) * 1e6).round();
  final order = List.generate(weights.length, (i) => i)
    ..sort((a, b) => lost(a) != lost(b) ? lost(b) - lost(a) : a - b);
  final left = cents - shares.fold(0, (a, b) => a + b);
  for (var i = 0; i < left; i++) {
    shares[order[i % order.length]]++;
  }
  return shares;
}

/// A bill and who pays what. All sums are done in whole cents, so the shares
/// always add up to exactly the total.
class BillSplit {
  const BillSplit({
    required this.id,
    required this.title,
    required this.date,
    required this.currency,
    required this.bill,
    this.taxPercent = 0,
    this.tipPercent = 0,
    this.mode = SplitMode.equal,
    required this.people,
  });

  final int id;
  final String title, currency;
  final DateTime date;

  /// Before tax and tip.
  final double bill;
  final double taxPercent, tipPercent;
  final SplitMode mode;
  final List<SplitPerson> people;

  double get _scale => cashScale(currency);

  int _cents(double v) => (v * _scale).round();
  double _money(int cents) => cents / _scale;

  int get _billCents => _cents(bill);
  int get _taxCents => (_billCents * taxPercent / 100).round();
  int get _tipCents => (_billCents * tipPercent / 100).round();
  int get _totalCents => _billCents + _taxCents + _tipCents;

  double get tax => _money(_taxCents);

  /// Worked out on the bill before tax.
  double get tip => _money(_tipCents);
  double get total => _money(_totalCents);

  /// What still has to be given to someone: money or percent, depending on
  /// [mode]. Negative when too much has been handed out.
  double get unassigned => switch (mode) {
    SplitMode.equal => 0,
    SplitMode.amounts => _money(
      _billCents - people.fold(0, (sum, p) => sum + _cents(p.value)),
    ),
    SplitMode.percent =>
      ((100 - people.fold(0.0, (sum, p) => sum + p.value)) * 100).round() / 100,
  };

  bool get isComplete => _billCents > 0 && people.isNotEmpty && unassigned == 0;

  /// Each person's share, in order. When splitting by amount, tax and tip
  /// follow what each person had.
  List<double> get shares {
    final weights = [
      for (final p in people)
        switch (mode) {
          SplitMode.equal => 1.0,
          SplitMode.amounts => _cents(p.value).toDouble(),
          SplitMode.percent => p.value,
        },
    ];
    final sum = weights.fold(0.0, (a, b) => a + b);
    if (sum <= 0) return List.filled(people.length, 0);

    // Until everything is handed out, only share out the part that is.
    final portion = switch (mode) {
      SplitMode.equal => 1.0,
      SplitMode.amounts => _billCents == 0 ? 0.0 : sum / _billCents,
      SplitMode.percent => sum / 100,
    };
    final pot = isComplete ? _totalCents : (_totalCents * portion).round();
    return [for (final c in shareOut(pot, weights)) _money(c)];
  }

  /// What [person] pays, by place in the list, or everything for [wholeBill].
  double shareOf(int person) => person == wholeBill ? total : shares[person];

  static const wholeBill = -1;

  String format(double v) => '${formatCash(v, currency)} $currency';

  /// Plain text to paste into a chat.
  String get summary {
    final s = shares;
    return [
      '$title, ${DateFormat('d MMM y').format(date)}',
      'Total: ${format(total)}',
      for (final (i, p) in people.indexed) '${p.name}: ${format(s[i])}',
    ].join('\n');
  }

  String encode() => jsonEncode({
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'currency': currency,
    'bill': bill,
    'tax': taxPercent,
    'tip': tipPercent,
    'mode': mode.name,
    'people': [
      for (final p in people) {'name': p.name, 'value': p.value},
    ],
  });

  /// Null when the saved data can't be understood.
  static BillSplit? tryDecode(String saved) {
    try {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      double number(Object? v) => (v as num).toDouble();
      final split = BillSplit(
        id: m['id'] as int,
        title: m['title'] as String,
        date: DateTime.parse(m['date'] as String),
        currency: m['currency'] as String,
        bill: number(m['bill']),
        taxPercent: number(m['tax']),
        tipPercent: number(m['tip']),
        mode: SplitMode.values.byName(m['mode'] as String),
        people: [
          for (final p in m['people'] as List)
            SplitPerson(p['name'] as String, number(p['value'])),
        ],
      );
      return split.people.isEmpty ? null : split;
    } catch (_) {
      return null;
    }
  }
}
