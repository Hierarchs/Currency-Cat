import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../widgets/kind_style.dart';
import 'baking_screen.dart';
import 'currency_screen.dart';
import 'home_screen.dart';
import 'metals_screen.dart';
import 'unit_screen.dart';

/// Converters in menu order. The oven lives inside Baking.
const converters = [
  Kind.currency,
  Kind.metals,
  Kind.baking,
  Kind.weight,
  Kind.distance,
  Kind.volume,
];

/// How many of those sit directly in the quick bar. The rest are under "More".
const _inBar = 3;

/// Lets any screen switch to another one.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.open, required super.child});

  /// Opens a converter, filled in with [preset] if given.
  final void Function(Kind kind, [Conversion? preset]) open;

  static ShellScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()!;

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}

/// Holds the current screen, with the quick bar along the bottom.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Null is the home screen.
  Kind? _current;
  bool _more = false;

  /// Screens stay alive once visited, so typed amounts aren't lost.
  final _visited = <Kind, Widget>{};
  int _opened = 0;

  void _open(Kind kind, [Conversion? preset]) {
    final page = kind == Kind.oven ? Kind.baking : kind;
    if (preset != null) {
      final app = AppScope.of(context);
      switch (preset.kind) {
        case Kind.currency:
          app.choose('from', preset.from);
          app.choose('to', preset.to);
        case Kind.metals:
          app.choose(
            'metal_currency',
            preset.toMoney ? preset.to : preset.from,
          );
        case Kind.baking:
          app.choose('baking_system', preset.system);
        case Kind.oven:
          break;
        case Kind.weight || Kind.distance || Kind.volume:
          app.choose('${kind.name}_from', preset.from);
          app.choose('${kind.name}_to', preset.to);
          if (kind == Kind.volume) app.choose('volume_system', preset.system);
      }
    }
    _show(() {
      if (preset != null || !_visited.containsKey(page)) {
        // A new key makes the screen start fresh with the preset.
        _visited[page] = KeyedSubtree(
          key: ValueKey(++_opened),
          child: switch (page) {
            Kind.currency => CurrencyScreen(preset: preset),
            Kind.metals => MetalsScreen(preset: preset),
            Kind.baking || Kind.oven => BakingScreen(preset: preset),
            _ => UnitScreen(page, preset: preset),
          },
        );
      }
      _current = page;
    });
  }

  void _show(VoidCallback change) {
    FocusManager.instance.primaryFocus?.unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      change();
      _more = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pages = _visited.keys.toList();
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _current == null && !_more,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        _more ? setState(() => _more = false) : _show(() => _current = null);
      },
      child: ShellScope(
        open: _open,
        child: Scaffold(
          body: Stack(
            children: [
              ExcludeSemantics(
                excluding: _more,
                child: IndexedStack(
                  index: _current == null ? 0 : pages.indexOf(_current!) + 1,
                  sizing: StackFit.expand,
                  children: [const HomeScreen(), ..._visited.values],
                ),
              ),
              if (_more)
                Positioned.fill(
                  child: ModalBarrier(
                    color: Colors.black54,
                    semanticsLabel: 'Close menu',
                    onDismiss: () => setState(() => _more = false),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: still ? 0 : 200),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, a) => SlideTransition(
                      position: a.drive(
                        Tween(begin: const Offset(0, 1), end: Offset.zero),
                      ),
                      child: child,
                    ),
                    child: _more
                        ? _MorePanel(current: _current, onPick: _open)
                        : const SizedBox(width: double.infinity),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Material(
            color: cs.surfaceContainer,
            shape: Border(top: BorderSide(color: cs.outlineVariant)),
            child: SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                    child: Row(
                      children: [
                        _BarItem(
                          label: 'Home',
                          selected: _current == null && !_more,
                          onTap: () => _show(() => _current = null),
                          child: const Icon(Icons.home_rounded, size: 34),
                        ),
                        for (final k in converters.take(_inBar))
                          _BarItem(
                            label: k.shortTitle,
                            selected: _current == k && !_more,
                            onTap: () => _open(k),
                            child: KindIcon(k),
                          ),
                        _BarItem(
                          label: 'More',
                          selected:
                              _more ||
                              converters.skip(_inBar).contains(_current),
                          onTap: () {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() => _more = !_more);
                          },
                          child: const Icon(Icons.more_horiz_rounded, size: 34),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : cs.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? cs.surfaceContainerHighest : null,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 40,
                  child: Center(
                    child: IconTheme.merge(
                      data: IconThemeData(color: color),
                      child: child,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides up from the quick bar with everything that doesn't fit in it.
class _MorePanel extends StatelessWidget {
  const _MorePanel({required this.current, required this.onPick});
  final Kind? current;
  final ValueChanged<Kind> onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, k) in converters.skip(_inBar).indexed) ...[
            if (i > 0) const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 8,
              ),
              leading: KindIcon(k, size: 44),
              title: Text(
                k.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              selected: k == current,
              onTap: () => onPick(k),
            ),
          ],
        ],
      ),
    );
  }
}

/// The dropdown in the top left corner, listing every converter.
class ConverterMenu extends StatelessWidget {
  const ConverterMenu({super.key});

  @override
  Widget build(BuildContext context) => PopupMenuButton<Kind>(
    tooltip: 'All converters',
    icon: const Icon(Icons.menu_rounded),
    position: PopupMenuPosition.under,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    color: Theme.of(context).colorScheme.surfaceContainer,
    onSelected: ShellScope.of(context).open,
    itemBuilder: (_) => [
      for (final k in converters)
        PopupMenuItem(
          value: k,
          height: 60,
          child: Row(
            children: [
              KindIcon(k, size: 44),
              const SizedBox(width: 14),
              Flexible(
                child: Text(
                  k.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
