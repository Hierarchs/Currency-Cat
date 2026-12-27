import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/baking.dart';
import '../logic/conversion.dart';
import '../widgets/common.dart';
import '../widgets/favorites.dart';
import '../widgets/motion.dart';
import 'shell.dart';

/// The user's saved conversions, the first one large.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static final _ideas = [
    const Conversion(Kind.currency, 100, 'USD', 'EUR'),
    Conversion(Kind.baking, 1, 'cup', 'g', of: ingredients.first.name),
    const Conversion(Kind.distance, 5, 'km', 'mi'),
  ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shell = ShellScope.of(context);
    final favorites = app.favorites
        .where((f) => f.usableWith(app.rates))
        .toList();
    Widget card(int i, Conversion c) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: i == 0
          ? FeaturedCard(c, onOpen: () => shell.open(c))
          : FavoriteCard(c, onOpen: () => shell.open(c)),
    );
    // Cards follow one another in, top to bottom.
    Widget enter(int i, Widget child) => Enter(
      from: const Offset(0, 36),
      start: (.1 + i * .08).clamp(0, .4),
      child: child,
    );

    return LayoutBuilder(
      builder: (context, box) {
        final inset = pageInset(context, box.maxWidth);
        final bottom = 24 + MediaQuery.paddingOf(context).bottom;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: inset.copyWith(top: 14),
              sliver: SliverList.list(
                children: [
                  Enter(
                    from: const Offset(0, 16),
                    end: .8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text('Conversion Cat', style: pageTitleStyle),
                        ),
                        RatesStatus(),
                      ],
                    ),
                  ),
                  Enter(
                    from: const Offset(0, 24),
                    end: .9,
                    child: Transform.translate(
                      offset: const Offset(0, -12),
                      child: SectionTitle(
                        'Favorites',
                        count: favorites.isEmpty ? null : favorites.length,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (favorites.isEmpty)
              SliverPadding(
                padding: inset.copyWith(bottom: bottom),
                sliver: SliverList.list(
                  children: [
                    const Enter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 16),
                        child: Text(
                          'Nothing saved yet. Tap the star on any conversion '
                          'to keep it here, or start with one of these.',
                          style: TextStyle(fontSize: 16, height: 1.45),
                        ),
                      ),
                    ),
                    for (final (i, c) in _ideas.indexed) enter(i, card(i, c)),
                  ],
                ),
              )
            else ...[
              SliverPadding(
                padding: inset,
                sliver: SliverReorderableList(
                  itemCount: favorites.length,
                  proxyDecorator: (child, _, lift) => ScaleTransition(
                    scale: lift.drive(
                      Tween(
                        begin: 1.0,
                        end: 1.03,
                      ).chain(CurveTween(curve: Curves.easeOut)),
                    ),
                    child: child,
                  ),
                  onReorderItem: (from, to) {
                    final hidden = app.favorites.where(
                      (f) => !favorites.contains(f),
                    );
                    final moved = [...favorites];
                    moved.insert(to, moved.removeAt(from));
                    app.favorites = [...moved, ...hidden];
                  },
                  itemBuilder: (context, i) =>
                      ReorderableDelayedDragStartListener(
                        key: ValueKey(favorites[i].encode()),
                        index: i,
                        child: enter(i, card(i, favorites[i])),
                      ),
                ),
              ),
              SliverPadding(
                padding: inset.copyWith(bottom: bottom),
                sliver: SliverToBoxAdapter(
                  child: favorites.length > 1
                      ? const Hint('Hold and drag to change the order.')
                      : null,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
