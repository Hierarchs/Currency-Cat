import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'cat.dart';
import 'common.dart';
import 'motion.dart';
import 'tool.dart';

/// Lists every screen: home and settings, then the rest in large groups.
class MenuPanel extends StatelessWidget {
  const MenuPanel({
    super.key,
    required this.current,
    required this.cookingTab,
    required this.onHome,
    required this.onPick,
  });

  /// The screen that's open. Null is home.
  final Tool? current;

  /// The tab that's open on the cooking screen.
  final CookingTab cookingTab;
  final VoidCallback onHome;

  /// The tab is only for cooking.
  final void Function(Tool tool, [CookingTab? tab]) onPick;

  @override
  Widget build(BuildContext context) {
    // Large text needs the whole width for a name.
    final wide = MediaQuery.textScalerOf(context).scale(1) < 1.3;
    Widget grid(List<Widget> items) => Column(
      spacing: 6,
      children: [
        for (var i = 0; i < items.length; i += wide ? 2 : 1)
          Row(
            spacing: 6,
            children: [
              Expanded(child: items[i]),
              if (wide)
                Expanded(
                  child: i + 1 < items.length ? items[i + 1] : const SizedBox(),
                ),
            ],
          ),
      ],
    );
    Widget tool(Tool t) => _Item(
      title: t.title,
      icon: FaceIcon(t.outfit, t.color, size: 34),
      selected: t == current || t == Tool.settings && current == Tool.backup,
      onTap: () => onPick(t),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        spacing: 10,
        children: [
          Cascade(
            index: 0,
            child: grid([
              _Item(
                title: 'Home',
                icon: const FaceIcon(Outfit.plain, Color(0xFFFFD9B8), size: 34),
                selected: current == null,
                onTap: onHome,
              ),
              tool(Tool.settings),
            ]),
          ),
          for (final (i, category) in Category.values.indexed)
            Cascade(
              index: i + 1,
              child: Material(
                color: tintFor(context, category.color),
                borderRadius: BorderRadius.circular(26),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: Text(category.title, style: cardTitleStyle),
                      ),
                      grid([
                        if (category == Category.cooking)
                          for (final tab in CookingTab.values)
                            _Item(
                              title: tab.title,
                              icon: _TabIcon(tab.icon),
                              selected:
                                  current == Tool.baking && tab == cookingTab,
                              onTap: () => onPick(Tool.baking, tab),
                            )
                        else
                          for (final t in Tool.values)
                            if (t.category == category) tool(t),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The same size as the cat faces next to it.
class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 17,
    backgroundColor: Tool.baking.color,
    foregroundColor: onPeach,
    child: Icon(icon, size: 19),
  );
}

class _Item extends StatelessWidget {
  const _Item({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final Widget icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        child: Material(
          color: selected ? cs.primary : cs.surfaceContainer,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 5, 6, 5),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.15,
                        fontWeight: FontWeight.w500,
                        color: selected ? cs.onPrimary : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
