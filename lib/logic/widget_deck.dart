import 'dart:convert';

import 'package:intl/intl.dart';

import '../data/currencies.dart';
import 'baking.dart';
import 'conversion.dart';
import 'numbers.dart';
import 'rates.dart';
import 'units.dart';

const _maxFavorites = 12;

/// How many currencies the widget offers. It counts with all of them, but a
/// list that long can't be scrolled there.
const _offered = 20;
const _popular = [
  'USD', 'EUR', 'GBP', 'JPY', 'CNY', 'KRW', 'HKD', 'TWD', 'CAD', 'AUD', //
  'CHF', 'MXN', 'INR', 'THB', 'SGD', 'NZD', 'VND', 'PHP', 'BRL', 'TRY',
];

/// Everything the phone's home screen widget needs, as JSON.
///
/// The widget works on its own, without starting the app, so this has every
/// converter with all of its units. `WidgetDeck.kt` reads it and does the math,
/// and must write answers exactly as [Conversion.value] does:
///
/// - `jobs` are the converters. Units have a `size`; the answer is
///   amount * from / to. Units with `per` count the other way round, because
///   rates say how many there are to a dollar. Temperatures also `start` at
///   different points.
/// - Some jobs need to know what's being weighed. Those have `things`, which
///   multiply the size of units that are `of` something. For metals, `per` is
///   how many ounces there are to a dollar.
/// - `favorites` fill in one of the jobs.
///
/// [choice] looks up what was last used in the app.
String encodeDeck(
  List<Conversion> favorites,
  Rates rates, {
  List<String> pinned = const [],
  String Function(String key, String fallback)? choice,
}) {
  final last = choice ?? (_, fallback) => fallback;
  var usable = favorites
      .where((c) => c.usableWith(rates))
      .take(_maxFavorites)
      .toList();
  if (usable.isEmpty) usable = starterConversions;

  String currency(String key, String fallback) {
    final c = last(key, fallback);
    return currencyNames.containsKey(c) && rates.has(c) ? c : fallback;
  }

  Conversion units(Kind kind, String from, String to, {String system = 'us'}) {
    String saved(String side, String fallback) {
      final id = last('${kind.name}_$side', fallback);
      final known = unitsFor(kind, system: system).any((u) => u.id == id);
      return known ? id : fallback;
    }

    final a = saved('from', from), b = saved('to', to);
    // Both at once can't happen in the app, but would be useless here.
    return a == b
        ? Conversion(kind, 1, from, to, system: system)
        : Conversion(kind, 1, a, b, system: system);
  }

  final baking =
      MeasureSystem.values.asNameMap()[last('baking_system', 'us')] ??
      MeasureSystem.us;
  final from = currency('from', 'USD'), to = currency('to', 'EUR');
  // What each converter starts with, in the order the widget lists them.
  final menu = [
    Conversion(
      Kind.currency,
      100,
      from,
      from == to ? (from == 'EUR' ? 'USD' : 'EUR') : to,
    ),
    Conversion(
      Kind.baking,
      1,
      'cup',
      'g',
      of: ingredients.first.name,
      system: baking.name,
    ),
    units(
      Kind.volume,
      'l',
      'gal',
      system: last('volume_system', 'us') == 'uk' ? 'uk' : 'us',
    ),
    const Conversion(Kind.oven, 350, 'F', 'C'),
    units(Kind.weight, 'kg', 'lb'),
    units(Kind.distance, 'km', 'mi'),
    Conversion(
      Kind.metals,
      1,
      'ozt',
      currency('metal_currency', 'USD'),
      of: Metal.gold.code,
    ),
  ];
  // Favorites can use other cups or gallons than the app does now.
  final jobs = {for (final c in menu) _job(c): c};
  final listed = jobs.length;
  for (final c in usable) {
    jobs.putIfAbsent(_job(c), () => c);
  }

  final offered = {
    ...pinned.where(rates.has),
    ..._popular.where(rates.has),
  }.toList();
  return jsonEncode({
    'date': rates.date.toIso8601String().substring(0, 10),
    'day': DateFormat('d MMM').format(rates.date),
    'money': [
      for (final code in {
        ...offered,
        ...currencyNames.keys.where(rates.has),
        for (final c in usable)
          if (c.kind == Kind.currency) ...[c.from, c.to],
      })
        {
          'id': code,
          'symbol': code,
          // A space that doesn't break onto the next line.
          'name': '${currencyFlag(code)}\u00A0$code',
          'size': rates.of(code),
          'per': true,
          'answer': currencyDecimals(code) == 0 ? 'money0' : 'money',
        },
    ],
    'offered': pinned.length > _offered
        ? pinned.length
        : offered.length.clamp(0, _offered),
    'jobs': [
      for (final (i, MapEntry(key: id, value: c)) in jobs.entries.indexed)
        {
          'id': id,
          'kind': c.kind.name,
          'system': c.system,
          'title': _title(c),
          'listed': i < listed,
          ..._parts(c, rates),
          'from': c.from,
          'to': c.to,
          'thing': _thing(c),
          'amount': c.amount,
        },
    ],
    'favorites': [
      for (final c in usable)
        {
          'job': _job(c),
          'from': c.from,
          'to': c.to,
          'thing': _thing(c),
          'amount': c.amount,
          'plain': plainNumber(c.amount),
        },
    ],
  });
}

/// Cups come in several sizes, so each size is a job of its own.
String _job(Conversion c) => switch (c.kind) {
  Kind.baking || Kind.volume => '${c.kind.name}-${c.system}',
  _ => c.kind.name,
};

String _thing(Conversion c) => switch (c.kind) {
  Kind.metals => '${c.of}-${c.karat}',
  Kind.baking => c.of,
  _ => '',
};

String _title(Conversion c) => switch (c.kind) {
  Kind.currency => 'Currency',
  Kind.metals => 'Metals',
  Kind.baking => 'Ingredients${c.systemNote}',
  Kind.oven => 'Oven',
  Kind.weight => 'Weight',
  Kind.distance => 'Distance',
  Kind.volume => 'Volume${c.systemNote}',
};

const _spoons = {'cup', 'tbsp', 'tsp'};

Map<String, Object> _unit(
  Unit u, {
  required String answer,
  bool of = false,
  double start = 0,
}) => {
  'id': u.id,
  'symbol': u.symbol,
  'name': u.name,
  'size': u.toBase,
  if (of) 'of': true,
  if (start != 0) 'start': start,
  'answer': answer,
  // Only these are ever written as fractions.
  if (_spoons.contains(u.id)) 'spoon': true,
};

Map<String, Object> _parts(Conversion c, Rates rates) => switch (c.kind) {
  Kind.currency => {'units': const <Object>[], 'money': true, 'dated': true},
  Kind.metals => {
    'units': [
      for (final u in metalWeightUnits)
        _unit(
          Unit(u.id, u.name, u.symbol, u.toBase / troyOunce.toBase),
          of: true,
          answer: 'n5',
        ),
    ],
    'things': [
      for (final m in Metal.values)
        for (final karat in m == Metal.gold ? goldKarats : const [24])
          {
            'id': '${m.code}-$karat',
            'name': m == Metal.gold ? '${karat}k gold' : m.label,
            'code': m.code,
            'karat': karat,
            'size': karat / 24,
            // Troy ounces to a dollar.
            'per': rates.of(m.code),
          },
    ],
    'money': true,
    'dated': true,
  },
  Kind.baking => () {
    final s = MeasureSystem.values.byName(c.system);
    return {
      'units': [
        for (final MapEntry(key: id, value: name) in kitchenUnits.entries)
          _unit(
            Unit(id, name, id, switch (id) {
              'cup' => s.cupMl,
              'tbsp' => s.tbspMl,
              'tsp' => s.tspMl,
              'oz' => weightUnits.firstWhere((u) => u.id == 'oz').toBase,
              _ => 1,
            }),
            of: id != 'g' && id != 'oz',
            answer: _spoons.contains(id) ? 'kitchen' : 'n4',
          ),
      ],
      'things': [
        for (final i in ingredients)
          {'id': i.name, 'name': i.name, 'code': i.name, 'size': i.gramsPerMl},
      ],
    };
  }(),
  Kind.oven => {
    'units': [
      _unit(const Unit('F', 'Fahrenheit', '°F', 5), start: 32, answer: 'round'),
      _unit(const Unit('C', 'Celsius', '°C', 9), answer: 'round'),
    ],
  },
  _ => {
    'units': [
      for (final u in unitsFor(c.kind, system: c.system))
        _unit(u, answer: 'n6'),
    ],
  },
};

/// Shown when there are no favorites yet.
final starterConversions = [
  const Conversion(Kind.currency, 100, 'USD', 'EUR'),
  Conversion(Kind.baking, 1, 'cup', 'g', of: ingredients.first.name),
  const Conversion(Kind.distance, 5, 'km', 'mi'),
];
