import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/baking.dart';
import '../logic/conversion.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/favorites.dart';
import 'shell.dart';

/// The user's saved conversions.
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
    Widget card(Conversion c) =>
        FavoriteCard(c, onOpen: () => shell.open(c.kind, c));

    return Scaffold(
      appBar: AppBar(
        leading: const ConverterMenu(),
        title: const Text('Conversion Cat'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Favorites',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 32,
                                    height: 1.1,
                                  ),
                                ),
                                RatesStatus(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Cat(Outfit.plain, size: 124, asleep: app.offline),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
                if (favorites.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.list(
                      children: [
                        const Panel(
                          child: Text(
                            'Nothing saved yet. Tap the star on any conversion '
                            'to keep it here, or start with one of these:',
                            style: TextStyle(fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final c in _ideas) card(c),
                      ],
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverReorderableList(
                      itemCount: favorites.length,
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
                            child: card(favorites[i]),
                          ),
                    ),
                  ),
                  if (favorites.length > 1)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          'Hold and drag to change the order.',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
