import 'package:material_ui/material_ui.dart';

import '../logic/conversion.dart';
import 'cat.dart';

/// Every screen you can open besides home, in menu order.
enum Tool {
  currency('Currency', Outfit.travel, Color(0xFFBFE3E0)),
  metals('Precious metals', Outfit.miner, Color(0xFFFBE3A0)),
  baking('Baking', Outfit.chef, Color(0xFFF9CFC4)),
  weight('Weight', Outfit.gym, Color(0xFFD5DBE1)),
  distance('Distance', Outfit.runner, Color(0xFFCBD3F0)),
  volume('Volume', Outfit.scientist, Color(0xFFCDE8C9)),
  translate('Translate', Outfit.interpreter, Color(0xFFBFDDF6)),
  split('Bill split', Outfit.waiter, Color(0xFFE6CFEE)),
  folders('Folders', Outfit.archivist, Color(0xFFE2E6A6)),
  backup('Backup', Outfit.captain, Color(0xFFEBD8C0));

  const Tool(this.title, this.outfit, this.color);
  final String title;
  final Outfit outfit;
  final Color color;
}

extension KindTool on Kind {
  /// The screen that does this kind of conversion. The oven is in Baking.
  Tool get tool => switch (this) {
    Kind.currency => Tool.currency,
    Kind.metals => Tool.metals,
    Kind.baking || Kind.oven => Tool.baking,
    Kind.weight => Tool.weight,
    Kind.distance => Tool.distance,
    Kind.volume => Tool.volume,
  };
}

/// The cat's face on a color, used as an icon.
class FaceIcon extends StatelessWidget {
  const FaceIcon(this.outfit, this.color, {super.key, this.size = 44});
  final Outfit outfit;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: ColoredBox(
      color: color,
      child: Transform.scale(
        scale: .84,
        alignment: const Alignment(0, .5),
        child: Cat(outfit, size: size, faceOnly: true),
      ),
    ),
  );
}
