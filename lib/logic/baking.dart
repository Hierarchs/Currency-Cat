import 'units.dart';

enum MeasureSystem {
  us('US'),
  uk('UK'),
  metric('Metric');

  const MeasureSystem(this.label);
  final String label;

  double get cupMl => switch (this) {
    us => 236.5882365,
    uk => 284.130625,
    metric => 250,
  };
  double get tbspMl => this == us ? 14.78676478125 : 15;
  double get tspMl => this == us ? 4.92892159375 : 5;
}

/// Weight of one US cup, spooned and levelled where that matters.
class Ingredient {
  const Ingredient(this.name, this.gramsPerUsCup);
  final String name;
  final double gramsPerUsCup;
  double get gramsPerMl => gramsPerUsCup / 236.5882365;
}

const ingredients = [
  Ingredient('All-purpose (plain) flour', 120),
  Ingredient('Almond flour', 96),
  Ingredient('Baking powder', 192),
  Ingredient('Baking soda', 288),
  Ingredient('Bread flour', 120),
  Ingredient('Brown sugar, packed', 213),
  Ingredient('Butter', 227),
  Ingredient('Chocolate chips', 170),
  Ingredient('Cocoa powder', 84),
  Ingredient('Cornstarch (cornflour)', 112),
  Ingredient('Cream', 227),
  Ingredient('Granulated sugar', 198),
  Ingredient('Honey', 336),
  Ingredient('Maple syrup', 312),
  Ingredient('Milk', 227),
  Ingredient('Peanut butter', 270),
  Ingredient('Powdered (icing) sugar', 113),
  Ingredient('Rolled oats', 89),
  Ingredient('Table salt', 288),
  Ingredient('Vegetable oil', 198),
  Ingredient('Water', 236.5882365),
  Ingredient('Whole wheat flour', 113),
  Ingredient('Yogurt', 227),
];

const kitchenUnits = {
  'cup': 'Cups',
  'tbsp': 'Tablespoons',
  'tsp': 'Teaspoons',
  'ml': 'Millilitres',
  'g': 'Grams',
  'oz': 'Ounces (weight)',
};

double _gramsPer(String unit, Ingredient i, MeasureSystem s) => switch (unit) {
  'cup' => s.cupMl * i.gramsPerMl,
  'tbsp' => s.tbspMl * i.gramsPerMl,
  'tsp' => s.tspMl * i.gramsPerMl,
  'ml' => i.gramsPerMl,
  'g' => 1,
  'oz' => weightUnits.firstWhere((u) => u.id == 'oz').toBase,
  _ => throw ArgumentError.value(unit, 'unit'),
};

double convertIngredient(
  double value,
  String from,
  String to,
  Ingredient ingredient,
  MeasureSystem system,
) =>
    value *
    _gramsPer(from, ingredient, system) /
    _gramsPer(to, ingredient, system);

double cToF(double c) => c * 9 / 5 + 32;
double fToC(double f) => (f - 32) * 5 / 9;

/// Standard cookbook equivalents. These are rounded by convention.
class OvenStep {
  const OvenStep(this.gas, this.c, this.f, this.feel);
  final String gas, feel;
  final int c, f;
}

const ovenSteps = [
  OvenStep('¼', 110, 225, 'Very low'),
  OvenStep('½', 120, 250, 'Very low'),
  OvenStep('1', 140, 275, 'Low'),
  OvenStep('2', 150, 300, 'Low'),
  OvenStep('3', 160, 325, 'Moderately low'),
  OvenStep('4', 180, 350, 'Moderate'),
  OvenStep('5', 190, 375, 'Moderately hot'),
  OvenStep('6', 200, 400, 'Moderately hot'),
  OvenStep('7', 220, 425, 'Hot'),
  OvenStep('8', 230, 450, 'Very hot'),
  OvenStep('9', 240, 475, 'Very hot'),
];

/// Closest gas mark, or null when it's outside what a gas oven covers.
OvenStep? nearestGasMark(double celsius) {
  if (celsius < 100 || celsius > 255) return null;
  return ovenSteps.reduce(
    (a, b) => (b.c - celsius).abs() < (a.c - celsius).abs() ? b : a,
  );
}
