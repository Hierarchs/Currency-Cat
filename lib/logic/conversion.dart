import 'dart:convert';

import 'baking.dart';
import 'numbers.dart';
import 'rates.dart';
import 'units.dart';

enum Kind { currency, metals, baking, oven, weight, distance, volume }

List<Unit> unitsFor(Kind kind, {String system = 'us'}) => switch (kind) {
  Kind.weight => weightUnits,
  Kind.distance => distanceUnits,
  Kind.volume => system == 'uk' ? ukVolumeUnits : usVolumeUnits,
  Kind.metals => metalWeightUnits,
  _ => const [],
};

const _spoons = {'cup', 'tbsp', 'tsp'};

/// One complete conversion, such as "100 USD to EUR". This is what gets saved
/// as a favorite, and it can always work out its own current value.
class Conversion {
  const Conversion(
    this.kind,
    this.amount,
    this.from,
    this.to, {
    this.of = '',
    this.karat = 24,
    this.system = 'us',
  });

  final Kind kind;
  final double amount;

  /// Unit ids or currency codes.
  final String from, to;

  /// The metal's code or the ingredient's name.
  final String of;
  final int karat;

  /// Which cups and gallons: us, uk or metric.
  final String system;

  /// Null when the saved data can't be understood, for example because it was
  /// written by a newer version of the app.
  static Conversion? tryDecode(String saved) {
    try {
      final m = jsonDecode(saved) as Map<String, dynamic>;
      final c = Conversion(
        Kind.values.byName(m['kind'] as String),
        (m['amount'] as num).toDouble(),
        m['from'] as String,
        m['to'] as String,
        of: m['of'] as String,
        karat: m['karat'] as int,
        system: m['system'] as String,
      );
      return c._known ? c : null;
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode({
    'kind': kind.name,
    'amount': amount,
    'from': from,
    'to': to,
    'of': of,
    'karat': karat,
    'system': system,
  });

  Conversion withAmount(double amount) =>
      Conversion(kind, amount, from, to, of: of, karat: karat, system: system);

  /// The same amount, the other way round.
  Conversion get swapped =>
      Conversion(kind, amount, to, from, of: of, karat: karat, system: system);

  bool get _known => switch (kind) {
    Kind.currency => true,
    Kind.metals =>
      Metal.values.any((m) => m.code == of) &&
          goldKarats.contains(karat) &&
          (_unit(from) == null) != (_unit(to) == null),
    Kind.baking =>
      ingredients.any((i) => i.name == of) &&
          kitchenUnits.containsKey(from) &&
          kitchenUnits.containsKey(to) &&
          MeasureSystem.values.any((s) => s.name == system),
    Kind.oven => {from, to}.containsAll(const ['C', 'F']),
    _ => _unit(from) != null && _unit(to) != null,
  };

  /// False if a currency it needs is missing from today's rates.
  bool usableWith(Rates rates) => switch (kind) {
    Kind.currency => rates.has(from) && rates.has(to),
    Kind.metals => rates.has(toMoney ? to : from),
    _ => true,
  };

  Unit? _unit(String id) {
    for (final u in unitsFor(kind, system: system)) {
      if (u.id == id) return u;
    }
    return null;
  }

  /// For weight, distance and volume only.
  Unit get fromUnit => _unit(from)!;
  Unit get toUnit => _unit(to)!;

  /// The amount in grams, metres or millilitres, for adding up.
  double get baseAmount => amount * fromUnit.toBase;

  Metal get metal => Metal.values.firstWhere((m) => m.code == of);
  Ingredient get ingredient => ingredients.firstWhere((i) => i.name == of);
  double get _purity => metal == Metal.gold ? karat / 24 : 1;

  /// For metals: weight to money, rather than money to weight.
  bool get toMoney => _unit(from) != null;

  double result(Rates rates) => switch (kind) {
    Kind.currency => rates.convert(amount, from, to),
    Kind.metals =>
      toMoney
          ? metalValue(rates, metal, amount, _unit(from)!, _purity, to)
          : metalWeight(rates, metal, amount, _unit(to)!, _purity, from),
    Kind.baking => convertIngredient(
      amount,
      from,
      to,
      ingredient,
      MeasureSystem.values.byName(system),
    ),
    Kind.oven => from == 'F' ? fToC(amount) : cToF(amount),
    _ => convertUnit(amount, _unit(from)!, _unit(to)!),
  };

  /// Just the number, as shown on the converter's result card.
  String value(Rates rates) {
    final r = result(rates);
    return switch (kind) {
      Kind.currency => formatMoney(r, to),
      Kind.metals => toMoney ? formatMoney(r, to) : formatNumber(r, digits: 5),
      Kind.baking => toSpoons ? formatKitchen(r) : formatNumber(r, digits: 4),
      Kind.oven => '${r.round()}',
      _ => formatNumber(r),
    };
  }

  /// The answer with its unit, such as "93.24 EUR".
  String answer(Rates rates) => '${value(rates)} $toSymbol';

  /// What one is worth, such as "1 USD = 0.93236 EUR". Null for ovens, where
  /// it would mean nothing.
  String? each(Rates rates) {
    if (kind == Kind.oven) return null;
    final r = withAmount(1).result(rates);
    final worth = switch (kind) {
      Kind.metals when toMoney => formatMoney(r, to),
      Kind.baking || Kind.volume when toSpoons => formatKitchen(r),
      _ => formatNumber(r, digits: 5),
    };
    return '1 $fromSymbol = $worth $toSymbol';
  }

  bool get toSpoons => _spoons.contains(to);
  String get fromSymbol => _symbol(from);
  String get toSymbol => _symbol(to);

  /// The amount without its unit, such as "1 ½".
  String get amountShown => _spoons.contains(from)
      ? formatKitchen(amount)
      : formatNumber(amount, digits: 10);

  /// The question, such as "1 cup all-purpose (plain) flour".
  String get question {
    final start = '$amountShown $fromSymbol';
    return switch (kind) {
      Kind.metals => toMoney ? '$start $metalName' : '$start in $metalName',
      Kind.baking =>
        '$start ${of[0].toLowerCase()}${of.substring(1)}'
            '${_spoons.contains(from) || _spoons.contains(to) ? systemNote : ''}',
      Kind.volume =>
        '$start${const {'ml', 'l'}.containsAll([from, to]) ? '' : systemNote}',
      _ => start,
    };
  }

  /// Which cups or gallons, when they aren't the US ones.
  String get systemNote => switch (system) {
    'uk' => ' (UK)',
    'metric' => ' (metric)',
    _ => '',
  };

  String get metalName =>
      '${metal == Metal.gold ? '${karat}k ' : ''}${metal.label.toLowerCase()}';

  String _symbol(String id) => switch (kind) {
    Kind.oven => '°$id',
    Kind.baking => id,
    _ => _unit(id)?.symbol ?? id,
  };

  /// The amount as something [parseAmount] reads back exactly.
  String get amountText {
    if (_spoons.contains(from)) {
      final s = formatKitchen(amount);
      final back = parseAmount(s);
      if (back != null && (back - amount).abs() < 1e-9) return s;
    }
    return plainNumber(amount);
  }

  @override
  bool operator ==(Object other) =>
      other is Conversion && other.encode() == encode();
  @override
  int get hashCode => encode().hashCode;
}
