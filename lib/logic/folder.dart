import 'dart:convert';

import 'package:intl/intl.dart';

import 'baking.dart';
import 'conversion.dart';
import 'numbers.dart';
import 'rates.dart';
import 'split.dart';
import 'units.dart';

/// Which part of which saved bill split an entry stands for.
class SplitShare {
  const SplitShare(this.splitId, this.person, this.name);
  final int splitId;

  /// Their place in the list of people, or [BillSplit.wholeBill].
  final int person;
  final String name;
}

/// A conversion kept with the rates from the moment it was made, so its value
/// never changes afterwards.
class SavedConversion {
  const SavedConversion({
    required this.id,
    required this.conversion,
    required this.date,
    required this.rates,
    this.note = '',
    this.split,
  });

  /// Keeps only the rates this conversion needs, to stay small on disk.
  factory SavedConversion.now(
    Conversion c,
    Rates today, {
    required int id,
    required DateTime date,
    String note = '',
  }) => SavedConversion(
    id: id,
    conversion: c,
    date: date,
    note: note,
    rates: Rates(today.date, {
      for (final code in [
        'usd',
        if (c.kind == Kind.currency || c.kind == Kind.metals) ...[
          c.from.toLowerCase(),
          c.to.toLowerCase(),
          c.of.toLowerCase(),
        ],
      ])
        code: ?today.perUsd[code],
    }),
  );

  /// Part of a bill as spending in [currency].
  factory SavedConversion.ofSplit(
    BillSplit s,
    int person,
    String currency,
    Rates today, {
    required int id,
  }) =>
      SavedConversion.now(
        Conversion(Kind.currency, s.shareOf(person), s.currency, currency),
        today,
        id: id,
        date: s.date,
        note: s.title,
      ).copyWith(
        split: SplitShare(
          s.id,
          person,
          person == BillSplit.wholeBill ? '' : s.people[person].name,
        ),
      );

  final int id;
  final Conversion conversion;
  final DateTime date;
  final Rates rates;
  final String note;

  /// Set when this is a share of a bill rather than a plain conversion.
  final SplitShare? split;

  SavedConversion copyWith({
    int? id,
    Conversion? conversion,
    Rates? rates,
    String? note,
    SplitShare? split,
  }) => SavedConversion(
    id: id ?? this.id,
    conversion: conversion ?? this.conversion,
    date: date,
    rates: rates ?? this.rates,
    note: note ?? this.note,
    split: split ?? this.split,
  );

  /// Follows a change to the bill it came from, still at its original rate.
  SavedConversion afterEdit(BillSplit before, BillSplit after, Rates today) {
    final share = split;
    if (share == null || share.splitId != after.id) return this;
    // That person was taken off the bill, so leave what was filed alone.
    if (share.person >= after.people.length) return this;
    final fresh = SavedConversion.ofSplit(
      after,
      share.person,
      conversion.to,
      today,
      id: id,
    );
    return fresh.copyWith(
      rates: after.currency == before.currency ? rates : null,
      note: note == before.title ? after.title : note,
    );
  }

  /// Makes sure it can be valued in [currency], adding today's rate if that
  /// currency wasn't part of the original conversion.
  SavedConversion withCurrency(String currency, Rates today) {
    final key = currency.toLowerCase();
    if (rates.has(key) || !today.has(key)) return this;
    return copyWith(
      rates: Rates(rates.date, {...rates.perUsd, key: today.perUsd[key]!}),
    );
  }

  String get answer => conversion.answer(rates);

  /// What was converted, or whose part of a bill it is.
  String get question {
    final share = split;
    if (share == null) return conversion.question;
    final code = conversion.from;
    final paid = '${formatCash(conversion.amount, code)} $code';
    if (share.person == BillSplit.wholeBill) return '$paid, whole bill';
    // "You" is what the splitter calls the first person by default.
    return share.name == 'You'
        ? '$paid, your share'
        : "$paid, ${share.name}'s share";
  }

  /// What it's worth in [currency], or null if it isn't about money.
  double? moneyIn(String currency) {
    final c = conversion;
    if (!rates.has(currency)) return null;
    return switch (c.kind) {
      Kind.currency => rates.convert(c.amount, c.from, currency),
      Kind.metals when c.toMoney => rates.convert(
        c.result(rates),
        c.to,
        currency,
      ),
      Kind.metals => rates.convert(c.amount, c.from, currency),
      _ => null,
    };
  }

  Map<String, Object> toJson() => {
    'id': id,
    'conversion': conversion.encode(),
    'date': date.toIso8601String(),
    'rates': rates.toJson(),
    'note': note,
    if (split case final s?)
      'split': {'id': s.splitId, 'person': s.person, 'name': s.name},
  };

  /// Null when the saved data can't be understood.
  static SavedConversion? tryFromJson(Object? json) {
    try {
      final m = json as Map<String, dynamic>;
      final r = m['rates'] as Map<String, dynamic>;
      final c = Conversion.tryDecode(m['conversion'] as String);
      final rates = Rates(DateTime.parse(r['date'] as String), {
        for (final e in (r['usd'] as Map<String, dynamic>).entries)
          e.key: (e.value as num).toDouble(),
      });
      if (c == null || !c.usableWith(rates)) return null;
      final share = m['split'] as Map<String, dynamic>?;
      return SavedConversion(
        id: m['id'] as int,
        conversion: c,
        date: DateTime.parse(m['date'] as String),
        rates: rates,
        note: m['note'] as String,
        split: share == null
            ? null
            : SplitShare(
                share['id'] as int,
                share['person'] as int,
                share['name'] as String,
              ),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Saved conversions kept together, such as everything from one trip.
class Folder {
  const Folder({
    required this.id,
    required this.name,
    required this.currency,
    this.items = const [],
  });

  final int id;
  final String name;

  /// What spending is added up in.
  final String currency;

  /// Newest first.
  final List<SavedConversion> items;

  Folder copyWith({
    String? name,
    String? currency,
    List<SavedConversion>? items,
  }) => Folder(
    id: id,
    name: name ?? this.name,
    currency: currency ?? this.currency,
    items: items ?? this.items,
  );

  /// Puts [added] in, newest first, able to be valued in this folder's
  /// currency. A bill that's already here is replaced, so it can't count twice.
  Folder adding(List<SavedConversion> added, Rates today) {
    final bills = {for (final s in added) ?s.split?.splitId};
    return copyWith(
      items: [
        for (final s in added) s.withCurrency(currency, today),
        for (final s in items)
          if (!bills.contains(s.split?.splitId)) s,
      ]..sort((a, b) => b.date.compareTo(a.date)),
    );
  }

  bool holdsSplit(int splitId) => items.any((s) => s.split?.splitId == splitId);

  Iterable<SavedConversion> get _money =>
      items.where((s) => s.moneyIn(currency) != null);

  bool get hasSpending => _money.isNotEmpty;

  /// Adds up the amounts as shown, already rounded to whole cents, so the
  /// total always matches the list.
  double get spent {
    final scale = cashScale(currency);
    return _money.fold(
          0,
          (sum, s) => sum + (s.moneyIn(currency)! * scale).round(),
        ) /
        scale;
  }

  String get spentText => '${formatCash(spent, currency)} $currency';

  /// The same total in the local currency, when everything was paid in one.
  String? get spentLocally {
    final codes = <String>{};
    var sum = 0.0;
    for (final s in _money) {
      final c = s.conversion;
      if (c.kind != Kind.currency) return null;
      final other = c.from == currency ? c.to : c.from;
      if (other == currency) return null;
      codes.add(other);
      sum += c.from == other ? c.amount : c.result(s.rates);
    }
    if (codes.length != 1) return null;
    return '${formatCash(sum, codes.first)} ${codes.first}';
  }

  /// Running totals for measurements: a label and the sum. Ingredients are
  /// added up separately, since flour and sugar don't mix here.
  List<(String, String)> get measured {
    final result = <(String, String)>[];
    for (final (kind, label) in const [
      (Kind.weight, 'Weight'),
      (Kind.distance, 'Distance'),
      (Kind.volume, 'Volume'),
    ]) {
      final list = items.where((s) => s.conversion.kind == kind).toList();
      if (list.isEmpty) continue;
      final sum = list.fold(0.0, (t, s) => t + s.conversion.baseAmount);
      final latest = list.first.conversion;
      String inUnit(Unit u) =>
          '${formatNumber(sum / u.toBase, digits: 4)} ${u.symbol}';
      result.add((
        label,
        '${inUnit(latest.toUnit)} (${inUnit(latest.fromUnit)})',
      ));
    }
    final grams = <String, double>{};
    for (final s in items) {
      final c = s.conversion;
      if (c.kind != Kind.baking) continue;
      grams[c.of] =
          (grams[c.of] ?? 0) +
          convertIngredient(
            c.amount,
            c.from,
            'g',
            c.ingredient,
            MeasureSystem.values.byName(c.system),
          );
    }
    for (final e in grams.entries) {
      result.add((e.key, '${formatNumber(e.value, digits: 4)} g'));
    }
    return result;
  }

  /// How one item reads in the list: money in the folder's currency, anything
  /// else as its own answer.
  String valueOf(SavedConversion s) {
    final money = s.moneyIn(currency);
    return money == null
        ? s.answer
        : '${formatCash(money, currency)} $currency';
  }

  /// Plain text to paste into a chat.
  String get summary => [
    name,
    if (hasSpending) 'Total spent: $spentText',
    for (final (label, total) in measured) '$label: $total',
    '',
    for (final s in items)
      '${DateFormat('d MMM').format(s.date)}: '
          '${s.note.isEmpty ? '' : '${s.note}, '}'
          '${s.question} = ${valueOf(s)}',
  ].join('\n');

  String encode() => jsonEncode({
    'id': id,
    'name': name,
    'currency': currency,
    'items': [for (final s in items) s.toJson()],
  });

  static Folder? tryDecode(String saved) {
    try {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      return Folder(
        id: m['id'] as int,
        name: m['name'] as String,
        currency: m['currency'] as String,
        items: [
          for (final s in m['items'] as List) ?SavedConversion.tryFromJson(s),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}
