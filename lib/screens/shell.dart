import 'package:flutter/services.dart';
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

/// How many of those also get a shortcut in the quick bar.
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

/// Holds the current screen, with the quick bar along the top.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Null is the home screen.
  Kind? _current;
  bool _menu = false;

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
      _menu = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pages = _visited.keys.toList();
    final icons = cs.brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _current == null && !_menu,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        _menu ? setState(() => _menu = false) : _show(() => _current = null);
      },
      child: ShellScope(
        open: _open,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: cs.brightness,
            statusBarIconBrightness: icons,
            systemNavigationBarColor: cs.surface,
            systemNavigationBarIconBrightness: icons,
          ),
          child: Scaffold(
            body: Column(
              children: [
                _bar(cs),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: Stack(
                      children: [
                        ExcludeSemantics(
                          excluding: _menu,
                          child: IndexedStack(
                            index: _current == null
                                ? 0
                                : pages.indexOf(_current!) + 1,
                            sizing: StackFit.expand,
                            children: [const HomeScreen(), ..._visited.values],
                          ),
                        ),
                        if (_menu)
                          Positioned.fill(
                            child: ModalBarrier(
                              color: Colors.black54,
                              semanticsLabel: 'Close menu',
                              onDismiss: () => setState(() => _menu = false),
                            ),
                          ),
                        Positioned.fill(
                          child: ClipRect(
                            child: AnimatedSwitcher(
                              duration: Duration(milliseconds: still ? 0 : 200),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              layoutBuilder: (child, old) => Stack(
                                alignment: Alignment.topCenter,
                                children: [...old, ?child],
                              ),
                              transitionBuilder: (child, a) => SlideTransition(
                                position: a.drive(
                                  Tween(
                                    begin: const Offset(0, -1),
                                    end: Offset.zero,
                                  ),
                                ),
                                child: child,
                              ),
                              child: _menu
                                  ? _MenuPanel(current: _current, onPick: _open)
                                  : null,
                            ),
                          ),
                        ),
                      ],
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

  Widget _bar(ColorScheme cs) => Material(
    color: cs.surfaceContainer,
    shape: Border(bottom: BorderSide(color: cs.outlineVariant)),
    child: SafeArea(
      bottom: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: Row(
              children: [
                _BarItem(
                  label: 'Menu',
                  selected: _menu || converters.skip(_inBar).contains(_current),
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _menu = !_menu);
                  },
                  child: Icon(
                    _menu ? Icons.close_rounded : Icons.menu_rounded,
                    size: 34,
                  ),
                ),
                _BarItem(
                  label: 'Home',
                  selected: _current == null && !_menu,
                  onTap: () => _show(() => _current = null),
                  child: const Icon(Icons.home_rounded, size: 34),
                ),
                for (final k in converters.take(_inBar))
                  _BarItem(
                    label: k.shortTitle,
                    selected: _current == k && !_menu,
                    onTap: () => _open(k),
                    child: KindIcon(k),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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

/// Drops down from the quick bar and lists every converter.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.current, required this.onPick});
  final Kind? current;
  final ValueChanged<Kind> onPick;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, k) in converters.indexed) ...[
            if (i > 0) const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 6,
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
    ),
  );
}
