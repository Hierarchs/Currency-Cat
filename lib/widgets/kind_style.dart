import 'package:material_ui/material_ui.dart';

import '../logic/conversion.dart';
import 'cat.dart';

/// Name, outfit and color for each converter.
extension KindStyle on Kind {
  String get title => switch (this) {
    Kind.currency => 'Currency',
    Kind.metals => 'Precious metals',
    Kind.baking || Kind.oven => 'Baking',
    Kind.weight => 'Weight',
    Kind.distance => 'Distance',
    Kind.volume => 'Volume',
  };

  /// Fits under an icon in the quick bar.
  String get shortTitle => this == Kind.metals ? 'Metals' : title;

  Outfit get outfit => switch (this) {
    Kind.currency => Outfit.travel,
    Kind.metals => Outfit.miner,
    Kind.baking || Kind.oven => Outfit.chef,
    Kind.weight => Outfit.gym,
    Kind.distance => Outfit.runner,
    Kind.volume => Outfit.scientist,
  };

  Color get color => switch (this) {
    Kind.currency => const Color(0xFFBFE3E0),
    Kind.metals => const Color(0xFFFBE3A0),
    Kind.baking || Kind.oven => const Color(0xFFF9CFC4),
    Kind.weight => const Color(0xFFD5DBE1),
    Kind.distance => const Color(0xFFCBD3F0),
    Kind.volume => const Color(0xFFCDE8C9),
  };
}

/// The cat's face on the converter's color, used as its icon.
class KindIcon extends StatelessWidget {
  const KindIcon(this.kind, {super.key, this.size = 40});
  final Kind kind;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .32),
    child: ColoredBox(
      color: kind.color,
      child: Cat(kind.outfit, size: size, faceOnly: true),
    ),
  );
}
