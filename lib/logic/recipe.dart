/// One ingredient of the recipe being scaled.
class RecipeLine {
  const RecipeLine(this.name, this.amount, this.unit);
  final String name, unit;
  final double amount;

  Map<String, Object> toJson() => {
    'name': name,
    'amount': amount,
    'unit': unit,
  };

  /// Null when the saved data can't be understood.
  static RecipeLine? tryFromJson(Object? json) => switch (json) {
    {'name': String name, 'amount': num amount, 'unit': String unit} =>
      RecipeLine(name, amount.toDouble(), unit),
    _ => null,
  };
}
