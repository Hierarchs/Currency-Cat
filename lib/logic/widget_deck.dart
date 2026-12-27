import 'dart:convert';

import 'package:intl/intl.dart';

import 'baking.dart';
import 'conversion.dart';
import 'numbers.dart';
import 'rates.dart';

const _maxCards = 12;

/// Everything the phone's home screen widget needs, as JSON.
///
/// The widget answers on its own, without starting the app, so each card
/// carries the numbers to do it with, both ways round:
/// answer = (amount + pre) * mul / div + post. `WidgetDeck.kt` reads this and
/// must format answers exactly as [Conversion.value] does.
String encodeDeck(List<Conversion> favorites, Rates rates) {
  final usable = favorites.where((c) => c.usableWith(rates)).take(_maxCards);
  return jsonEncode([
    for (final c in usable.isEmpty ? starterConversions : usable)
      {
        'title': _title(c, rates),
        'face': c.kind == Kind.oven ? Kind.baking.name : c.kind.name,
        'value': c.amount,
        'plain': plainNumber(c.amount),
        'sides': [_side(c, rates), _side(c.swapped, rates)],
      },
  ]);
}

Map<String, Object> _side(Conversion c, Rates rates) {
  final (pre, mul, div, post) = switch (c.kind) {
    Kind.oven => c.from == 'F' ? (-32.0, 5.0, 9.0, 0.0) : (0.0, 9.0, 5.0, 32.0),
    Kind.currency => (0.0, rates.of(c.to), rates.of(c.from), 0.0),
    Kind.weight ||
    Kind.distance ||
    Kind.volume => (0.0, c.fromUnit.toBase, c.toUnit.toBase, 0.0),
    Kind.metals ||
    Kind.baking => (0.0, c.withAmount(1).result(rates), 1.0, 0.0),
  };
  return {
    'from': c.fromSymbol,
    'to': c.toSymbol,
    'amount': c.amountShown,
    'pre': pre,
    'mul': mul,
    'div': div,
    'post': post,
    'style': switch (c.kind) {
      Kind.currency => _money(c.to),
      Kind.metals => c.toMoney ? _money(c.to) : 'n5',
      Kind.baking => c.toSpoons ? 'kitchen' : 'n4',
      Kind.oven => 'round',
      _ => 'n6',
    },
    'open': c.encode(),
  };
}

String _money(String code) => currencyDecimals(code) == 0 ? 'money0' : 'money';

/// Says what the symbols alone don't: the ingredient, the metal, or how old
/// the rates are.
String _title(Conversion c, Rates rates) {
  final day = DateFormat('d MMM').format(rates.date);
  return switch (c.kind) {
    Kind.currency => 'Rates from $day',
    // Short, since the widget can be narrow. This is the day of the rates.
    Kind.metals =>
      '${c.metalName[0].toUpperCase()}${c.metalName.substring(1)}, $day',
    Kind.baking =>
      '${c.of}${c.toSpoons || c.swapped.toSpoons ? c.systemNote : ''}',
    Kind.oven => 'Oven',
    Kind.weight => 'Weight',
    Kind.distance => 'Distance',
    Kind.volume => 'Volume${c.systemNote}',
  };
}

/// Shown when there are no favorites yet.
final starterConversions = [
  const Conversion(Kind.currency, 100, 'USD', 'EUR'),
  Conversion(Kind.baking, 1, 'cup', 'g', of: ingredients.first.name),
  const Conversion(Kind.distance, 5, 'km', 'mi'),
];
