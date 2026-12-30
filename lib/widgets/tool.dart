import 'package:material_ui/material_ui.dart';

import '../logic/conversion.dart';
import 'cat.dart';

/// The large groups in the menu.
enum Category {
  travel('Travel', Color(0xFFBFE3E0)),
  cooking('Cooking', Color(0xFFF9CFC4)),
  general('General', Color(0xFFD5DBE1));

  const Category(this.title, this.color);
  final String title;
  final Color color;
}

/// Every screen you can open besides home, in menu order.
enum Tool {
  currency('Currency', Outfit.travel, Color(0xFFBFE3E0), Category.travel),
  translate(
    'Translate',
    Outfit.interpreter,
    Color(0xFFBFDDF6),
    Category.travel,
  ),
  split('Bill split', Outfit.waiter, Color(0xFFE6CFEE), Category.travel),
  groups('Groups', Outfit.friend, Color(0xFFF9CBDD), Category.travel),
  folders('Folders', Outfit.archivist, Color(0xFFE2E6A6), Category.travel),
  baking('Cooking', Outfit.chef, Color(0xFFF9CFC4), Category.cooking),
  weight('Weight', Outfit.gym, Color(0xFFD5DBE1), Category.general),
  distance('Distance', Outfit.runner, Color(0xFFCBD3F0), Category.general),
  metals('Metals', Outfit.miner, Color(0xFFFBE3A0), Category.general),
  settings('Settings', Outfit.mechanic, Color(0xFFDCD6CC)),

  /// Opened from settings.
  backup('Backup', Outfit.captain, Color(0xFFEBD8C0));

  const Tool(this.title, this.outfit, this.color, [this.category]);
  final String title;
  final Outfit outfit;
  final Color color;

  /// Null when it isn't in one of the menu's groups.
  final Category? category;
}

/// The tabs of the cooking screen. Each has its own place in the menu.
enum CookingTab {
  ingredients('Ingredients', Icons.egg_alt_outlined),
  volume('Volume', Icons.water_drop_outlined),
  oven('Oven', Icons.local_fire_department_outlined),
  recipe('Recipe', Icons.menu_book_rounded);

  const CookingTab(this.title, this.icon);
  final String title;
  final IconData icon;
}

extension KindTool on Kind {
  /// The screen that does this kind of conversion.
  Tool get tool => switch (this) {
    Kind.currency => Tool.currency,
    Kind.metals => Tool.metals,
    Kind.baking || Kind.oven || Kind.volume => Tool.baking,
    Kind.weight => Tool.weight,
    Kind.distance => Tool.distance,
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
