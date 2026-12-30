import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../logic/conversion.dart';
import '../logic/numbers.dart';
import '../logic/widget_deck.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import '../widgets/favorites.dart';
import '../widgets/motion.dart';
import '../widgets/tool.dart';
import 'shell.dart';

/// The user's saved conversions, the first one large.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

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
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                'Conversion Cat',
                                style: pageTitleStyle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            RoundButton(
                              tooltip: 'Settings',
                              onPressed: () => shell.openTool(Tool.settings),
                              icon: const Icon(Icons.settings_outlined),
                            ),
                          ],
                        ),
                        const RatesStatus(),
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
                    for (final (i, c) in starterConversions.indexed)
                      enter(i, card(i, c)),
                    const _Pinned(),
                    const _AddWidget(),
                    TextButton.icon(
                      onPressed: () => shell.openTool(Tool.backup),
                      icon: const Icon(Icons.settings_backup_restore_rounded),
                      label: const Text('New phone? Restore a backup'),
                    ),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (favorites.length > 1)
                        const Hint('Hold and drag to change the order.'),
                      const _Pinned(),
                      const _AddWidget(),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// What one unit of a currency is worth in each of the pinned ones.
class _Pinned extends StatelessWidget {
  const _Pinned();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pinned = app.pinned;
    final base = app.currencyChoice(
      'pinned_base',
      pinned.isEmpty ? 'USD' : pinned.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Pinned currencies',
          action: ('Change', () => editPins(context)),
        ),
        if (pinned.isEmpty)
          const NoPins()
        else
          RowsCard([
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PickButton(
                  label: '${currencyFlag(base)}  1 $base is worth',
                  onTap: () async {
                    final c = await pickCurrency(context, base);
                    if (c != null) app.choose('pinned_base', c);
                  },
                ),
              ),
            ),
            for (final c in pinned)
              if (c != base)
                ValueRow(
                  label: '${currencyFlag(c)}  ${currencyNames[c]}',
                  value:
                      '${formatNumber(app.rates.convert(1, base, c), digits: 5)} $c',
                  onTap: () =>
                      ShellScope.of(context)
                          .open(Conversion(Kind.currency, 1, base, c)),
                ),
          ]),
      ],
    );
  }
}

/// Offers the phone's home screen widget, where there is one to add.
class _AddWidget extends StatelessWidget {
  const _AddWidget();

  @override
  Widget build(BuildContext context) =>
      switch (AppScope.of(context).addWidget) {
        null => const SizedBox.shrink(),
        final add => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextButton.icon(
            onPressed: add,
            icon: const Icon(Icons.widgets_outlined),
            label: const Text('Add the widget to your phone'),
          ),
        ),
      };
}
