import 'package:material_ui/material_ui.dart';

import '../logic/conversion.dart';
import 'cat.dart';

/// Every screen you can open, in menu order. The first few also get a
/// shortcut in the quick bar.
enum Tool {
  currency('Currency', Outfit.travel, Color(0xFFBFE3E0)),
  metals('Precious metals', Outfit.miner, Color(0xFFFBE3A0)),
  baking('Baking', Outfit.chef, Color(0xFFF9CFC4)),
  weight('Weight', Outfit.gym, Color(0xFFD5DBE1)),
  distance('Distance', Outfit.runner, Color(0xFFCBD3F0)),
  volume('Volume', Outfit.scientist, Color(0xFFCDE8C9)),
  split('Bill split', Outfit.waiter, Color(0xFFE6CFEE)),
  folders('Folders', Outfit.archivist, Color(0xFFE2E6A6));

  const Tool(this.title, this.outfit, this.color);
  final String title;
  final Outfit outfit;
  final Color color;

  /// Fits under an icon in the quick bar.
  String get shortTitle => this == metals ? 'Metals' : title;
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

/// The cat's face on the tool's color, used as its icon.
class ToolIcon extends StatelessWidget {
  const ToolIcon(this.tool, {super.key, this.size = 40});
  final Tool tool;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .32),
    child: ColoredBox(
      color: tool.color,
      child: Cat(tool.outfit, size: size, faceOnly: true),
    ),
  );
}
