import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../widgets/tool.dart';
import 'baking_screen.dart';
import 'currency_screen.dart';
import 'folders_screen.dart';
import 'home_screen.dart';
import 'metals_screen.dart';
import 'split_screen.dart';
import 'unit_screen.dart';

/// How many tools get a shortcut in the quick bar.
const _inBar = 3;

/// Lets any screen switch to another one.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.open,
    required this.openFolder,
    required super.child,
  });

  /// Opens the right converter, filled in.
  final ValueChanged<Conversion> open;

  /// Opens a folder by id.
  final ValueChanged<int> openFolder;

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
  Tool? _current;
  bool _menu = false;

  /// Screens stay alive once visited, so typed amounts aren't lost.
  final _visited = <Tool, Widget>{};
  int _opened = 0;

  /// The folder being looked at, or null for the list of folders.
  final _folder = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _folder.dispose();
    super.dispose();
  }

  void _openFolder(int id) {
    _open(Tool.folders);
    _folder.value = id;
  }

  void _back() {
    if (_menu) {
      setState(() => _menu = false);
    } else if (_current == Tool.folders && _folder.value != null) {
      _folder.value = null;
    } else {
      _show(() => _current = null);
    }
  }

  void _openConversion(Conversion c) => _open(c.kind.tool, c);

  void _open(Tool tool, [Conversion? preset]) {
    _folder.value = null;
    if (preset != null) {
      final kind = preset.kind;
      final app = AppScope.of(context);
      switch (kind) {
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
      if (preset != null || !_visited.containsKey(tool)) {
        // A new key makes the screen start fresh with the preset.
        _visited[tool] = KeyedSubtree(
          key: ValueKey(++_opened),
          child: switch (tool) {
            Tool.currency => CurrencyScreen(preset: preset),
            Tool.metals => MetalsScreen(preset: preset),
            Tool.baking => BakingScreen(preset: preset),
            Tool.weight => UnitScreen(Kind.weight, preset: preset),
            Tool.distance => UnitScreen(Kind.distance, preset: preset),
            Tool.volume => UnitScreen(Kind.volume, preset: preset),
            Tool.split => const SplitScreen(),
            Tool.folders => FoldersScreen(openId: _folder),
          },
        );
      }
      _current = tool;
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
        if (!popped) _back();
      },
      child: ShellScope(
        open: _openConversion,
        openFolder: _openFolder,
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
                  selected:
                      _menu || Tool.values.skip(_inBar).contains(_current),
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
                for (final k in Tool.values.take(_inBar))
                  _BarItem(
                    label: k.shortTitle,
                    selected: _current == k && !_menu,
                    onTap: () => _open(k),
                    child: ToolIcon(k),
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

/// Drops down from the quick bar and lists every tool.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.current, required this.onPick});
  final Tool? current;
  final ValueChanged<Tool> onPick;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, k) in Tool.values.indexed) ...[
            if (i > 0) const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 6,
              ),
              leading: ToolIcon(k, size: 44),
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
