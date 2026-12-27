/// A unit and how many base units (gram, metre, millilitre) it is worth.
class Unit {
  const Unit(this.id, this.name, this.symbol, this.toBase);
  final String id, name, symbol;
  final double toBase;
}

double convertUnit(double value, Unit from, Unit to) =>
    value * from.toBase / to.toBase;

const weightUnits = [
  Unit('mg', 'Milligrams', 'mg', 0.001),
  Unit('g', 'Grams', 'g', 1),
  Unit('kg', 'Kilograms', 'kg', 1000),
  Unit('oz', 'Ounces', 'oz', 28.349523125),
  Unit('lb', 'Pounds', 'lb', 453.59237),
  Unit('st', 'Stone', 'st', 6350.29318),
];

const distanceUnits = [
  Unit('mm', 'Millimetres', 'mm', 0.001),
  Unit('cm', 'Centimetres', 'cm', 0.01),
  Unit('m', 'Metres', 'm', 1),
  Unit('km', 'Kilometres', 'km', 1000),
  Unit('in', 'Inches', 'in', 0.0254),
  Unit('ft', 'Feet', 'ft', 0.3048),
  Unit('yd', 'Yards', 'yd', 0.9144),
  Unit('mi', 'Miles', 'mi', 1609.344),
];

const _ml = Unit('ml', 'Millilitres', 'ml', 1);
const _l = Unit('l', 'Litres', 'L', 1000);

const usVolumeUnits = [
  _ml,
  _l,
  Unit('tsp', 'Teaspoons', 'tsp', 4.92892159375),
  Unit('tbsp', 'Tablespoons', 'tbsp', 14.78676478125),
  Unit('floz', 'Fluid ounces', 'fl oz', 29.5735295625),
  Unit('cup', 'Cups', 'cup', 236.5882365),
  Unit('pt', 'Pints', 'pt', 473.176473),
  Unit('qt', 'Quarts', 'qt', 946.352946),
  Unit('gal', 'Gallons', 'gal', 3785.411784),
];

/// Imperial sizes, with the 5 ml and 15 ml spoons sold in the UK today.
const ukVolumeUnits = [
  _ml,
  _l,
  Unit('tsp', 'Teaspoons', 'tsp', 5),
  Unit('tbsp', 'Tablespoons', 'tbsp', 15),
  Unit('floz', 'Fluid ounces', 'fl oz', 28.4130625),
  Unit('cup', 'Cups', 'cup', 284.130625),
  Unit('pt', 'Pints', 'pt', 568.26125),
  Unit('qt', 'Quarts', 'qt', 1136.5225),
  Unit('gal', 'Gallons', 'gal', 4546.09),
];

const troyOunce = Unit('ozt', 'Troy ounces', 'oz t', 31.1034768);
const metalWeightUnits = [
  Unit('g', 'Grams', 'g', 1),
  troyOunce,
  Unit('kg', 'Kilograms', 'kg', 1000),
];
